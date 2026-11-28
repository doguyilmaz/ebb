package dupes

import (
	"context"
	"crypto/sha256"
	"fmt"
	"path/filepath"
	"testing"
)

func TestDigestSampleBoundariesMatchExpectedContent(t *testing.T) {
	var buffer digestBuffer
	for _, size := range []int{1 << 20, 1, sample - 1, sample, sample + 1, 2*sample - 1, 2 * sample, 2*sample + 1, 0} {
		t.Run(fmt.Sprint(size), func(t *testing.T) {
			data := content(byte(size)^7, size)
			path := filepath.Join(t.TempDir(), "sample.bin")
			write(t, path, data)
			for _, sampled := range []bool{false, true} {
				expected := data
				if sampled && size > 2*sample {
					expected = append(append([]byte{}, data[:sample]...), data[size-sample:]...)
				}
				got, _, err := readDigestWithOpener(context.Background(), path, uint64(size), sampled, &buffer, nil)
				if want := fmt.Sprintf("%x", sha256.Sum256(expected)); err != nil || got != want {
					t.Fatalf("sampled=%t digest %s, want %s: %v", sampled, got, want, err)
				}
			}
		})
	}
}
