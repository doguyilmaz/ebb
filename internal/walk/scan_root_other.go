//go:build !darwin

package walk

func captureScanRootIdentity(string, bool) (string, error) { return "", ErrScanRootBindingUnsupported }
func openBoundScanRoot(string, string) (*boundScanRoot, error) {
	return nil, ErrScanRootBindingUnsupported
}
