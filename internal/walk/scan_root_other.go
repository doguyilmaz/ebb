//go:build !darwin

package walk

func captureScanRoot(string, *[2]int32) (MountedScanRoot, error) {
	return MountedScanRoot{}, ErrScanRootBindingUnsupported
}
func openBoundScanRoot(string, string) (*boundScanRoot, error) {
	return nil, ErrScanRootBindingUnsupported
}
