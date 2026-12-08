package clean

import (
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

const duplicateReviewReceiptLimit = 8 << 20

// DuplicateReviewReceipt describes what the review left outside execution.
// It carries no filesystem proof and is never consulted for Trash or restore.
type DuplicateReviewReceipt struct {
	KeptCount      int  `json:"keptCount"`
	LocationsSaved bool `json:"locationsSaved"`
}

type DuplicateReviewLocations struct {
	PlanID string   `json:"planId"`
	Paths  []string `json:"paths"`
}

var ErrDuplicateReviewLocations = errors.New("no retained locations were recorded for this review")

func (l *OpLog) duplicateReviewPath(planID string) (string, error) {
	if len(planID) != 12 {
		return "", ErrDuplicateReviewLocations
	}
	if _, err := hex.DecodeString(planID); err != nil {
		return "", ErrDuplicateReviewLocations
	}
	return filepath.Join(filepath.Dir(l.path), "duplicate-review-"+planID+".json"), nil
}

// Keep the paths once per review, without expanding every history page or
// failing a file operation when optional presentation data cannot be saved.
func (l *OpLog) recordDuplicateReview(planID string, paths []string) *DuplicateReviewReceipt {
	receipt := &DuplicateReviewReceipt{KeptCount: len(paths)}
	path, err := l.duplicateReviewPath(planID)
	if err != nil {
		return receipt
	}
	budget := duplicateReviewReceiptLimit
	for _, location := range paths {
		budget -= len(location) + 3 // at least two quotes and a separator
		if budget < 0 {
			return receipt
		}
	}
	data, err := json.Marshal(DuplicateReviewLocations{PlanID: planID, Paths: paths})
	if err == nil && len(data) <= duplicateReviewReceiptLimit {
		receipt.LocationsSaved = state.WriteAtomic(path, data, 0o600) == nil
	}
	return receipt
}

func (l *OpLog) removeDuplicateReview(planID string) {
	if path, err := l.duplicateReviewPath(planID); err == nil {
		_ = os.Remove(path)
	}
}

func (l *OpLog) DuplicateReviewLocations(planID string) (DuplicateReviewLocations, error) {
	path, err := l.duplicateReviewPath(planID)
	if err != nil {
		return DuplicateReviewLocations{}, err
	}
	data, err := sys.ReadSmall(path, duplicateReviewReceiptLimit)
	if errors.Is(err, os.ErrNotExist) {
		return DuplicateReviewLocations{}, ErrDuplicateReviewLocations
	}
	if err != nil {
		return DuplicateReviewLocations{}, err
	}
	var locations DuplicateReviewLocations
	if json.Unmarshal(data, &locations) != nil || locations.PlanID != planID || len(locations.Paths) == 0 {
		return DuplicateReviewLocations{}, errors.New("the retained locations record could not be read")
	}
	return locations, nil
}
