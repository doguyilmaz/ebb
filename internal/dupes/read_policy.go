package dupes

// PrepareContentReads must precede native metadata inspection as well as the
// digest itself when a selected file is being checked on macOS.
func PrepareContentReads() error { return prepareContentRead() }
