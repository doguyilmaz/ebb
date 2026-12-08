package server

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/state"
	"github.com/doguyilmaz/ebb/internal/sys"
)

func savedToken(env sys.Env) string {
	data, err := os.ReadFile(filepath.Join(sys.StateDir(env), "ui-token"))
	if err == nil {
		if token := strings.TrimSpace(string(data)); len(token) >= 32 {
			return token
		}
	}
	return ""
}

// loadOrCreateOwnedToken is called only while engine.lock is owned.
func loadOrCreateOwnedToken(env sys.Env) (string, error) {
	if token := savedToken(env); token != "" {
		return token, nil
	}
	token := state.NewToken()
	return token, state.WriteAtomic(filepath.Join(sys.StateDir(env), "ui-token"), []byte(token+"\n"), 0o600)
}

// LoadOrCreateToken reuses a valid token immediately. Creation is serialized
// with engine startup. Contending clients wait briefly for that atomic save;
// they never rotate a token underneath an owning engine.
func LoadOrCreateToken(env sys.Env) (string, error) {
	if token := savedToken(env); token != "" {
		return token, nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	tick := time.NewTicker(10 * time.Millisecond)
	defer tick.Stop()
	for {
		if token := savedToken(env); token != "" {
			return token, nil
		}
		owner, err := OpenEngine(env)
		if err == nil {
			token := owner.Token()
			return token, owner.Close()
		}
		if !errors.Is(err, ErrEngineOwned) {
			return "", err
		}
		select {
		case <-ctx.Done():
			return "", ErrEngineOwned
		case <-tick.C:
		}
	}
}
