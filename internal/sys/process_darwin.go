//go:build darwin && cgo

package sys

/*
#include <libproc.h>
#include <sys/proc.h>
#include <mach/vm_prot.h>
*/
import "C"

import (
	"bytes"
	"context"
	"errors"
	"os"
	"syscall"
	"time"
	"unsafe"
)

// libproc avoids launching ps for the native helper's frequent status reads.
func processExecutable(pid int) string {
	var path [C.PROC_PIDPATHINFO_MAXSIZE]byte
	return processExecutableInto(pid, path[:])
}

func processExecutableInto(pid int, path []byte) string {
	if pid <= 0 || pid > 1<<31-1 || len(path) == 0 {
		return ""
	}
	n := C.proc_pidpath(C.int(pid), unsafe.Pointer(&path[0]), C.uint32_t(len(path)))
	if n <= 0 || int(n) > len(path) {
		return ""
	}
	return string(bytes.TrimRight(path[:n], "\x00"))
}

func processAt(pid int) (ProcessIdentity, bool) {
	var path [C.PROC_PIDPATHINFO_MAXSIZE]byte
	return processAtInto(pid, path[:])
}

func processAtInto(pid int, pathBuffer []byte) (ProcessIdentity, bool) {
	var info C.struct_proc_bsdinfo
	n := C.proc_pidinfo(C.int(pid), C.PROC_PIDTBSDINFO, 0, unsafe.Pointer(&info), C.int(unsafe.Sizeof(info)))
	if n != C.int(unsafe.Sizeof(info)) {
		return ProcessIdentity{}, false
	}
	path := processExecutableInto(pid, pathBuffer)
	var after C.struct_proc_bsdinfo
	n = C.proc_pidinfo(C.int(pid), C.PROC_PIDTBSDINFO, 0, unsafe.Pointer(&after), C.int(unsafe.Sizeof(after)))
	if path == "" || n != C.int(unsafe.Sizeof(after)) || info.pbi_start_tvsec != after.pbi_start_tvsec || info.pbi_start_tvusec != after.pbi_start_tvusec || info.pbi_uid != after.pbi_uid {
		return ProcessIdentity{}, false
	}
	return ProcessIdentity{PID: pid, Executable: path, Started: uint64(info.pbi_start_tvsec)*1_000_000 + uint64(info.pbi_start_tvusec), UID: uint32(info.pbi_uid)}, true
}

func processes(ctx context.Context) ([]ProcessIdentity, error) {
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	owner := C.uint32_t(os.Geteuid())
	capacity := int(C.proc_listpids(C.PROC_UID_ONLY, owner, nil, 0))/4 + 256
	for attempts := 0; attempts < 3; attempts++ {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		if capacity < 256 || capacity > 65536 {
			return nil, errors.New("running process inventory exceeds its limit")
		}
		pids := make([]C.int, capacity)
		readBytes := int(C.proc_listpids(C.PROC_UID_ONLY, owner, unsafe.Pointer(&pids[0]), C.int(len(pids)*4)))
		if readBytes <= 0 || readBytes%4 != 0 {
			return nil, errors.New("running process inventory could not be read")
		}
		n := readBytes / 4
		if n >= len(pids) {
			capacity *= 2
			continue
		}
		out := make([]ProcessIdentity, 0, n)
		textBytes := 0
		// One serial snapshot owns this scratch buffer. Each returned path
		// string copies only the bytes written for that process.
		var pathBuffer [C.PROC_PIDPATHINFO_MAXSIZE]byte
		for _, pid := range pids[:n] {
			if err := ctx.Err(); err != nil {
				return nil, err
			}
			if pid <= 0 {
				continue
			}
			if identity, ok := processAtInto(int(pid), pathBuffer[:]); ok {
				textBytes += len(identity.Executable)
				if len(out) >= 65536 || textBytes > 16<<20 {
					return nil, errors.New("running image inventory exceeds its limit")
				}
				out = append(out, identity)
				continue
			}
			// A process can exit/exec during the snapshot. Retry its identity
			// once; an alive unreadable process must not become proof of absence.
			if identity, ok := processAtInto(int(pid), pathBuffer[:]); ok {
				textBytes += len(identity.Executable)
				if len(out) >= 65536 || textBytes > 16<<20 {
					return nil, errors.New("running image inventory exceeds its limit")
				}
				out = append(out, identity)
				continue
			}
			var info C.struct_proc_bsdinfo
			read := C.proc_pidinfo(pid, C.PROC_PIDTBSDINFO, 0, unsafe.Pointer(&info), C.int(unsafe.Sizeof(info)))
			if read == C.int(unsafe.Sizeof(info)) && info.pbi_status == C.SZOMB {
				continue
			}
			if errors.Is(syscall.Kill(int(pid), 0), syscall.ESRCH) {
				continue
			}
			if read == C.int(unsafe.Sizeof(info)) {
				images, err := processExecutableMappings(ctx, int(pid))
				var after C.struct_proc_bsdinfo
				n := C.proc_pidinfo(pid, C.PROC_PIDTBSDINFO, 0, unsafe.Pointer(&after), C.int(unsafe.Sizeof(after)))
				if err == nil && len(images) > 0 && n == C.int(unsafe.Sizeof(after)) && info.pbi_start_tvsec == after.pbi_start_tvsec && info.pbi_start_tvusec == after.pbi_start_tvusec && info.pbi_uid == after.pbi_uid {
					for _, path := range images {
						textBytes += len(path)
						if len(out) >= 65536 || textBytes > 16<<20 {
							return nil, errors.New("running image inventory exceeds its limit")
						}
						out = append(out, ProcessIdentity{PID: int(pid), Executable: path, Started: uint64(info.pbi_start_tvsec)*1_000_000 + uint64(info.pbi_start_tvusec), UID: uint32(info.pbi_uid)})
					}
					continue
				}
			}
			if errors.Is(syscall.Kill(int(pid), 0), syscall.ESRCH) {
				continue
			}
			identity, present, err := processAfterTransition(ctx, int(pid), pathBuffer[:])
			if err == nil {
				if present {
					textBytes += len(identity.Executable)
					if len(out) >= 65536 || textBytes > 16<<20 {
						return nil, errors.New("running image inventory exceeds its limit")
					}
					out = append(out, identity)
				}
				continue
			}
			return nil, errors.New("a running process in your account could not be verified; try the app review again")
		}
		return out, nil
	}
	return nil, errors.New("running process inventory changed too quickly; try again")
}

// Updaters can move/unlink an image while it is still executing. proc_pidpath
// may then fail even though the process remains readable. Inspect only the
// kernel's executable file mappings, not process memory, arguments or contents.
// A selected bundle still in use as a mapped library is conservatively kept.
func processExecutableMappings(ctx context.Context, pid int) ([]string, error) {
	var address uint64
	paths := map[string]bool{}
	var out []string
	textBytes := 0
	var region C.struct_proc_regionwithpathinfo
	for regions := 0; regions < 65536; regions++ {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		n, readErr := C.proc_pidinfo(C.int(pid), C.PROC_PIDREGIONPATHINFO, C.uint64_t(address), unsafe.Pointer(&region), C.int(unsafe.Sizeof(region)))
		if n <= 0 {
			if readErr != nil && !errors.Is(readErr, syscall.EINVAL) && !errors.Is(readErr, syscall.ESRCH) {
				return nil, errors.New("executable mapping inventory could not be read completely")
			}
			return out, nil
		}
		if n != C.int(unsafe.Sizeof(region)) {
			return nil, errors.New("executable mapping metadata is incomplete")
		}
		next := uint64(region.prp_prinfo.pri_address) + uint64(region.prp_prinfo.pri_size)
		if next <= address {
			return nil, errors.New("executable mapping inventory did not advance")
		}
		address = next
		if region.prp_prinfo.pri_protection&C.VM_PROT_EXECUTE == 0 {
			continue
		}
		path := C.GoString(&region.prp_vip.vip_path[0])
		if path == "" || paths[path] {
			continue
		}
		textBytes += len(path)
		if len(out) >= 512 || textBytes > 1<<20 {
			return nil, errors.New("executable mapping inventory exceeds its limit")
		}
		paths[path] = true
		out = append(out, path)
	}
	return nil, errors.New("executable mapping inventory exceeds its region limit")
}
