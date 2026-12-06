package app

import (
	"context"
	"encoding/hex"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"unicode"

	"github.com/doguyilmaz/ebb/internal/apps"
)

var ErrAppConfigurationRecord = errors.New("the completed app removal record could not be verified")
var ErrAppConfigurationReturned = errors.New("the app’s original location is in use again")

type AppConfigurationReferences struct {
	OperationID  string `json:"operationId"`
	OriginalPath string `json:"originalPath"`
	apps.ConfigurationReferences
}

func (a *App) AppConfigurationReferences(ctx context.Context, operationID string) (AppConfigurationReferences, error) {
	var empty AppConfigurationReferences
	planID, index, complete := strings.Cut(operationID, "-")
	if !apps.DirectInspectionSupported || !complete || len(planID) != 12 || len(index) > 10 {
		return empty, ErrAppConfigurationRecord
	}
	if _, err := hex.DecodeString(planID); err != nil {
		return empty, ErrAppConfigurationRecord
	}
	if _, err := strconv.ParseUint(index, 10, 32); err != nil {
		return empty, ErrAppConfigurationRecord
	}
	log, cursor := a.OpLog(), ""
	restored := false
	for {
		page, err := log.Page(ctx, cursor, 100)
		if err != nil {
			return empty, err
		}
		for _, op := range page.Ops {
			if op.ID == "undo-"+operationID && op.Action == "undo" && op.Result == "done" {
				restored = true
			}
			if op.ID != operationID {
				continue
			}
			path := op.Path
			if op.PlanID != planID || op.AppContext == nil || op.AppContext.Role != "application" || op.Action != "trash" || op.Result != "done" ||
				op.TrashIdentity == "" || !filepath.IsAbs(op.TrashURL) || op.LogError != "" || len(path) > 4096 || !filepath.IsAbs(path) ||
				filepath.Clean(path) != path || !strings.EqualFold(filepath.Ext(path), ".app") || strings.ContainsFunc(path, unicode.IsControl) {
				return empty, ErrAppConfigurationRecord
			}
			physical := a.Links.Real(macOSPrivatePath(path))
			parent, err := removedAppParent(physical)
			if err != nil {
				return empty, err
			}
			if restored {
				return empty, ErrAppConfigurationRecord
			}
			result, err := apps.FindConfigurationReferences(ctx, a.Env.Home(), []string{path, physical, a.Links.Display(physical)})
			if err != nil {
				return empty, err
			}
			current, err := removedAppParent(physical)
			if err != nil {
				return empty, err
			}
			if !os.SameFile(parent, current) {
				return empty, ErrAppConfigurationRecord
			}
			return AppConfigurationReferences{OperationID: operationID, OriginalPath: path, ConfigurationReferences: result}, nil
		}
		if page.NextCursor == "" {
			return empty, ErrAppConfigurationRecord
		}
		cursor = page.NextCursor
	}
}

func removedAppParent(path string) (os.FileInfo, error) {
	_, err := os.Lstat(path)
	if err == nil {
		return nil, ErrAppConfigurationReturned
	}
	if !errors.Is(err, os.ErrNotExist) {
		return nil, ErrAppConfigurationRecord
	}
	parent, err := os.Stat(filepath.Dir(path))
	if err != nil || !parent.IsDir() {
		return nil, ErrAppConfigurationRecord
	}
	return parent, nil
}
