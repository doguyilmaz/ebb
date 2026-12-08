package server

import (
	"net/http"
	"slices"
	"sync"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
)

func TestSharedOperationCapabilityRefusesAnIndependentWriter(t *testing.T) {
	c, root := scanned(t)
	var health api.Health
	if status, _ := c.get("/api/v1/health", &health); status != 200 || !slices.Contains(health.Capabilities, "shared-heavy-operations-v1") {
		t.Fatalf("shared work capability absent: %+v", health)
	}
	owner, err := app.New(c.app.Env)
	if err != nil {
		t.Fatal(err)
	}
	entered, release := make(chan struct{}), make(chan struct{})
	var once sync.Once
	resume := func() { once.Do(func() { close(release) }) }
	defer func() { resume(); <-owner.BeginShutdown() }()
	if err := owner.StartScan(app.ScanOptions{Root: root, Full: true}, nil, func(_ *app.ScanResult, _ error) { close(entered); <-release }); err != nil {
		t.Fatal(err)
	}
	<-entered
	status, body := c.post("/api/v1/scans", "", true, `{"full":true}`)
	if status != http.StatusConflict || body["code"] != "operation-busy" {
		t.Fatalf("independent writer was not refused: %d %+v", status, body)
	}
}
