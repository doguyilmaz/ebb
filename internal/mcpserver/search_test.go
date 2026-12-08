package mcpserver

import (
	"context"
	"errors"
	"testing"

	"github.com/doguyilmaz/ebb/internal/app"
)

func TestLocalSearchForwardsCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, err := Local(&app.App{}, "test").Search(ctx, "cache")
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("local search cancellation not forwarded: %v", err)
	}
}
