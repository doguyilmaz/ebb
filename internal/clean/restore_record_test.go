package clean

import (
	"encoding/json"
	"os"
	"strings"
	"testing"
)

func TestRestoreRecordMatchesNewestValidSavedReceipt(t *testing.T) {
	log := OpenOpLog(t.TempDir())
	for _, padding := range []int{16, 128 << 10, (1 << 20) - len(`{"id":"target","error":""}`) - 1} {
		matching := Op{ID: "target", Action: "trash", Result: "refused"}
		refusal, err := json.Marshal(matching)
		if err != nil {
			t.Fatal(err)
		}
		older := `{"id":"target","error":"` + strings.Repeat("a", padding) + `"}`
		data := older + "\n" + string(refusal) + "\n" + `{"id":"target","time":"invalid"}` + "\n" + `{"id":"top-東京"}`
		if err := os.WriteFile(log.path, []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
		ops, err := log.List(0)
		if err != nil || len(ops) != 3 {
			t.Fatalf("legacy history: %d receipts, error %v", len(ops), err)
		}
		for _, want := range ops[:2] {
			got, head, err := log.restoreRecord(want.ID)
			if err != nil || got != want || head != ops[0].ID {
				t.Fatalf("lookup %q: id=%q result=%q head=%q err=%v", want.ID, got.ID, got.Result, head, err)
			}
		}
		if _, _, err := log.restoreRecord("absent"); err == nil || err.Error() != `no operation "absent"` {
			t.Fatalf("missing record: %v", err)
		}
	}
}

func TestRestoreRecordKeepsOversizedHistoryRefusal(t *testing.T) {
	log := OpenOpLog(t.TempDir())
	data := strings.Repeat("x", 1<<20) + "\n" + `{"id":"target"}`
	if err := os.WriteFile(log.path, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	_, legacyErr := log.List(0)
	op, _, err := log.restoreRecord("target")
	if legacyErr == nil || err == nil || err.Error() != legacyErr.Error() || op.ID != "" {
		t.Fatalf("restore accepted unreadable history: %+v %v (list: %v)", op, err, legacyErr)
	}
}
