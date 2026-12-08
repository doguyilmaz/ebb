//go:build !darwin

package dupes

import "os"

func prepareContentRead() error         { return nil }
func locallyAvailable(os.FileInfo) bool { return true }
