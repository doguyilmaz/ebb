//go:build !darwin

package storage

import "context"

func DropboxFolders(ctx context.Context, home string) ([]string, error) { return nil, ctx.Err() }
