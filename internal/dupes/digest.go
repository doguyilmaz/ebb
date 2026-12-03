package dupes

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"syscall"
)

var errChanged = errors.New("file changed while duplicate content was being checked")

// A matching worker owns one buffer for its current pass. It allocates only
// after admitting a read and keeps no storage between passes or searches.
type digestBuffer struct {
	bytes  []byte
	onRead func(int)
}

func (b *digestBuffer) sized(size int) []byte {
	if cap(b.bytes) < size {
		b.bytes = make([]byte, size)
	}
	return b.bytes[:size]
}

func digestCandidate(ctx context.Context, c *cand, sampled bool, buffer *digestBuffer) (string, error) {
	return digestCandidateWithOpener(ctx, c, sampled, buffer, nil)
}

func digestCandidateWithOpener(ctx context.Context, c *cand, sampled bool, buffer *digestBuffer, open func(string) (*os.File, error)) (string, error) {
	hash, checked, err := readDigestWithOpener(ctx, c.path, c.size, sampled, buffer, open)
	if err != nil {
		return "", err
	}
	if c.stamp != nil && *c.stamp != checked {
		return "", errChanged
	}
	c.stamp, c.hash, c.mtime = &checked, hash, checked.Modified/1_000_000_000
	return hash, nil
}

func digest(ctx context.Context, path string, size uint64, sampled bool) (string, error) {
	hash, _, err := readDigest(ctx, path, size, sampled)
	return hash, err
}

// readDigest never follows a replacement leaf symlink or waits for a FIFO
// writer. Only a regular file of the candidate size can be hashed, and both
// the descriptor and the path must still match after the bounded read.
func readDigest(ctx context.Context, path string, size uint64, sampled bool) (string, FileStamp, error) {
	var buffer digestBuffer
	return readDigestWithOpener(ctx, path, size, sampled, &buffer, nil)
}

func readDigestWithOpener(ctx context.Context, path string, size uint64, sampled bool, buffer *digestBuffer, open func(string) (*os.File, error)) (string, FileStamp, error) {
	if err := ctx.Err(); err != nil {
		return "", FileStamp{}, err
	}
	if err := prepareContentRead(); err != nil {
		return "", FileStamp{}, err
	}
	before, err := os.Lstat(path)
	if err != nil {
		return "", FileStamp{}, err
	}
	initial, ok := stamp(before)
	if !ok || uint64(initial.Size) != size || !locallyAvailable(before) {
		return "", FileStamp{}, errChanged
	}
	if open == nil {
		open = func(path string) (*os.File, error) {
			return os.OpenFile(path, os.O_RDONLY|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
		}
	}
	f, err := open(path)
	if err != nil {
		return "", FileStamp{}, err
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil {
		return "", FileStamp{}, err
	}
	checked, ok := stamp(fi)
	if !ok || uint64(checked.Size) != size || initial != checked || !locallyAvailable(fi) {
		return "", FileStamp{}, errChanged
	}
	noCache(f)
	h := sha256.New()
	bufferSize := 1 << 20
	if sampled {
		// Both end samples reuse the same 64 KiB buffer. Allocating the full
		// streaming buffer here spent 1 MiB even on rejected size peers.
		bufferSize = int(min(int64(sample), checked.Size))
	}
	buf := buffer.sized(bufferSize)
	if !sampled {
		n, err := io.CopyBuffer(h, io.LimitReader(ctxReader{ctx, f, buffer.onRead}, checked.Size), buf)
		if err != nil {
			return "", FileStamp{}, err
		}
		if n != checked.Size {
			return "", FileStamp{}, errChanged
		}
	} else {
		reader := ctxReader{ctx: ctx, r: f}
		n, err := io.ReadFull(reader, buf[:min(sample, checked.Size)])
		if err != nil {
			return "", FileStamp{}, err
		}
		h.Write(buf[:n])
		if size > 2*sample {
			if err := ctx.Err(); err != nil {
				return "", FileStamp{}, err
			}
			if _, err := f.ReadAt(buf[:sample], checked.Size-sample); err != nil {
				return "", FileStamp{}, err
			}
			h.Write(buf[:sample])
		} else if size > sample {
			n, err := io.ReadFull(reader, buf[:checked.Size-sample])
			if err != nil {
				return "", FileStamp{}, err
			}
			h.Write(buf[:n])
		}
	}
	if err := ctx.Err(); err != nil {
		return "", FileStamp{}, err
	}
	after, err := f.Stat()
	if err != nil || !checked.Matches(after) {
		return "", FileStamp{}, errChanged
	}
	if err := checked.Check(path); err != nil {
		return "", FileStamp{}, errChanged
	}
	return hex.EncodeToString(h.Sum(nil)), checked, nil
}

// ctxReader checks cancellation between file reads.
type ctxReader struct {
	ctx    context.Context
	r      io.Reader
	onRead func(int)
}

func (c ctxReader) Read(p []byte) (int, error) {
	if err := c.ctx.Err(); err != nil {
		return 0, err
	}
	n, err := c.r.Read(p)
	if c.onRead != nil && n > 0 {
		c.onRead(n)
	}
	return n, err
}
