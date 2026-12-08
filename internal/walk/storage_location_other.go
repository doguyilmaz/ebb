//go:build !darwin

package walk

import "context"

func observeStorageFolder(string) (StorageFolder, error) {
	return StorageFolder{}, ErrStorageMetadataUnavailable
}

func storageFolderNames(context.Context, string, int) ([]string, bool, error) {
	return nil, false, ErrStorageMetadataUnavailable
}
