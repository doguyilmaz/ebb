//go:build !darwin || !cgo

package apps

func nativeAppSignature(string) AppSignature {
	return AppSignature{State: "unavailable", Groups: []string{}}
}
