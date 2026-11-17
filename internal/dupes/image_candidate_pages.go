package dupes

import (
	"slices"
	"time"
)

// Summary is metadata-only: status polling never copies thousands of paths.
type ImageCandidateSummary struct {
	Root                  string        `json:"root"`
	Time                  time.Time     `json:"time"`
	Candidates            int           `json:"candidates"`
	Skipped               int           `json:"skipped"`
	EncodedBytes          uint64        `json:"encodedBytes"`
	ObservedFiles         uint64        `json:"observedFiles"`
	NonImageFiles         uint64        `json:"nonImageFiles"`
	IncompleteDirectories uint64        `json:"incompleteDirectories"`
	Problems              int           `json:"problems"`
	Elapsed               time.Duration `json:"elapsed"`
}

type ImageCandidatePage struct {
	Offset     int                   `json:"offset"`
	Limit      int                   `json:"limit"`
	Summary    ImageCandidateSummary `json:"summary"`
	Candidates []ImageCandidate      `json:"candidates"`
	Skipped    []ImageCandidateSkip  `json:"skipped"`
}

func (i *ImageCandidates) Summary() ImageCandidateSummary {
	r := i.report
	return ImageCandidateSummary{Root: r.Root, Time: r.Time, Candidates: len(r.Candidates), Skipped: len(r.Skipped), EncodedBytes: r.EncodedBytes,
		ObservedFiles: r.ObservedFiles, NonImageFiles: r.NonImageFiles, IncompleteDirectories: r.IncompleteDirectories, Problems: r.Problems, Elapsed: r.Elapsed}
}

// Both independently sorted lists use the same offset. Their explicit total
// counts distinguish a bounded page from a complete catalog. A caller stops
// after reaching the larger count. No caller receives mutable owner storage.
func (i *ImageCandidates) Page(offset, limit int) (ImageCandidatePage, error) {
	if i == nil || i.byPath == nil || offset < 0 || limit < 1 || limit > 256 || offset > max(len(i.report.Candidates), len(i.report.Skipped)) {
		return ImageCandidatePage{}, ErrImageCandidateUnavailable
	}
	candidates, skipped := i.report.Candidates, i.report.Skipped
	return ImageCandidatePage{Offset: offset, Limit: limit, Summary: i.Summary(),
		Candidates: slices.Clone(candidates[min(offset, len(candidates)):min(offset+limit, len(candidates))]),
		Skipped:    slices.Clone(skipped[min(offset, len(skipped)):min(offset+limit, len(skipped))])}, nil
}
