#include "CEbbProcess.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

struct ebb_process_cancel { atomic_bool requested; };
ebb_process_cancel *ebb_process_cancel_create(void) {
    ebb_process_cancel *value = malloc(sizeof(*value));
    if (value) atomic_init(&value->requested, false);
    return value;
}
void ebb_process_cancel_request(ebb_process_cancel *value) { atomic_store(&value->requested, true); }
void ebb_process_cancel_destroy(ebb_process_cancel *value) { free(value); }
static double now(void) {
    struct timespec value; clock_gettime(CLOCK_MONOTONIC, &value);
    return value.tv_sec + value.tv_nsec / 1e9;
}
static void close_fd(int *fd) { if (*fd >= 0) { close(*fd); *fd = -1; } }
static int drain(int *fd, char *buffer, size_t *count, size_t capacity, bool tail) {
    char chunk[8192];
    // Bound each turn too: a continuously writing child must not starve cancellation.
    for (int reads = 0; reads < 16; reads++) {
        ssize_t amount = read(*fd, chunk, sizeof(chunk));
        if (amount > 0) {
            if ((size_t)amount > capacity - *count) {
                if (!tail) return 1;
                size_t discarded = (size_t)amount - (capacity - *count);
                memmove(buffer, buffer + discarded, *count - discarded); *count -= discarded;
            }
            memcpy(buffer + *count, chunk, (size_t)amount); *count += (size_t)amount;
        } else if (amount == 0) { close_fd(fd); return 0; }
        else if (errno == EAGAIN || errno == EWOULDBLOCK) return 0;
        else if (errno != EINTR) { close_fd(fd); return -1; }
    }
    return 0;
}
ebb_process_result ebb_process_run(const char *path, char *const argv[], char *const env[],
                                  double timeout, size_t limit, ebb_process_cancel *cancel) {
    ebb_process_result result = {0};
    int out[2] = {-1, -1}, err[2] = {-1, -1}, input = -1;
    pid_t pid = -1;
    posix_spawn_file_actions_t actions; posix_spawnattr_t attributes;
    bool actions_ready = false, attributes_ready = false;
    if (atomic_load(&cancel->requested)) { result.reason = 1; return result; }
    if (limit == 0 || limit > 16 * 1024 * 1024) { result.system_error = EINVAL; goto failed; }
    result.output = malloc(limit); result.diagnostic = malloc(65536);
    if (!result.output || !result.diagnostic) { result.system_error = ENOMEM; goto failed; }
    if (pipe(out) || pipe(err)) { result.system_error = errno; goto failed; }
    input = open("/dev/null", O_RDONLY | O_CLOEXEC);
    if (input < 0) { result.system_error = errno; goto failed; }
    int code = posix_spawn_file_actions_init(&actions);
    if (code) { result.system_error = code; goto failed; }
    actions_ready = true;
    if ((code = posix_spawnattr_init(&attributes))) { result.system_error = code; goto failed; }
    attributes_ready = true;
    sigset_t mask, defaults; sigemptyset(&mask); sigemptyset(&defaults);
    sigaddset(&defaults, SIGTERM); sigaddset(&defaults, SIGINT); sigaddset(&defaults, SIGPIPE);
    if ((code = posix_spawnattr_setflags(&attributes, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT)) ||
        (code = posix_spawnattr_setpgroup(&attributes, 0)) ||
        (code = posix_spawnattr_setsigmask(&attributes, &mask)) ||
        (code = posix_spawnattr_setsigdefault(&attributes, &defaults)) ||
        (code = posix_spawn_file_actions_adddup2(&actions, input, STDIN_FILENO)) ||
        (code = posix_spawn_file_actions_adddup2(&actions, out[1], STDOUT_FILENO)) ||
        (code = posix_spawn_file_actions_adddup2(&actions, err[1], STDERR_FILENO)) ||
        (code = posix_spawn_file_actions_addchdir_np(&actions, "/")) ||
        (code = posix_spawn(&pid, path, &actions, &attributes, argv, env))) {
        result.system_error = code; goto failed;
    }
    posix_spawn_file_actions_destroy(&actions); actions_ready = false;
    posix_spawnattr_destroy(&attributes); attributes_ready = false;
    close_fd(&input); close_fd(&out[1]); close_fd(&err[1]);
    // Only the parent read ends become nonblocking; child stdout remains blocking.
    if (fcntl(out[0], F_SETFL, O_NONBLOCK) < 0 || fcntl(err[0], F_SETFL, O_NONBLOCK) < 0) {
        result.reason = 4; result.system_error = errno; kill(-pid, SIGKILL);
        while (waitpid(pid, NULL, 0) < 0 && errno == EINTR) {}
        goto cleanup;
    }
    double deadline = now() + timeout, stopped = 0, exited = 0;
    bool leader_done = false, escalated = false;
    while (true) {
        double clock = now();
        if (!stopped && (atomic_load(&cancel->requested) || clock >= deadline)) {
            result.reason = atomic_load(&cancel->requested) ? 1 : 2; stopped = clock;
            kill(-pid, SIGTERM);
        }
        for (int index = 0; index < 2; index++) {
            int *fd = index == 0 ? &out[0] : &err[0];
            if (*fd < 0) continue;
            int error = drain(fd, index == 0 ? result.output : result.diagnostic,
                              index == 0 ? &result.output_count : &result.diagnostic_count,
                              index == 0 ? limit : 65536, index != 0);
            if (error && !stopped) {
                result.reason = error > 0 ? 3 : 4; result.system_error = error < 0 ? EIO : 0;
                stopped = clock; kill(-pid, SIGTERM);
            }
            if (error) close_fd(fd);
        }
        siginfo_t info = {0};
        // Keep the leader unreaped until the group-stop window has finished.
        // Its PID cannot be recycled while we may still signal -pid.
        if (!leader_done) {
            int observed = waitid(P_PID, (id_t)pid, &info, WEXITED | WNOHANG | WNOWAIT);
            if (observed < 0 && errno != EINTR) {
                result.reason = 4; result.system_error = errno;
                if (errno != ECHILD) kill(-pid, SIGKILL);
                break;
            }
            if (observed == 0 && info.si_pid == pid) { leader_done = true; exited = clock; }
        }
        if (leader_done && !stopped && out[0] < 0 && err[0] < 0) break;
        if (leader_done && !stopped && clock - exited >= 1) {
            result.reason = 4; result.system_error = EPIPE; stopped = clock; kill(-pid, SIGTERM);
        }
        if (stopped && !escalated && clock - stopped >= 1) {
            kill(-pid, SIGKILL); escalated = true;
        }
        if (stopped && escalated && leader_done) break;
        struct pollfd descriptors[2] = {{out[0], POLLIN, 0}, {err[0], POLLIN, 0}};
        // poll returns at EOF too; only keep open descriptors in subsequent turns.
        poll(descriptors, 2, 25);
    }
    int status = 0;
    while (waitpid(pid, &status, 0) < 0) { if (errno != EINTR) { result.reason = 4; result.system_error = errno; break; } }
    if (!result.system_error) result.status = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
    goto cleanup;
failed:
    result.reason = 4;
cleanup:
    if (actions_ready) posix_spawn_file_actions_destroy(&actions);
    if (attributes_ready) posix_spawnattr_destroy(&attributes);
    close_fd(&input); close_fd(&out[0]); close_fd(&out[1]); close_fd(&err[0]); close_fd(&err[1]);
    return result;
}
void ebb_process_result_destroy(ebb_process_result *value) { free(value->output); free(value->diagnostic); }
