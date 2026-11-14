package svc

import (
	"context"
	"path/filepath"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// The launchd label stays stable, while the owning app can have a distinct
// identifier (for example the native build). This is presentation metadata.
func (s Service) bundleIdentifier() string {
	bundle := sys.AppBundlePath(s.Exe)
	if bundle == "" {
		return ""
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	values, err := plist.Strings(ctx, s.Env, filepath.Join(bundle, "Contents", "Info.plist"), "CFBundleIdentifier")
	if id := values["CFBundleIdentifier"]; err == nil && id != "" && !strings.ContainsFunc(id, func(r rune) bool {
		return !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || r == '.' || r == '-')
	}) {
		return id
	}
	// Keep the existing classic-app definition readable even if that old
	// installation is currently missing. Do not assign its ID to another app.
	if strings.EqualFold(filepath.Base(bundle), "ebb.app") {
		return Label
	}
	return ""
}
