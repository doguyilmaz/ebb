package app

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/config"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

var ErrSettingsChanged = errors.New("saved preferences changed since this draft was opened")

func settingsFromConfig(c config.Config) api.Settings {
	protect := slices.Clone(c.Clean.Protect)
	if protect == nil {
		protect = []string{}
	}
	return api.Settings{Root: c.Scan.Root, Threads: c.Scan.Threads, StaleDays: c.Scan.StaleDays, LargeFile: c.Scan.LargeFile, Protect: protect,
		BackgroundScans: c.Daemon.Scans, LowSpaceGB: c.Daemon.LowSpaceGB}
}

func (a *App) Settings() api.Settings { return settingsFromConfig(a.reloadConfig()) }

// SaveSettings validates and stores scan and cleanup preferences.
func (a *App) SaveSettings(s api.Settings) (api.Settings, error) {
	return a.EditSettings(func(api.Settings) (api.Settings, error) { return s, nil })
}

func (a *App) SaveSettingsIfCurrent(expected, desired api.Settings) (api.Settings, error) {
	return a.EditSettings(func(current api.Settings) (api.Settings, error) {
		if current.Root != expected.Root || current.Threads != expected.Threads || current.StaleDays != expected.StaleDays ||
			current.LargeFile != expected.LargeFile || !slices.Equal(current.Protect, expected.Protect) ||
			current.BackgroundScans != expected.BackgroundScans || current.LowSpaceGB != expected.LowSpaceGB {
			return api.Settings{}, ErrSettingsChanged
		}
		return desired, nil
	})
}

// EditSettings resolves partial writes and their authorization against the same
// saved values that will be replaced, while holding the config write lease.
func (a *App) EditSettings(edit func(api.Settings) (api.Settings, error)) (api.Settings, error) {
	unlock, err := a.lockConfig()
	if err != nil {
		return api.Settings{}, err
	}
	defer unlock()
	c := a.reloadConfig()
	s, err := edit(settingsFromConfig(c))
	if err != nil {
		return api.Settings{}, err
	}
	if s.Threads < 0 || s.Threads > 64 {
		return api.Settings{}, errors.New("threads must be between 0 (automatic) and 64")
	}
	if s.StaleDays < 1 || s.StaleDays > 3650 {
		return api.Settings{}, errors.New("stale days must be between 1 and 3650")
	}
	var size rules.Size
	if err := size.UnmarshalText([]byte(s.LargeFile)); err != nil || size < 1<<20 {
		return api.Settings{}, fmt.Errorf("large file threshold %q must be a size like 1GiB", s.LargeFile)
	}
	if s.LowSpaceGB < 0 || s.LowSpaceGB > 100_000 {
		return api.Settings{}, errors.New("the low space warning must be between 0 (never) and 100000 GB")
	}
	if s.Root != "" {
		if st, err := os.Stat(rules.Expand(a.Env, s.Root)); err != nil || !st.IsDir() {
			return api.Settings{}, fmt.Errorf("scan root %q is not a folder", s.Root)
		}
	}
	c.Scan.Root, c.Scan.Threads, c.Scan.StaleDays, c.Scan.LargeFile, c.Clean.Protect = s.Root, s.Threads, s.StaleDays, s.LargeFile, slices.Clone(s.Protect)
	c.Daemon.Scans, c.Daemon.LowSpaceGB = s.BackgroundScans, s.LowSpaceGB
	if err := a.SaveConfig(c); err != nil {
		return api.Settings{}, err
	}
	return settingsFromConfig(c), nil
}

func (a *App) lockConfig() (func(), error) {
	a.cfgMu.Lock()
	lease, err := state.TryLease(filepath.Join(sys.ConfigDir(a.Env), "config-write.lock"))
	if errors.Is(err, state.ErrLeaseUnsupported) {
		return a.cfgMu.Unlock, nil
	}
	if err != nil {
		a.cfgMu.Unlock()
		return nil, err
	}
	return func() {
		_ = lease.Close()
		a.cfgMu.Unlock()
	}, nil
}
