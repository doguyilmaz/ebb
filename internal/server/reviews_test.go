package server

import (
	"errors"
	"net/http"
	"testing"

	"github.com/doguyilmaz/ebb/internal/app"
)

func TestReviewQueueIncludesLocalAndApprovedRequestsAndCanDiscard(t *testing.T) {
	c, _ := cleanClient(t)
	_, local := c.post("/api/v1/plans", "", true, `{"findingIds":["t.cache"],"source":"ui"}`)
	_, external := c.post("/api/v1/plans", "", true, `{"findingIds":["t.cache"],"source":"mcp"}`)
	id := local["id"].(string)
	var queue struct {
		Reviews []struct {
			Plan struct {
				ID string `json:"id"`
			} `json:"plan"`
			State string `json:"state"`
		} `json:"reviews"`
	}
	if code, _ := c.get("/api/v1/reviews", &queue); code != 200 || len(queue.Reviews) != 2 {
		t.Fatalf("unfinished local reviews are not reachable: %d %+v", code, queue)
	}
	if code, _ := c.post("/api/v1/plans/"+external["id"].(string)+"/approve", "", true, ""); code != 200 {
		t.Fatal("could not approve external review")
	}
	if code, _ := c.get("/api/v1/reviews", &queue); code != 200 || len(queue.Reviews) != 2 {
		t.Fatal("approval silently hid an unexecuted review")
	}
	if code, out := c.post("/api/v1/plans/"+id+"/discard", "", true, ""); code != 204 {
		t.Fatalf("discard %d %v", code, out)
	}
	if code, _ := c.post("/api/v1/plans/"+id+"/execute", "", true, ""); code != 404 {
		t.Fatal("discarded review remained executable")
	}
	if code, _ := c.get("/api/v1/reviews", &queue); code != 200 || len(queue.Reviews) != 1 || queue.Reviews[0].Plan.ID != external["id"] || queue.Reviews[0].State != "approved" {
		t.Fatalf("discard disturbed a different client: %+v", queue)
	}
}

func TestReviewSyncScopeConflictOffersARescan(t *testing.T) {
	for _, cause := range []error{app.ErrReviewSyncScope, app.ErrReviewDirectoryChanged, app.ErrReviewOnlineOnly} {
		var response *httpError
		if !errors.As(planError(cause), &response) || response.status != http.StatusConflict ||
			response.code != "scan-location-protected" || response.msg != cause.Error() {
			t.Fatalf("scope refusal lost its conflict and recovery message: %+v", response)
		}
	}
}
