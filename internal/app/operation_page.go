package app

import (
	"context"
	"encoding/base64"
	"encoding/json"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
)

type operationPageCursor struct {
	Log      string `json:"l"`
	Receipts string `json:"r"`
}

func (a *App) OpsPage(ctx context.Context, cursor string, limit int) (api.OperationPageResponse, error) {
	log := a.OpLog()
	if cursor == "" {
		if err := a.recordInterruptedDeletion(log); err != nil {
			return api.OperationPageResponse{}, err
		}
	}
	a.mu.Lock()
	revision := a.restoreReceiptRevision
	entries := append([]restoreReceipt(nil), a.restoreReceipts...)
	a.mu.Unlock()
	var decoded operationPageCursor
	if cursor != "" {
		if len(cursor) > 2048 {
			return api.OperationPageResponse{}, clean.ErrHistoryCursor
		}
		data, err := base64.RawURLEncoding.DecodeString(cursor)
		if err != nil || json.Unmarshal(data, &decoded) != nil || decoded.Log == "" || decoded.Receipts != revision {
			return api.OperationPageResponse{}, clean.ErrHistoryCursor
		}
	}
	page, err := log.Page(ctx, decoded.Log, limit)
	if err != nil {
		return api.OperationPageResponse{}, err
	}
	a.mu.Lock()
	unchanged := a.restoreReceiptRevision == revision
	a.mu.Unlock()
	if !unchanged {
		return api.OperationPageResponse{}, clean.ErrHistoryCursor
	}
	response := api.OperationPageResponse{Ops: mergeRestoreReceiptEntries(page.Ops, entries, 0, cursor == ""), Source: page.Source}
	if page.NextCursor != "" {
		data, err := json.Marshal(operationPageCursor{Log: page.NextCursor, Receipts: revision})
		if err != nil {
			return api.OperationPageResponse{}, err
		}
		response.NextCursor = base64.RawURLEncoding.EncodeToString(data)
	}
	return response, nil
}
