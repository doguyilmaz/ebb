package apps

import (
	"slices"
	"strings"
	"testing"
)

func TestSavedPreferenceIndexPreservesEveryAssociationAndItsOrder(t *testing.T) {
	bundles := []info{{id: "COM.Example.Editor"}, {id: "com.example.editor.helper"}, {id: "com.example"}, {id: "org.tést.Viewer"}, {id: "com.example.Editor"}, {}}
	types := []string{
		"COM.Example.Editor", "Com.Example.Editor.Helper", "com.example.editor.helper.panel",
		"com.example.editorPro", "com.example", "ORG.TÉST.Viewer", "org.te\u0301st.viewer",
		"com.example.editor.", "Com.Example.Unrelated",
	}
	raw := map[string][]libraryEntry{}
	for _, domain := range types {
		for _, file := range []string{domain + ".plist", domain + ".PLIST", domain, domain + ".plist.bak", domain + ".unknownhostid.plist", domain + ".invalid-host.plist"} {
			entry := libraryEntry{name: file, folded: strings.ToLower(file)}
			for _, place := range places {
				raw[place.dir] = append(raw[place.dir], entry)
			}
		}
	}
	for _, count := range []int{1, len(bundles)} {
		index := indexSavedEntries(raw, bundles[:count])
		for _, app := range bundles[:count] {
			if app.id == "" {
				continue
			}
			id := strings.ToLower(app.id)
			for _, place := range places {
				matched := func(rows []libraryEntry) []string {
					var names []string
					for _, row := range rows {
						if place.match(row.folded, id, []string{"com.example.unrelated"}) {
							names = append(names, row.name)
						}
					}
					return names
				}
				want := matched(raw[place.dir])
				got := matched(index.candidates(place.dir, id))
				if !slices.Equal(got, want) {
					t.Fatalf("%s %q: got %v; exhaustive match %v", place.dir, app.id, got, want)
				}
			}
		}
	}
}
