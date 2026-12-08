package clean

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"os"
	"syscall"
)

var ErrHistoryCursor = errors.New("cleanup history changed; refresh it before loading older records")
var ErrHistoryRecordTooLarge = errors.New("cleanup history contains a record larger than 1 MiB")

type OpPage struct {
	Ops        []Op   `json:"ops"`
	NextCursor string `json:"nextCursor,omitempty"`
	Source     string `json:"source"`
}

type opPageCursor struct {
	Before   int64  `json:"b"`
	Head     int64  `json:"h"`
	Identity string `json:"i"`
	Digest   string `json:"d"`
}

// Page reads backwards in bounded blocks. Its cursor pins the committed log
// head, so later appends do not shift older pages. No file handle is retained.
func (l *OpLog) Page(ctx context.Context, cursor string, limit int) (OpPage, error) {
	if limit < 1 || limit > 500 {
		return OpPage{}, errors.New("history page size must be between 1 and 500")
	}
	if err := ctx.Err(); err != nil {
		return OpPage{}, err
	}
	f, err := os.Open(l.path)
	if errors.Is(err, os.ErrNotExist) && cursor == "" {
		return OpPage{Ops: []Op{}}, nil
	}
	if errors.Is(err, os.ErrNotExist) {
		return OpPage{}, ErrHistoryCursor
	}
	if err != nil {
		return OpPage{}, err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return OpPage{}, err
	}
	stat, ok := info.Sys().(*syscall.Stat_t)
	if !ok {
		return OpPage{}, errors.New("cleanup history identity is unavailable")
	}
	identity := objectIdentity(stat)
	var position opPageCursor
	if cursor == "" {
		head, err := committedOpHead(f, info.Size())
		if err != nil {
			return OpPage{}, err
		}
		digest, err := opHeadDigest(f, head)
		if err != nil {
			return OpPage{}, err
		}
		position = opPageCursor{Before: head, Head: head, Identity: identity, Digest: digest}
	} else {
		if len(cursor) > 1024 {
			return OpPage{}, ErrHistoryCursor
		}
		data, err := base64.RawURLEncoding.DecodeString(cursor)
		if err != nil || json.Unmarshal(data, &position) != nil || position.Identity != identity || position.Head > info.Size() || position.Before < 0 || position.Before > position.Head || position.Head < 0 {
			return OpPage{}, ErrHistoryCursor
		}
		digest, err := opHeadDigest(f, position.Head)
		if err != nil || digest != position.Digest {
			return OpPage{}, ErrHistoryCursor
		}
		if position.Before > 0 {
			var boundary [1]byte
			if _, err := f.ReadAt(boundary[:], position.Before-1); err != nil || boundary[0] != '\n' {
				return OpPage{}, ErrHistoryCursor
			}
		}
	}
	source := sha256.Sum256([]byte(identity))
	page := OpPage{Ops: make([]Op, 0, limit), Source: hex.EncodeToString(source[:])}
	reader := reverseOpReader{file: f, start: position.Before}
	for {
		before := reader.position()
		line, err := reader.next(ctx)
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return OpPage{}, err
		}
		var op Op
		if json.Unmarshal(line, &op) != nil {
			continue
		}
		if len(page.Ops) == limit {
			position.Before = before
			data, err := json.Marshal(position)
			if err != nil {
				return OpPage{}, err
			}
			page.NextCursor = base64.RawURLEncoding.EncodeToString(data)
			break
		}
		op.readLegacyRetainedPath()
		page.Ops = append(page.Ops, op)
	}
	return page, nil
}

func committedOpHead(f *os.File, size int64) (int64, error) {
	if size == 0 {
		return 0, nil
	}
	var last [1]byte
	if _, err := f.ReadAt(last[:], size-1); err != nil {
		return 0, err
	}
	if last[0] == '\n' {
		return size, nil
	}
	start := max(0, size-(1<<20))
	data := make([]byte, size-start)
	if _, err := f.ReadAt(data, start); err != nil {
		return 0, err
	}
	for i := len(data) - 1; i >= 0; i-- {
		if data[i] == '\n' {
			return start + int64(i) + 1, nil
		}
	}
	if start == 0 {
		return 0, nil
	}
	return 0, ErrHistoryRecordTooLarge
}

func opHeadDigest(f *os.File, head int64) (string, error) {
	data := make([]byte, min(head, 4096))
	if len(data) > 0 {
		if _, err := f.ReadAt(data, head-int64(len(data))); err != nil {
			return "", err
		}
	}
	digest := sha256.Sum256(data)
	return hex.EncodeToString(digest[:]), nil
}
