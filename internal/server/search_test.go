package server

import (
	"context"
	"errors"
	"net/http/httptest"
	"testing"

	"github.com/doguyilmaz/ebb/internal/app"
)

func TestSearchForwardsRequestCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	s := New(&app.App{}, "test", "fixture")
	r := httptest.NewRequest("GET", "/api/v1/search?q=cache", nil).WithContext(ctx)
	_, err := s.adapt(s.search)(httptest.NewRecorder(), r)
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("request cancellation not forwarded: %v", err)
	}
}
