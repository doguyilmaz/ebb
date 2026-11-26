#include <libproc.h>
#include <mach/mach_time.h>
#include <stdint.h>
#include <sys/resource.h>

struct ebb_process_counters {
    uint64_t start;
    uint64_t cpu_ns;
    uint64_t rss;
    uint64_t footprint;
    uint64_t peak_footprint;
    uint64_t read_bytes;
    uint64_t written_bytes;
    uint64_t wakeups;
};

int ebb_sample_process(int pid, struct ebb_process_counters *out) {
    struct rusage_info_v4 usage;
    mach_timebase_info_data_t timebase;
    if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&usage) != 0 ||
        usage.ri_proc_exit_abstime != 0 || mach_timebase_info(&timebase) != KERN_SUCCESS || timebase.denom == 0) {
        return -1;
    }
    long double ticks = (long double)usage.ri_user_time + usage.ri_system_time;
    *out = (struct ebb_process_counters){
        .start = usage.ri_proc_start_abstime,
        .cpu_ns = (uint64_t)(ticks * timebase.numer / timebase.denom),
        .rss = usage.ri_resident_size,
        .footprint = usage.ri_phys_footprint,
        .peak_footprint = usage.ri_lifetime_max_phys_footprint,
        .read_bytes = usage.ri_diskio_bytesread,
        .written_bytes = usage.ri_diskio_byteswritten,
        .wakeups = usage.ri_interrupt_wkups,
    };
    return 0;
}
