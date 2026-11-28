package dupes

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// Metadata discovery is separate from the native analyzers' work batches.
// Limits count skipped paths as well, and overflow fails the entire catalog.
const MaxImageCandidates = 20_000
const MaxPDFCandidates = 512
const MaxImageFileBytes uint64 = 32 << 20

var ErrImageCandidateLimit = errors.New("this folder exceeds the visual comparison limit; choose a smaller folder")
var ErrImageCandidateUnavailable = errors.New("visual inventory changed or is unavailable; search the folder again")

// ImageCandidate is display/read metadata, never content equality or removal
// authority. It includes shared files because visual comparison is not reclaiming.
type ImageCandidate struct {
	Path         string    `json:"path"`
	LogicalBytes uint64    `json:"logicalBytes"`
	Modified     int64     `json:"modified"`
	Stamp        FileStamp `json:"stamp"`
}

type ImageCandidateSkip struct {
	Path   string `json:"path"`
	Reason string `json:"reason"`
}

type ImageCandidateReport struct {
	Root                  string               `json:"root"`
	Time                  time.Time            `json:"time"`
	Candidates            []ImageCandidate     `json:"candidates"`
	Skipped               []ImageCandidateSkip `json:"skipped"`
	EncodedBytes          uint64               `json:"encodedBytes"`
	ObservedFiles         uint64               `json:"observedFiles"`
	NonImageFiles         uint64               `json:"nonImageFiles"`
	IncompleteDirectories uint64               `json:"incompleteDirectories"`
	Problems              int                  `json:"problems"`
	Elapsed               time.Duration        `json:"elapsed"`
}

// ImageCandidates owns ephemeral root/parent provenance. JSON cannot recreate
// its admission. No tree, descriptors or content bytes survive discovery.
type ImageCandidates struct {
	report   ImageCandidateReport
	location walk.InspectionLocation
	parents  map[string]walk.InspectionLocation
	byPath   map[string]ImageCandidate
}

func InspectImageCandidates(ctx context.Context, path string, progress func(walk.Progress)) (*ImageCandidates, error) {
	return inspectVisualCandidates(ctx, path, false, progress)
}

func InspectPDFCandidates(ctx context.Context, path string, progress func(walk.Progress)) (*ImageCandidates, error) {
	return inspectVisualCandidates(ctx, path, true, progress)
}

func inspectVisualCandidates(ctx context.Context, path string, pdf bool, progress func(walk.Progress)) (*ImageCandidates, error) {
	start := time.Now()
	inventory, err := inspectFolder(ctx, path, "", nil, true, progress)
	if err != nil {
		return nil, err
	}
	return visualCandidates(ctx, inventory, pdf, start, progress)
}

func visualCandidates(ctx context.Context, inventory *FolderInventory, pdf bool, start time.Time, progress func(walk.Progress)) (*ImageCandidates, error) {
	if err := inventory.Revalidate(ctx); err != nil {
		return nil, err
	}
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)
	reader := folderReader{root: inventory.location, cancel: cancel, parents: map[string]walk.InspectionLocation{}}
	owner := &ImageCandidates{location: inventory.location, parents: map[string]walk.InspectionLocation{}, byPath: map[string]ImageCandidate{}}
	owner.report = ImageCandidateReport{Root: inventory.location.Path(), Time: start, ObservedFiles: inventory.files, Problems: inventory.problems,
		Candidates: []ImageCandidate{}, Skipped: []ImageCandidateSkip{}}
	limit, phase := MaxImageCandidates, "checking-images"
	if pdf {
		limit, phase = MaxPDFCandidates, "checking-pdfs"
	}
	publish := func(force bool) {
		count := len(owner.report.Candidates) + len(owner.report.Skipped)
		if progress != nil && (force || count == 1 || count%16 == 0) {
			progress(walk.Progress{Phase: phase, Files: uint64(count), Bytes: owner.report.EncodedBytes,
				Path: owner.report.Root, Elapsed: time.Since(start)})
		}
	}
	publish(true)
	for index := 0; index < inventory.tree.Len(); index++ {
		if err := ctx.Err(); err != nil {
			return nil, context.Cause(ctx)
		}
		node := inventory.tree.Node(tree.ID(index))
		if node.Kind == tree.KindDir {
			if node.Flags&(tree.FlagPartial|tree.FlagDenied|tree.FlagMount|tree.FlagSyncRoot) != 0 {
				owner.report.IncompleteDirectories++
			}
			continue
		}
		if (pdf && !strings.EqualFold(filepath.Ext(node.Name), ".pdf")) || (!pdf && !imageCandidateExtension(node.Name)) {
			owner.report.NonImageFiles++
			continue
		}
		if len(owner.report.Candidates)+len(owner.report.Skipped) >= limit {
			return nil, ErrImageCandidateLimit
		}
		path := inventory.tree.Path(node.ID)
		if len(path) > 4096 || !utf8.ValidString(path) {
			return nil, ErrImageCandidateUnavailable
		}
		skip := func(reason string) {
			owner.report.Skipped = append(owner.report.Skipped, ImageCandidateSkip{Path: path, Reason: reason})
			publish(false)
		}
		if node.Kind != tree.KindFile || node.Flags&tree.FlagPartial != 0 {
			skip("unavailable")
			continue
		}
		if node.Logical == 0 {
			skip("empty")
			continue
		}
		if node.Logical > MaxImageFileBytes {
			skip("too-large")
			continue
		}
		proof, err := reader.parent(ctx, path)
		if cause := context.Cause(ctx); cause != nil {
			return nil, cause
		}
		if err != nil {
			skip("location-unavailable")
			continue
		}
		if err = proof.Revalidate(ctx); err != nil {
			skip("location-changed")
			continue
		}
		info, err := os.Lstat(path)
		observed, ok := stamp(info)
		if err != nil || !ok || !observed.Verifiable() || !locallyAvailable(info) ||
			observed.Size != int64(node.Logical) || observed.Modified/1_000_000_000 != node.MaxMtime || uint64(observed.Dev) != inventory.location.Device() {
			skip("changed")
			continue
		}
		if err = proof.Revalidate(ctx); err != nil {
			skip("location-changed")
			continue
		}
		candidate := ImageCandidate{Path: path, LogicalBytes: node.Logical, Modified: observed.Modified / 1_000_000_000, Stamp: observed}
		owner.byPath[path] = candidate
		owner.parents[filepath.Dir(path)] = proof
		owner.report.Candidates = append(owner.report.Candidates, candidate)
		owner.report.EncodedBytes += node.Logical
		publish(false)
	}
	publish(true)
	if err := owner.Revalidate(ctx); err != nil {
		return nil, err
	}
	slices.SortFunc(owner.report.Candidates, func(a, b ImageCandidate) int { return strings.Compare(a.Path, b.Path) })
	slices.SortFunc(owner.report.Skipped, func(a, b ImageCandidateSkip) int { return strings.Compare(a.Path, b.Path) })
	if err := ctx.Err(); err != nil {
		return nil, context.Cause(ctx)
	}
	owner.report.Elapsed = time.Since(start)
	return owner, nil
}

func imageCandidateExtension(name string) bool {
	switch strings.ToLower(filepath.Ext(name)) {
	case ".png", ".jpg", ".jpeg", ".heic", ".heif", ".tif", ".tiff", ".gif", ".bmp", ".webp", ".avif":
		return true
	default:
		return false
	}
}

func (i *ImageCandidates) Snapshot() ImageCandidateReport {
	result := i.report
	result.Candidates = slices.Clone(result.Candidates)
	result.Skipped = slices.Clone(result.Skipped)
	return result
}

func (i *ImageCandidates) Revalidate(ctx context.Context) error {
	if i == nil || i.byPath == nil {
		return ErrImageCandidateUnavailable
	}
	if err := i.location.Revalidate(ctx); err != nil {
		return err
	}
	for _, proof := range i.parents {
		if err := proof.Revalidate(ctx); err != nil {
			return err
		}
	}
	for _, candidate := range i.byPath {
		if err := ctx.Err(); err != nil {
			return err
		}
		if err := candidate.Stamp.Check(candidate.Path); err != nil {
			return err
		}
	}
	// A path recheck may traverse ancestors; close the metadata observation with
	// the same parent/root proofs. The eventual content reader checks them again.
	for _, proof := range i.parents {
		if err := proof.Revalidate(ctx); err != nil {
			return err
		}
	}
	return i.location.Revalidate(ctx)
}

// RevalidateImage accepts only a path already admitted by this live owner.
// A later content read must still bind the returned stamp and no-follow ancestry.
func (i *ImageCandidates) RevalidateImage(ctx context.Context, path string) (ImageCandidate, error) {
	if i == nil || i.byPath == nil {
		return ImageCandidate{}, ErrImageCandidateUnavailable
	}
	candidate, ok := i.byPath[path]
	if !ok {
		return ImageCandidate{}, ErrImageCandidateUnavailable
	}
	if err := i.location.Revalidate(ctx); err != nil {
		return ImageCandidate{}, err
	}
	proof, ok := i.parents[filepath.Dir(path)]
	if !ok {
		return ImageCandidate{}, ErrImageCandidateUnavailable
	}
	if err := proof.Revalidate(ctx); err != nil {
		return ImageCandidate{}, err
	}
	if err := candidate.Stamp.Check(path); err != nil {
		return ImageCandidate{}, err
	}
	if err := proof.Revalidate(ctx); err != nil {
		return ImageCandidate{}, err
	}
	return candidate, ctx.Err()
}

// RetainedBytes is a conservative admission estimate, not measured RSS.
func (i *ImageCandidates) RetainedBytes() uint64 {
	if i == nil {
		return 0
	}
	bytes := i.location.RetainedBytes() + 512 + uint64(len(i.report.Root))
	for path, proof := range i.parents {
		bytes += uint64(len(path)) + proof.RetainedBytes() + 128
	}
	bytes += uint64(cap(i.report.Candidates))*128 + uint64(cap(i.report.Skipped))*48
	for _, candidate := range i.report.Candidates {
		bytes += uint64(len(candidate.Path))*2 + 256
	}
	for _, skipped := range i.report.Skipped {
		bytes += uint64(len(skipped.Path) + len(skipped.Reason))
	}
	return bytes
}
