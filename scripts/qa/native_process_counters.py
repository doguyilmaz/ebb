"""Sample cumulative macOS counters for an owned process."""

import ctypes
from pathlib import Path
import subprocess


COUNTERS = ("start", "cpu_ns", "rss", "footprint", "peak_footprint", "read_bytes", "written_bytes", "wakeups")


class ProcessCounters(ctypes.Structure):
    _fields_ = [(name, ctypes.c_uint64) for name in COUNTERS]


def load_sampler(scratch):
    library = scratch / "counters.dylib"
    source = Path(__file__).with_name("native-process-counters.c")
    subprocess.run(["/usr/bin/xcrun", "clang", "-O2", "-Wall", "-Wextra", "-Werror", "-dynamiclib",
                    str(source), "-o", str(library)], check=True, timeout=30)
    sample = ctypes.CDLL(str(library)).ebb_sample_process
    sample.argtypes = [ctypes.c_int, ctypes.POINTER(ProcessCounters)]
    sample.restype = ctypes.c_int

    def counters(pid):
        value = ProcessCounters()
        if sample(pid, ctypes.byref(value)) != 0:
            raise RuntimeError("could not sample the owned helper")
        return {name: getattr(value, name) for name in COUNTERS}

    return counters


def delta(initial, final):
    if initial["start"] != final["start"]:
        raise RuntimeError("helper identity changed during the measurement")
    values = {key: final[key] - initial[key] for key in ("cpu_ns", "read_bytes", "written_bytes", "wakeups")}
    if min(values.values()) < 0:
        raise RuntimeError("a cumulative helper counter decreased")
    return values
