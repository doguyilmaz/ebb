package walk

import (
	"errors"
	"path/filepath"
	"strings"
)

// pathSelection is immutable once readers start. Ancestors may be listed to
// reach a selection, but their unselected entries never enter the tree.
type pathSelection struct {
	roots     map[string]bool
	ancestors map[string]bool
}

func newPathSelection(root, ioRoot string, paths []string) (*pathSelection, error) {
	if paths == nil {
		return nil, nil
	}
	if len(paths) == 0 || len(paths) > 4096 {
		return nil, errors.New("inspection needs between one and 4096 selected paths")
	}
	s := &pathSelection{roots: map[string]bool{}, ancestors: map[string]bool{}}
	bytes := 0
	for _, path := range paths {
		bytes += len(path)
		if bytes > 1<<20 || !filepath.IsAbs(path) || filepath.Clean(path) != path || strings.ContainsRune(path, 0) {
			return nil, errors.New("inspection paths must be bounded plain absolute paths")
		}
		rel, err := filepath.Rel(root, path)
		if err != nil || rel == ".." || strings.HasPrefix(rel, ".."+string(filepath.Separator)) {
			return nil, errors.New("inspection path is outside its root")
		}
		real := filepath.Join(ioRoot, rel)
		s.roots[real] = true
		if real == ioRoot {
			continue
		}
		for parent := filepath.Dir(real); ; parent = filepath.Dir(parent) {
			s.ancestors[parent] = true
			if parent == ioRoot {
				break
			}
		}
	}
	return s, nil
}

func (s *pathSelection) complete(path string) bool {
	for {
		if s.roots[path] {
			return true
		}
		parent := filepath.Dir(path)
		if parent == path {
			return false
		}
		path = parent
	}
}

func (s *pathSelection) contains(path string) bool { return s.ancestors[path] || s.complete(path) }
