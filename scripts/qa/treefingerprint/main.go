// treefingerprint compares the recorded nodes of generated scan fixtures.
package main

import (
	"cmp"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"os"
	"slices"

	"github.com/doguyilmaz/ebb/internal/tree"
)

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: treefingerprint LAST.TREE")
		os.Exit(2)
	}
	if err := fingerprint(os.Args[1]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func fingerprint(path string) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()
	snapshot, err := tree.Load(file)
	if err != nil {
		return err
	}

	type entry struct {
		Path string
		Node tree.Node
	}
	entries := make([]entry, 0, snapshot.Len())
	pending := []tree.ID{snapshot.Root()}
	for len(pending) > 0 {
		id := pending[len(pending)-1]
		pending = append(pending[:len(pending)-1], snapshot.Children(id)...)
		node := snapshot.Node(id)
		// Parallel scans can allocate different arena indices for the same path.
		node.ID, node.Parent = 0, 0
		entries = append(entries, entry{Path: snapshot.Path(id), Node: node})
	}
	slices.SortFunc(entries, func(a, b entry) int { return cmp.Compare(a.Path, b.Path) })
	digest := sha256.New()
	encoder := json.NewEncoder(digest)
	for _, entry := range entries {
		if err := encoder.Encode(entry); err != nil {
			return err
		}
	}
	_, err = fmt.Printf("%x\n", digest.Sum(nil))
	return err
}
