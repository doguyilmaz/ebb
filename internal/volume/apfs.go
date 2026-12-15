package volume

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"sync"
	"syscall"

	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// APFSQuery captures a single scan's container usage at the start of the walk.
type APFSQuery struct {
	mount  syscall.Statfs_t
	cancel context.CancelFunc
	done   sync.WaitGroup
	result Breakdown
}

func StartAPFSQuery(ctx context.Context, env sys.Env, root string) *APFSQuery {
	var st syscall.Statfs_t
	if ctx.Err() != nil || syscall.Statfs(root, &st) != nil {
		return nil
	}
	hint := apfsContainer(&st)
	if hint == "" {
		return nil
	}
	ctx, cancel := context.WithCancel(ctx)
	q := &APFSQuery{mount: st, cancel: cancel}
	q.done.Go(func() {
		inspectAPFS(ctx, env, &q.result, device(&q.mount), hint)
	})
	return q
}

func (q *APFSQuery) matches(st *syscall.Statfs_t) bool {
	return q.mount.Fsid == st.Fsid && device(&q.mount) == device(st)
}

func (q *APFSQuery) Close() {
	if q != nil {
		q.cancel()
		q.done.Wait()
	}
}

// Only a plain APFS volume identifier (diskNsM) gives a container hint.
// The returned volume list must still contain the exact mounted device.
func containerHint(dev string) string {
	id, ok := strings.CutPrefix(dev, "disk")
	container, volume, split := strings.Cut(id, "s")
	if !ok || !split || container == "" || volume == "" ||
		strings.Trim(container, "0123456789") != "" || strings.Trim(volume, "0123456789") != "" {
		return ""
	}
	return "disk" + container
}

func inspectAPFS(ctx context.Context, env sys.Env, b *Breakdown, dev, hint string) {
	args := []string{"apfs", "list", "-plist"}
	query := func(args []string) error {
		raw, err := env.Run(ctx, "", "diskutil", args...)
		if err != nil {
			return err
		}
		js, err := plist.DictionaryJSON(ctx, env, raw)
		if err != nil {
			return err
		}
		return applyAPFS(b, js, dev)
	}
	if hint != "" {
		if err := query(append(args, hint)); err == nil || errors.Is(err, sys.ErrSandbox) {
			return
		}
	}
	if ctx.Err() == nil {
		_ = query(args)
	}
}

type apfsList struct {
	Containers []struct {
		ContainerReference string `json:"ContainerReference"`
		CapacityCeiling    uint64 `json:"CapacityCeiling"`
		CapacityFree       uint64 `json:"CapacityFree"`
		Volumes            []struct {
			DeviceIdentifier string   `json:"DeviceIdentifier"`
			Name             string   `json:"Name"`
			Roles            []string `json:"Roles"`
			CapacityInUse    uint64   `json:"CapacityInUse"`
		} `json:"Volumes"`
	} `json:"Containers"`
}

// applyAPFS fills container and per-volume use from `diskutil apfs list`
// for the container that holds the data volume dev.
func applyAPFS(b *Breakdown, raw []byte, dev string) error {
	var l apfsList
	if err := json.Unmarshal(raw, &l); err != nil {
		return err
	}
	for _, c := range l.Containers {
		if !slices.ContainsFunc(c.Volumes, func(v struct {
			DeviceIdentifier string   `json:"DeviceIdentifier"`
			Name             string   `json:"Name"`
			Roles            []string `json:"Roles"`
			CapacityInUse    uint64   `json:"CapacityInUse"`
		}) bool {
			return v.DeviceIdentifier == dev
		}) {
			continue
		}
		b.Capacity, b.Free = c.CapacityCeiling, c.CapacityFree
		b.Used = c.CapacityCeiling - min(c.CapacityFree, c.CapacityCeiling)
		b.Others = b.Others[:0]
		for _, v := range c.Volumes {
			role := ""
			if len(v.Roles) > 0 {
				role = v.Roles[0]
			}
			switch {
			case v.DeviceIdentifier == dev:
				b.DataUsed = v.CapacityInUse
			case role == "System":
				b.SystemUsed = v.CapacityInUse
			default:
				b.Others = append(b.Others, VolumeUse{Name: v.Name, Role: role, Device: v.DeviceIdentifier, Used: v.CapacityInUse})
			}
		}
		return nil
	}
	return fmt.Errorf("no APFS container holds %s", dev)
}
