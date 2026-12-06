// Package fsevents tells which folders changed on a volume, live and since a
// saved point in its history, so a rescan can list only those folders again.
package fsevents

/*
#cgo CFLAGS: -O2 -Wall
#cgo LDFLAGS: -framework CoreServices
#include <stdlib.h>
#include "fsevents_darwin.h"
*/
import "C"

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime/cgo"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

// Current is the most recently generated system-wide event ID. A stream still
// needs a delivery boundary before treating its pending change set as current.
func Current() uint64 { return uint64(C.ebb_fse_current()) }

// UUID names the FSEvents history of the volume holding path. Event IDs only
// mean something within one history; a different UUID means it was reset.
func UUID(path string) string {
	cpath := C.CString(path)
	defer C.free(unsafe.Pointer(cpath))
	buf := make([]byte, 64)
	if C.ebb_fse_uuid(cpath, (*C.char)(unsafe.Pointer(&buf[0])), C.int(len(buf))) != 0 {
		return ""
	}
	return C.GoString((*C.char)(unsafe.Pointer(&buf[0])))
}

// DeviceUUID identifies the history of an already-open directory's volume.
func DeviceUUID(device int32) string {
	buf := make([]byte, 64)
	if C.ebb_fse_device_uuid(C.int32_t(device), (*C.char)(unsafe.Pointer(&buf[0])), C.int(len(buf))) != 0 {
		return ""
	}
	return C.GoString((*C.char)(unsafe.Pointer(&buf[0])))
}

// Watch reports folders that change under root until ctx ends. With since set
// it first replays history after that ID, then marks the end with a
// HistoryDone event, then goes on live. fn runs on the stream's own thread,
// one batch at a time. A flush is acknowledged after a private filesystem
// marker reaches that same stream, not after a guessed quiet interval.
func Watch(ctx context.Context, root string, since uint64, latency time.Duration, fn func([]Event), flush <-chan FlushRequest) error {
	return WatchWithFence(ctx, root, since, latency, fn, flush, "")
}

// WatchWithFence keeps its private marker directory in the consumer's own
// state, so historical marker events are ignored by that consumer as well.
func WatchWithFence(ctx context.Context, root string, since uint64, latency time.Duration, fn func([]Event), flush <-chan FlushRequest, fenceParent string) error {
	if fenceParent != "" {
		if err := os.MkdirAll(fenceParent, 0700); err != nil {
			return err
		}
	}
	fenceDir, err := os.MkdirTemp(fenceParent, "ebb-fsevents-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(fenceDir)
	fenceDir, err = filepath.EvalSymlinks(fenceDir)
	if err != nil {
		return err
	}
	rootInfo, err := os.Stat(root)
	if err != nil {
		return err
	}
	fenceInfo, err := os.Stat(fenceDir)
	if err != nil {
		return err
	}
	// FSEvents names firmlinked directories through their visible paths.
	// Change the stream spelling only when both paths identify our directory.
	fenceEventDir := fenceDir
	if relative, ok := strings.CutPrefix(fenceDir, "/System/Volumes/Data/"); ok {
		display := "/" + relative
		if info, err := os.Stat(display); err == nil && os.SameFile(fenceInfo, info) {
			fenceEventDir = display
		}
	}
	sameVolume := rootInfo.Sys().(*syscall.Stat_t).Dev == fenceInfo.Sys().(*syscall.Stat_t).Dev
	var pending atomic.Pointer[deliveryFence]
	var delivery sync.Mutex
	deliver := func(evs []Event) {
		// The initial catch-up briefly overlaps the live stream. Keep the
		// consumer's single-callback-at-a-time contract across both queues.
		delivery.Lock()
		defer delivery.Unlock()
		active := pending.Load()
		seen := false
		visible := evs[:0]
		for _, e := range evs {
			if e.Path == fenceEventDir || strings.HasPrefix(e.Path, fenceEventDir+"/") {
				seen = seen || (active != nil && e.Path == active.eventPath)
				if e.Flags&HistoryDone == 0 && !Lost(e.Flags) {
					continue
				}
			}
			// File events give the fence an exact identity. Scan consumers still
			// receive directories, so thousands of edits in one folder coalesce.
			if e.Flags&(itemIsFile|itemIsSymlink) != 0 {
				e.Path = filepath.Dir(e.Path)
			}
			visible = append(visible, e)
		}
		fn(visible)
		if seen && pending.CompareAndSwap(active, nil) {
			close(active.seen)
		}
	}
	h := cgo.NewHandle(deliver)
	defer h.Delete()
	croot := C.CString(root)
	defer C.free(unsafe.Pointer(croot))
	cfence := C.CString(fenceEventDir)
	defer C.free(unsafe.Pointer(cfence))
	w := C.ebb_watch_start(croot, cfence, C.uint64_t(since), C.double(latency.Seconds()), C.uintptr_t(h))
	if w == nil {
		return errors.New("fsevents: could not watch " + root)
	}
	defer C.ebb_watch_stop(w)
	// A newly opened stream can report HistoryDone before recent pre-start
	// changes appear in its historical view. A marker alone only proves live
	// delivery. After that marker, replay the original cursor while this live
	// stream keeps collecting changes. Do this once per stream, not per scan.
	historyReplayed := since == 0 || since == ^uint64(0)
	replayHistory := func(requestCtx context.Context) bool {
		replayed := make(chan struct{})
		var once sync.Once
		replayHandle := cgo.NewHandle(func(events []Event) {
			done := false
			for _, event := range events {
				done = done || event.Flags&HistoryDone != 0
			}
			deliver(events)
			if done {
				once.Do(func() { close(replayed) })
			}
		})
		defer replayHandle.Delete()
		replay := C.ebb_watch_start(croot, cfence, C.uint64_t(since), C.double(latency.Seconds()), C.uintptr_t(replayHandle))
		if replay == nil {
			return false
		}
		defer C.ebb_watch_stop(replay)
		select {
		case <-replayed:
			return requestCtx.Err() == nil && ctx.Err() == nil
		case <-requestCtx.Done():
		case <-ctx.Done():
		}
		return false
	}
	var sequence uint64
	for {
		select {
		case <-ctx.Done():
			return nil
		case request, open := <-flush:
			if !open {
				flush = nil
				continue
			}
			sequence++
			name := fmt.Sprintf("boundary-%d", sequence)
			markerPath := filepath.Join(fenceDir, name)
			fence := &deliveryFence{eventPath: filepath.Join(fenceEventDir, name), seen: make(chan struct{})}
			pending.Store(fence)
			err := request.Context.Err()
			if err == nil && sameVolume {
				err = os.WriteFile(markerPath, []byte{0}, 0600)
			}
			verified := false
			if err == nil && sameVolume {
				C.ebb_watch_flush(w)
				select {
				case <-fence.seen:
					verified = historyReplayed || replayHistory(request.Context)
					historyReplayed = verified
				case <-request.Context.Done():
				case <-ctx.Done():
				}
			}
			pending.CompareAndSwap(fence, nil)
			removeErr := os.Remove(markerPath)
			select {
			case request.Done <- verified:
			case <-request.Context.Done():
			case <-ctx.Done():
			}
			if removeErr != nil && !os.IsNotExist(removeErr) {
				return fmt.Errorf("fsevents: removing delivery marker: %w", removeErr)
			}
		}
	}
}

// Native FSEventStreamEventFlags: only leaf events map to their parent folder.
const (
	itemIsFile    = 0x10000
	itemIsSymlink = 0x40000
)

//export ebbFSEvents
func ebbFSEvents(handle C.uintptr_t, n C.size_t, paths **C.char, flags *C.uint32_t, ids *C.uint64_t) {
	fn := cgo.Handle(handle).Value().(func([]Event))
	ps := unsafe.Slice(paths, int(n))
	fs := unsafe.Slice(flags, int(n))
	is := unsafe.Slice(ids, int(n))
	out := make([]Event, int(n))
	for i := range out {
		p := C.GoString(ps[i])
		if len(p) > 1 {
			p = strings.TrimSuffix(p, "/")
		}
		out[i] = Event{Path: p, Flags: uint32(fs[i]), ID: uint64(is[i])}
	}
	fn(out)
}
