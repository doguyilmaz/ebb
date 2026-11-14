#pragma once
#include <stddef.h>

typedef struct ebb_process_cancel ebb_process_cancel;
typedef struct {
    int reason; /* 0 exited, 1 cancelled, 2 deadline, 3 output limit, 4 system error */
    int status; /* exit code or 128 + terminating signal */
    int system_error;
    char *output;
    size_t output_count;
    char *diagnostic;
    size_t diagnostic_count;
} ebb_process_result;

ebb_process_cancel *ebb_process_cancel_create(void);
void ebb_process_cancel_request(ebb_process_cancel *);
void ebb_process_cancel_destroy(ebb_process_cancel *);
ebb_process_result ebb_process_run(const char *executable, char *const argv[], char *const env[],
                                  double timeout, size_t output_limit, ebb_process_cancel *);
void ebb_process_result_destroy(ebb_process_result *);
