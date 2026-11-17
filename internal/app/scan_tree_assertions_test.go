package app

import (
	"github.com/doguyilmaz/ebb/internal/tree"
	"testing"
)

// Compare every reachable node, independent of arena allocation order. Equal
// totals must not hide a missing path or compensating metadata errors.
func assertMatchingScanTrees(t *testing.T, got, want *tree.Tree) {
	t.Helper()
	nodes := func(tr *tree.Tree) map[string]tree.Node {
		result := map[string]tree.Node{}
		pending := []tree.ID{tr.Root()}
		for len(pending) > 0 {
			id := pending[len(pending)-1]
			pending = pending[:len(pending)-1]
			node := tr.Node(id)
			node.ID, node.Parent = 0, 0
			result[tr.Path(id)] = node
			pending = append(pending, tr.Children(id)...)
		}
		return result
	}
	actual, expected := nodes(got), nodes(want)
	if len(actual) != len(expected) {
		t.Fatalf("scan nodes %d, full nodes %d", len(actual), len(expected))
	}
	for path, want := range expected {
		if got, exists := actual[path]; !exists || got != want {
			t.Fatalf("node %s: scan %+v (exists %t), full %+v", path, got, exists, want)
		}
	}
}
