//go:build darwin

package walk

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"syscall"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
)

type enumerationTotals struct {
	Files    uint64 `json:"files"`
	Dirs     uint64 `json:"dirs"`
	Links    uint64 `json:"links"`
	Other    uint64 `json:"other"`
	Problems uint64 `json:"problems"`
	Alloc    uint64 `json:"alloc"`
	Logical  uint64 `json:"logical"`
	Digest   uint64 `json:"digest"`
}

func enumerateForComparison(root, kind string) (enumerationTotals, error) {
	total := enumerationTotals{Dirs: 1}
	pending := []string{root}
	bulk := newBulkReader()
	b := &batch{}
	for len(pending) > 0 {
		path := pending[len(pending)-1]
		pending = pending[:len(pending)-1]
		b.fullBlocks = nil
		b.names = b.names[:0]
		b.entries = b.entries[:0]
		if kind == "generic" {
			if err := (genericReader{}).readDir(nil, job{path: path}, b); err != nil {
				return total, err
			}
		} else {
			fd, err := syscall.Open(path, openFlags, 0)
			if err != nil {
				return total, err
			}
			err = bulk.read(fd, path, b)
			syscall.Close(fd)
			if err != nil {
				return total, err
			}
		}
		for e, name := range b.allEntries {
			if e.err != 0 {
				total.Problems++
				continue
			}
			switch e.kind {
			case tree.KindDir:
				total.Dirs++
				if !e.mount {
					pending = append(pending, childPath(path, name))
				}
			case tree.KindFile:
				total.Files++
				total.Alloc += e.alloc
				total.Logical += e.logical
				total.Digest ^= e.ino ^ (e.alloc * 17) ^ (e.logical * 31) ^ uint64(e.mtime) ^ uint64(e.nlink)
			case tree.KindLink:
				total.Links++
			default:
				total.Other++
			}
		}
	}
	return total, nil
}

// Opt-in, read-only measurements. Setup and warm-up are outside the timer.
// Raw enumeration and full tree construction are deliberately separate rows.
func TestNativeComparison(t *testing.T) {
	root := os.Getenv("EBB_NATIVE_BENCH_ROOT")
	if root == "" {
		t.Skip("set EBB_NATIVE_BENCH_ROOT")
	}
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	reps, _ := strconv.Atoi(os.Getenv("EBB_NATIVE_BENCH_REPS"))
	if reps < 1 {
		reps = 7
	}
	for _, kind := range []string{"bulk", "generic"} {
		expected, err := enumerateForComparison(root, kind)
		if err != nil {
			t.Fatal(err)
		}
		samples := make([]float64, 0, reps)
		for range reps {
			start := time.Now()
			got, err := enumerateForComparison(root, kind)
			samples = append(samples, float64(time.Since(start))/float64(time.Millisecond))
			if err != nil || got != expected {
				t.Fatalf("unstable fixture: %+v %v", got, err)
			}
		}
		var usage syscall.Rusage
		syscall.Getrusage(syscall.RUSAGE_SELF, &usage)
		result := map[string]any{"kind": "go-" + kind + "-enumeration", "milliseconds": samples, "totals": expected, "peakRSSBytes": usage.Maxrss}
		data, _ := json.Marshal(result)
		fmt.Println(string(data))
	}
	for _, kind := range []string{"bulk", "generic"} {
		for _, threads := range []int{1, 8} {
			opt := Options{Root: root, Reader: kind, Threads: threads}
			warm, err := Scan(context.Background(), opt, 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			samples := make([]float64, 0, reps)
			for range reps {
				start := time.Now()
				res, err := Scan(context.Background(), opt, 0, nil)
				samples = append(samples, float64(time.Since(start))/float64(time.Millisecond))
				if err != nil || res.Files != warm.Files || res.Tree.Node(res.Tree.Root()).Alloc != warm.Tree.Node(warm.Tree.Root()).Alloc {
					t.Fatalf("unstable full scan: %v", err)
				}
			}
			var usage syscall.Rusage
			syscall.Getrusage(syscall.RUSAGE_SELF, &usage)
			data, _ := json.Marshal(map[string]any{"kind": fmt.Sprintf("go-%s-tree-%d-workers", kind, threads), "milliseconds": samples, "files": warm.Files, "dirs": warm.Dirs, "alloc": warm.Tree.Node(warm.Tree.Root()).Alloc, "unique": warm.Tree.Node(warm.Tree.Root()).Unique, "peakRSSBytes": usage.Maxrss})
			fmt.Println(string(data))
		}
	}
}
