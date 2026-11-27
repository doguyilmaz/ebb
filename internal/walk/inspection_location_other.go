//go:build !darwin

package walk

import "errors"

func inspectionLocationProofStat(string, bool) (inspectionLocationStamp, error) {
	return inspectionLocationStamp{}, errors.New("native inspection ancestry is only available on macOS")
}
