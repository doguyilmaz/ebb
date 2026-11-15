//go:build !darwin

package walk

import "errors"

func inspectionLocationStat(string) (inspectionLocationStamp, error) {
	return inspectionLocationStamp{}, errors.New("native inspection ancestry is only available on macOS")
}
