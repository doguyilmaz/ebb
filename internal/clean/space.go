package clean

import (
	"path/filepath"
	"syscall"
)

// SpaceChange is the free space on the volumes a cleanup deleted from, read
// before and after the batch. Other writers and snapshots that still hold
// deleted blocks move it too, so it is what the disk reports, not a receipt.
type SpaceChange struct {
	FreeBefore uint64 `json:"freeBefore"`
	FreeAfter  uint64 `json:"freeAfter"`
	Gained     int64  `json:"gained"`
}

type volumeSpace struct{ volume, free uint64 }

func readVolumeSpace(dir string) (volumeSpace, error) {
	var st syscall.Stat_t
	if err := syscall.Stat(dir, &st); err != nil {
		return volumeSpace{}, err
	}
	var fs syscall.Statfs_t
	if err := syscall.Statfs(dir, &fs); err != nil {
		return volumeSpace{}, err
	}
	return volumeSpace{volume: uint64(st.Dev), free: uint64(fs.Bavail) * uint64(fs.Bsize)}, nil
}

func removesPermanently(kind string) bool {
	return kind == "delete" || kind == "command" || kind == "empty-trash"
}

type spaceTracker struct {
	read    func(string) (volumeSpace, error)
	dirs    map[uint64]string
	before  map[uint64]uint64
	unknown bool
}

func (e *Executor) trackSpace(p *Plan) *spaceTracker {
	t := &spaceTracker{read: e.space, dirs: map[uint64]string{}, before: map[uint64]uint64{}}
	if t.read == nil {
		t.read = readVolumeSpace
	}
	for _, it := range p.Items {
		if it.Blocked != "" || !removesPermanently(it.Action.Kind) {
			continue
		}
		dir := filepath.Dir(e.Links.Real(it.Path))
		space, err := t.read(dir)
		if err != nil {
			t.unknown = true
			return t
		}
		if _, seen := t.dirs[space.volume]; !seen {
			t.dirs[space.volume], t.before[space.volume] = dir, space.free
		}
	}
	return t
}

func (t *spaceTracker) change(ops []Op) *SpaceChange {
	removed := false
	for _, op := range ops {
		removed = removed || op.Result == "done" && removesPermanently(op.Action)
	}
	if t.unknown || !removed {
		return nil
	}
	var change SpaceChange
	for volume, dir := range t.dirs {
		space, err := t.read(dir)
		if err != nil || space.volume != volume {
			return nil
		}
		change.FreeBefore += t.before[volume]
		change.FreeAfter += space.free
	}
	change.Gained = int64(change.FreeAfter) - int64(change.FreeBefore)
	return &change
}
