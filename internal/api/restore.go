package api

import "github.com/doguyilmaz/ebb/internal/clean"

// RestoreResult only accompanies a file that has already been put back.
type RestoreResult struct {
	Operation    clean.Op `json:"operation"`
	ReceiptSaved bool     `json:"receiptSaved"`
	ScanError    string   `json:"scanError,omitempty"`
}

type RestoreFailure struct {
	Error  string        `json:"error"`
	Code   string        `json:"code"`
	Result RestoreResult `json:"result"`
}
