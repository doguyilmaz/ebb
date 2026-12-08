package clean

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"
)

func historyPageFixture(t testing.TB, count int) *OpLog {
	t.Helper()
	log := OpenOpLog(t.TempDir())
	f, err := os.Create(log.path)
	if err != nil {
		t.Fatal(err)
	}
	w := bufio.NewWriter(f)
	for i := range count {
		op := Op{ID: fmt.Sprintf("item-%06d", i), PlanID: "plan", Path: fmt.Sprintf("/SampleDisk/Projects/Archive-%d.data", i), Action: "trash", Result: "done", Time: time.Unix(int64(count-i), 0), Bytes: uint64(i)}
		if err := json.NewEncoder(w).Encode(op); err != nil {
			t.Fatal(err)
		}
	}
	if err := w.Flush(); err != nil {
		t.Fatal(err)
	}
	if err := f.Close(); err != nil {
		t.Fatal(err)
	}
	return log
}

func TestOperationPagesKeepTheirHeadAcrossAppendsAndClockChanges(t *testing.T) {
	log := historyPageFixture(t, 1301)
	page, err := log.Page(context.Background(), "", 137)
	if err != nil {
		t.Fatal(err)
	}
	for i := range 25 {
		if err := log.Append(Op{ID: fmt.Sprint("new-", i)}); err != nil {
			t.Fatal(err)
		}
	}
	var ids []string
	for {
		for _, op := range page.Ops {
			ids = append(ids, op.ID)
		}
		if page.NextCursor == "" {
			break
		}
		page, err = log.Page(context.Background(), page.NextCursor, 137)
		if err != nil {
			t.Fatal(err)
		}
	}
	if len(ids) != 1301 {
		t.Fatalf("lost or duplicated records: %d", len(ids))
	}
	for i, id := range ids {
		if want := fmt.Sprintf("item-%06d", 1300-i); id != want {
			t.Fatalf("row %d=%s want %s", i, id, want)
		}
	}
	fresh, err := log.Page(context.Background(), "", 1)
	if err != nil || fresh.Ops[0].ID != "new-24" {
		t.Fatalf("refresh: %+v %v", fresh, err)
	}
}

func TestOperationPagesReadLargeUnicodeRecordsAndIgnoreIncompleteTail(t *testing.T) {
	log := OpenOpLog(t.TempDir())
	large := Op{ID: "large", Path: "/Archive/東京 Müşteri.data", Error: strings.Repeat("readable detail 東京 ", 9000)}
	data, _ := json.Marshal(large)
	if err := os.WriteFile(log.path, append([]byte("not-json\n\n{\"id\":\"first\"}\n"), append(data, []byte("\n{\"id\":\"partial\"}")...)...), 0600); err != nil {
		t.Fatal(err)
	}
	page, err := log.Page(context.Background(), "", 1)
	if err != nil || len(page.Ops) != 1 || !reflect.DeepEqual(page.Ops[0], large) {
		t.Fatalf("large record: %v", err)
	}
	older, err := log.Page(context.Background(), page.NextCursor, 1)
	if err != nil || len(older.Ops) != 1 || older.Ops[0].ID != "first" || older.NextCursor != "" {
		t.Fatalf("older: %+v %v", older, err)
	}
	f, err := os.OpenFile(log.path, os.O_APPEND|os.O_WRONLY, 0600)
	if err != nil {
		t.Fatal(err)
	}
	_, err = f.WriteString("\n")
	_ = f.Close()
	if err != nil {
		t.Fatal(err)
	}
	fresh, err := log.Page(context.Background(), "", 1)
	if err != nil || fresh.Ops[0].ID != "partial" {
		t.Fatalf("committed tail: %+v %v", fresh, err)
	}
}

func TestOperationPageRejectsStaleAndMalformedCursors(t *testing.T) {
	for _, mutation := range []string{"replace", "truncate", "rewrite-head"} {
		t.Run(mutation, func(t *testing.T) {
			log := historyPageFixture(t, 20)
			page, err := log.Page(context.Background(), "", 5)
			if err != nil {
				t.Fatal(err)
			}
			switch mutation {
			case "replace":
				if err := os.Rename(log.path, filepath.Join(filepath.Dir(log.path), "old")); err != nil {
					t.Fatal(err)
				}
				_ = os.WriteFile(log.path, []byte("{}\n"), 0600)
			case "truncate":
				if err := os.Truncate(log.path, 0); err != nil {
					t.Fatal(err)
				}
			case "rewrite-head":
				f, err := os.OpenFile(log.path, os.O_WRONLY, 0600)
				if err != nil {
					t.Fatal(err)
				}
				info, _ := f.Stat()
				_, err = f.WriteAt([]byte("xx"), info.Size()-3)
				_ = f.Close()
				if err != nil {
					t.Fatal(err)
				}
			}
			if _, err := log.Page(context.Background(), page.NextCursor, 5); !errors.Is(err, ErrHistoryCursor) {
				t.Fatalf("stale cursor accepted: %v", err)
			}
		})
	}
	log := historyPageFixture(t, 2)
	for _, cursor := range []string{"not a cursor", strings.Repeat("a", 1025), "e30"} {
		if _, err := log.Page(context.Background(), cursor, 1); !errors.Is(err, ErrHistoryCursor) {
			t.Fatalf("bad cursor accepted: %v", err)
		}
	}
}

func TestOperationPageBoundsCancellationEmptyAndOversizedHistory(t *testing.T) {
	log := OpenOpLog(t.TempDir())
	page, err := log.Page(context.Background(), "", 250)
	if err != nil || page.Ops == nil || len(page.Ops) != 0 || page.NextCursor != "" {
		t.Fatalf("empty: %+v %v", page, err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := log.Page(ctx, "", 250); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
	for _, size := range []int{0, 501, -1} {
		if _, err := log.Page(context.Background(), "", size); err == nil {
			t.Fatal("invalid limit accepted")
		}
	}
	if err := os.WriteFile(log.path, []byte(strings.Repeat("x", (1<<20)+2)+"\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := log.Page(context.Background(), "", 1); !errors.Is(err, ErrHistoryRecordTooLarge) {
		t.Fatalf("unbounded record: %v", err)
	}
}

func BenchmarkOperationHistoryPage(b *testing.B) {
	log := historyPageFixture(b, 100_000)
	page, err := log.Page(context.Background(), "", 250)
	if err != nil {
		b.Fatal(err)
	}
	for _, mode := range []string{"legacy-latest250", "paged-latest250", "paged-older250"} {
		b.Run(mode, func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				if mode == "legacy-latest250" {
					if _, err := log.List(250); err != nil {
						b.Fatal(err)
					}
				} else {
					cursor := ""
					if mode == "paged-older250" {
						cursor = page.NextCursor
					}
					if _, err := log.Page(context.Background(), cursor, 250); err != nil {
						b.Fatal(err)
					}
				}
			}
		})
	}
}
