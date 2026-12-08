package dupes

import (
	"errors"
	"path/filepath"
	"strings"

	"github.com/doguyilmaz/ebb/internal/tree"
)

var ErrExcludedScope = errors.New("choose a personal folder: duplicate search leaves app packages, libraries, hidden folders and dependencies intact")
var ErrInvalidScope = errors.New("choose a folder to search for duplicates")

// CheckSearchFolder applies the directory exclusions to the whole location,
// including ancestors above a scan root. Selecting a narrower folder must not
// bypass the policy used when walking a broader scan. This is a name policy,
// not proof of filesystem identity or permission to read/remove a file.
func CheckSearchFolder(path string) error {
	if !filepath.IsAbs(path) || strings.ContainsRune(path, 0) || filepath.Clean(path) != path {
		return ErrInvalidScope
	}
	for _, component := range strings.Split(path, string(filepath.Separator)) {
		if component != "" && skipped(component) {
			return ErrExcludedScope
		}
	}
	return nil
}

// ValidateScope runs before admitting asynchronous work and again at the
// engine entry point used by synchronous/CLI callers.
func ValidateScope(t *tree.Tree, root tree.ID) error {
	if t == nil || uint64(root) >= uint64(t.Len()) || t.Node(root).Kind != tree.KindDir {
		return ErrInvalidScope
	}
	return CheckSearchFolder(t.Path(root))
}
