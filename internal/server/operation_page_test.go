package server

import (
	"fmt"
	"net/url"
	"slices"
	"testing"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/clean"
)

func TestOperationPageHTTPKeepsOlderReceiptsReachableAndLegacyContract(t *testing.T) {
	c, _ := cleanClient(t)
	for i := range 1055 {
		if err := c.app.OpLog().Append(clean.Op{ID: fmt.Sprintf("op-%04d", i)}); err != nil {
			t.Fatal(err)
		}
	}
	var health api.Health
	if code, _ := c.get("/api/v1/health", &health); code != 200 || !slices.Contains(health.Capabilities, "operation-pages-v1") {
		t.Fatalf("capability: %+v", health)
	}
	var legacy api.OpsResponse
	if code, _ := c.get("/api/v1/ops?limit=500", &legacy); code != 200 || len(legacy.Ops) != 500 {
		t.Fatalf("legacy: %d %+v", code, legacy)
	}
	var ids []string
	cursor := ""
	for {
		var page api.OperationPageResponse
		if code, _ := c.get("/api/v1/ops/page?limit=250&cursor="+url.QueryEscape(cursor), &page); code != 200 {
			t.Fatalf("page status=%d", code)
		}
		for _, op := range page.Ops {
			ids = append(ids, op.ID)
		}
		cursor = page.NextCursor
		if cursor == "" {
			break
		}
	}
	if len(ids) != 1055 || ids[1054] != "op-0000" {
		t.Fatalf("older history lost: %d", len(ids))
	}
	if code, _ := c.get("/api/v1/ops/page?cursor=broken", nil); code != 409 {
		t.Fatalf("invalid cursor=%d", code)
	}
}
