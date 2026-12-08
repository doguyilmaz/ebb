//go:build !darwin

package walk

import "os"

func captureScanRoot(string, *[2]int32) (MountedScanRoot, error) {
	return MountedScanRoot{}, ErrScanRootBindingUnsupported
}
func openBoundScanRoot(string, string) (*boundScanRoot, error) {
	return nil, ErrScanRootBindingUnsupported
}

func (*boundScanRoot) openFile(string) (*os.File, error) {
	return nil, ErrScanRootBindingUnsupported
}
