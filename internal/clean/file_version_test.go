package clean

import (
	"context"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestRegularFileEditedAfterReviewStaysAtItsOriginalLocation(t *testing.T) {
	env, home := sandboxEnv(t)
	path := filepath.Join(home, "w", "reviewed.bin")
	mkfile(t, path, 1<<20)
	plan := planFor(t, env, path, finding.Regenerable)
	editKeepingSizeAndMtime(t, path)
	result, err := executor(env).Execute(context.Background(), plan, nil)
	if err != nil || result.Refused != 1 || result.Done != 0 || !exists(path) {
		t.Fatalf("same-inode edit was removed after review: %+v %v", result, err)
	}
}
