package app

import (
	"fmt"

	"github.com/doguyilmaz/ebb/internal/api"
)

type RestoreAttentionError struct {
	Result api.RestoreResult
	Cause  error
}

func (e *RestoreAttentionError) Error() string {
	message := fmt.Sprintf("restored %s", e.Result.Operation.Path)
	if !e.Result.ReceiptSaved {
		message += "; could not save its restore receipt: " + e.Result.Operation.LogError
	}
	if e.Result.ScanError != "" {
		message += "; could not refresh the scan; scan again to update displayed files: " + e.Result.ScanError
	}
	return message
}
func (e *RestoreAttentionError) Unwrap() error { return e.Cause }
