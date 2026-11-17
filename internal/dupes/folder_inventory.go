package dupes

import (
	"context"
	"errors"
	"os"
	"time"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

const folderInventoryEntries = 500_000
const folderInventoryNameBytes = 64 << 20

// FolderInventory is an ephemeral, engine-owned inventory for a separately
// chosen duplicate-search folder. Neither its tree nor its location proof can
// be supplied through JSON or saved as the application's disk-scan snapshot.
// It is discovery evidence only, not a removal plan or content equality proof.
type FolderInventory struct {
	tree               *tree.Tree
	location           walk.InspectionLocation
	files, directories uint64
	problems           int
	elapsed            time.Duration
}

type FolderInventorySummary struct {
	Root        string        `json:"root"`
	Files       uint64        `json:"files"`
	Directories uint64        `json:"directories"`
	Problems    int           `json:"problems"`
	Elapsed     time.Duration `json:"elapsed"`
}

func (i *FolderInventory) Summary() FolderInventorySummary {
	return FolderInventorySummary{Root: i.location.Path(), Files: i.files, Directories: i.directories, Problems: i.problems, Elapsed: i.elapsed}
}

// Revalidate checks the selected namespace before later content work. The
// content reader and eventual review owner must additionally bind every file.
func (i *FolderInventory) Revalidate(ctx context.Context) error {
	if i == nil || i.tree == nil {
		return errors.New("folder inventory is unavailable; search the folder again")
	}
	return i.location.Revalidate(ctx)
}

// InspectFolder uses the platform's native reader without loading or replacing
// the saved disk scan. App-owned and synced subtrees are not traversed. The
// current provenance policy admits local folders; cloud/mount admission needs
// its separate explicit workflow and is not inferred from a path picker.
func InspectFolder(ctx context.Context, path string, progress func(walk.Progress)) (*FolderInventory, error) {
	return inspectFolder(ctx, path, false, progress)
}

func inspectFolder(ctx context.Context, path string, retainFiles bool, progress func(walk.Progress)) (*FolderInventory, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if err := CheckSearchFolder(path); err != nil {
		return nil, err
	}
	if err := PrepareContentReads(); err != nil {
		return nil, err
	}
	location, err := walk.ReadInspectionLocation(ctx, path)
	if err != nil {
		return nil, err
	}
	if err := CheckSearchFolder(location.ResolvedPath()); err != nil {
		return nil, err
	}
	info, err := os.Lstat(path)
	if err != nil {
		return nil, err
	}
	if !info.IsDir() {
		return nil, ErrInvalidScope
	}
	result, err := walk.InspectWithPolicy(ctx, walk.Options{Root: path, Threads: 4}, []string{path}, walk.InspectionPolicy{
		SkipNames: skipNames, SkipExtensions: bundleExts, SkipHiddenDirectories: true, SkipSyncedDirectories: true,
		RetainIndividualFiles: retainFiles,
		MaxEntries:            folderInventoryEntries, MaxNameBytes: folderInventoryNameBytes,
	}, 100*time.Millisecond, progress)
	if err != nil {
		return nil, err
	}
	if err := location.Revalidate(ctx); err != nil {
		return nil, err
	}
	return &FolderInventory{tree: result.Tree, location: location, files: result.Files, directories: result.Dirs, problems: len(result.Problems), elapsed: result.Elapsed}, nil
}
