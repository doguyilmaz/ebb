//go:build !darwin

package walk

func beginReaderIOPolicy(bool) func() { return func() {} }

func newReader(kind string) reader { return genericReader{} }
