package plist

import (
	"context"
	"errors"
	"reflect"
	"testing"
)

func TestTopStrings(t *testing.T) {
	doc := []byte(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>com.example.App</string>
	<key>LSMinimumSystemVersion</key>
	<date>2026-01-01T00:00:00Z</date>
	<key>Nested</key>
	<dict>
		<key>CFBundleName</key>
		<string>not this one</string>
	</dict>
	<key>CFBundleName</key>
	<string>Example &amp; Co</string>
	<key>CFBundleShortVersionString</key>
	<string>2.1</string>
</dict>
</plist>`)
	got, err := topStrings(doc, []string{"CFBundleIdentifier", "CFBundleName", "CFBundleShortVersionString"})
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]string{"CFBundleIdentifier": "com.example.App", "CFBundleName": "Example & Co", "CFBundleShortVersionString": "2.1"}
	if len(got) != len(want) {
		t.Fatalf("got %v", got)
	}
	for k, v := range want {
		if got[k] != v {
			t.Fatalf("%s: got %q, want %q", k, got[k], v)
		}
	}
}

func TestStringsDataUsesBoundedOwnedBytes(t *testing.T) {
	doc := []byte(`<plist version="1.0"><dict><key>Name</key><string>Café &amp; 東京</string><key>Number</key><integer>12</integer><key>Nested</key><dict><key>Name</key><string>wrong</string></dict></dict></plist>`)
	want := map[string]string{"Name": "Café & 東京"}
	got, err := StringsData(context.Background(), doc, "Name", "Number", "Nested", "Missing")
	if err != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("values: %v %v", got, err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := StringsData(ctx, doc, "Name"); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancellation: %v", err)
	}
	for _, data := range [][]byte{nil, make([]byte, (16<<20)+1), []byte("invalid"), []byte(`<plist><array/></plist>`), []byte(`<plist><dict><key>MissingValue</key></dict></plist>`)} {
		if _, err := StringsData(context.Background(), data, "Name"); err == nil {
			t.Fatal("invalid/unbounded property list accepted")
		}
	}
}

func TestPortableStringsRequireOneCompleteDictionary(t *testing.T) {
	for _, doc := range []string{"", "invalid", `<plist><array/></plist>`, `<dict/>`, `<plist><dict>`, `<plist><dict/><dict/></plist>`, `<plist><dict/></plist><plist><dict/></plist>`, `<plist><dict><string>no-key</string></dict></plist>`, `<plist><dict><key>dangling</key></dict></plist>`, `<plist><dict><key>A</key><key>B</key><string>C</string></dict></plist>`} {
		if _, err := topStrings([]byte(doc), []string{"A"}); err == nil {
			t.Fatalf("accepted %s", doc)
		}
	}
}
