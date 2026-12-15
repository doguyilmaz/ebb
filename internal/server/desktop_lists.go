//go:build ebb_desktop

package server

import (
	"encoding/binary"

	"github.com/doguyilmaz/ebb/internal/api"
)

// List frames keep the path (or scan ID), item count and length-prefixed
// UTF-8 strings in order. Directory summaries follow the last item.
func packList(v any) (uint16, []byte) {
	var key string
	var kind uint16
	var items []api.Item
	switch r := v.(type) {
	case api.ChildrenResponse:
		if len(r.Small) > 0 {
			return 0, nil
		}
		kind, key, items = 1, r.Path, r.Items
	case api.FilesResponse:
		kind, key, items = 2, r.Path, r.Items
	case api.SearchResponse:
		kind, key, items = 3, r.ScanID, r.Items
	case api.DirectoryResponse:
		kind, key, items = 4, r.Path, r.Items
	default:
		return 0, nil
	}
	b := appendText(make([]byte, 0, len(items)*160), key)
	b = binary.LittleEndian.AppendUint32(b, uint32(len(items)))
	for _, it := range items {
		b = appendText(b, it.Path)
		b = appendText(b, it.Name)
		b = appendText(b, it.Kind)
		b = binary.LittleEndian.AppendUint64(b, it.Alloc)
		b = binary.LittleEndian.AppendUint64(b, it.Bytes)
		b = binary.LittleEndian.AppendUint32(b, it.Files)
		b = binary.LittleEndian.AppendUint64(b, uint64(it.Modified))
		b = binary.LittleEndian.AppendUint32(b, uint32(len(it.Findings)))
		for _, f := range it.Findings {
			b = appendText(b, f)
		}
		b = appendText(b, it.Note)
		b = appendText(b, it.RuleProtection)
		b = appendText(b, it.RecordedIssue)
		var flags byte
		if it.CloudProtected {
			flags |= 1
		}
		if it.ReadOnlyVolume {
			flags |= 2
		}
		if it.OnlineOnly {
			flags |= 4
		}
		b = append(b, flags)
	}

	if r, ok := v.(api.DirectoryResponse); ok {
		for _, n := range []int{r.Total, r.Matched, r.Unreadable, r.Changed} {
			b = binary.LittleEndian.AppendUint64(b, uint64(n))
		}
		if r.Truncated {
			b = append(b, 1)
		} else {
			b = append(b, 0)
		}
	}
	return kind, b
}

func appendText(b []byte, s string) []byte {
	b = binary.LittleEndian.AppendUint32(b, uint32(len(s)))
	return append(b, s...)
}
