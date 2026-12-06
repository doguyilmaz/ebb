package clean

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
)

// restoreRecord reads the newest matching disk receipt and the head ID needed
// to order an unsaved restore. A valid final record without a newline was
// accepted by List and remains usable for restoration.
func (l *OpLog) restoreRecord(id string) (Op, string, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	missing := fmt.Errorf("no operation %q", id)
	f, err := os.Open(l.path)
	if errors.Is(err, os.ErrNotExist) {
		return Op{}, "", missing
	}
	if err != nil {
		return Op{}, "", err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return Op{}, "", err
	}
	// Keep List's refusal on an oversized line anywhere in the history,
	// including an older line before an otherwise usable receipt.
	if info.Size() >= 1<<20 {
		lines := bufio.NewScanner(io.NewSectionReader(f, 0, info.Size()))
		lines.Buffer(make([]byte, 64<<10), 1<<20)
		for lines.Scan() {
			// Only record boundaries are needed here.
		}
		if err := lines.Err(); err != nil {
			return Op{}, "", err
		}
	}
	reader := reverseOpReader{file: f, start: info.Size()}
	var headID string
	haveHead := false
	for reader.position() > 0 {
		line, err := reader.next(context.Background())
		if err != nil {
			return Op{}, "", err
		}
		var op Op
		if json.Unmarshal(line, &op) != nil {
			continue
		}
		if !haveHead {
			headID, haveHead = op.ID, true
		}
		if op.ID == id {
			op.readLegacyRetainedPath()
			return op, headID, nil
		}
	}
	return Op{}, "", missing
}
