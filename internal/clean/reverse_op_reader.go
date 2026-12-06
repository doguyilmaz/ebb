package clean

import (
	"bytes"
	"context"
	"io"
	"os"
)

type reverseOpReader struct {
	file   *os.File
	start  int64
	buffer []byte
}

func (r *reverseOpReader) position() int64 { return r.start + int64(len(r.buffer)) }

func (r *reverseOpReader) next(ctx context.Context) ([]byte, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if r.position() == 0 {
		return nil, io.EOF
	}
	if len(r.buffer) == 0 {
		if err := r.prepend(ctx); err != nil {
			return nil, err
		}
	}
	if r.buffer[len(r.buffer)-1] == '\n' {
		r.buffer = r.buffer[:len(r.buffer)-1]
	}
	for {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		if i := bytes.LastIndexByte(r.buffer, '\n'); i >= 0 {
			line := r.buffer[i+1:]
			r.buffer = r.buffer[:i+1]
			return line, nil
		}
		if r.start == 0 {
			line := r.buffer
			r.buffer = nil
			return line, nil
		}
		if err := r.prepend(ctx); err != nil {
			return nil, err
		}
	}
}

func (r *reverseOpReader) prepend(ctx context.Context) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	size := min(r.start, 64<<10, int64((1<<20)-len(r.buffer)))
	if size == 0 {
		return ErrHistoryRecordTooLarge
	}
	data := make([]byte, int(size)+len(r.buffer))
	if _, err := r.file.ReadAt(data[:size], r.start-size); err != nil {
		return err
	}
	copy(data[size:], r.buffer)
	r.start -= size
	r.buffer = data
	return nil
}
