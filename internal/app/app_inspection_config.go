package app

import (
	"crypto/sha256"
	"encoding/json"
	"slices"

	"github.com/doguyilmaz/ebb/internal/config"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func (a *App) appInspectionConfigStamp(cfg config.Config) [32]byte {
	protect := slices.Clone(cfg.Clean.Protect)
	slices.Sort(protect)
	data, _ := json.Marshal(struct {
		Home, State, Root, SharedLaunchAgents, SystemLaunchDaemons, SystemBrowserLibrary string
		Protect                                                                          []string
	}{a.Env.Home(), sys.StateDir(a.Env), cfg.Scan.Root, a.Env.SharedLaunchAgentDirectory(),
		a.Env.SystemLaunchDaemonDirectory(), a.Env.SystemBrowserLibrary(), protect})
	return sha256.Sum256(data)
}
