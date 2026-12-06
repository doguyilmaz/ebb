package tree

import (
	"path"
	"strings"
	"testing"
)

func FuzzSearchGlobMatchesPathMatch(f *testing.F) {
	for _, seed := range [][2]string{
		{"cache-07[0-9]*.bin", "cache-0712345.bin"},
		{"cache-07[0-9]*.bin", "cache-0123456.bin"},
		{"*[1-3]??.bin", "cache-0123456.bin"},
		{"*[1-3]??.bin", "cache-012355.bin"},
		{"*??.bin", "東.bin"},
		{"*[^a]??.bin", "🙂.bin"},
		{"*[é-ê].bin", "dossier-É-ê.bin"},
		{"*[é-ê].bin", "dossier-É-e.bin"},
		{"**[/]??.bin", "dossier/ab.bin"},
		{"**[/]??.bin", "dossier/child/ab.bin"},
		{"*[[]-?.bin", "name[-c.bin"},
		{"*[^*]x", "a\xffx"},
		{"*[\\]]?", "name]b"},
		{"\\[*\\]", "[entry]"},
		{"*\\?.bin", "L?D?.bin"},
		{"a[bc]*z]x", "abczz]x"},
		{"x[unfinished", "x[unfinished"},
		{"*[]?.bin", "file[.bin"},
		{"*[-].bin", "file-.bin"},
		{"*abc\\", "abc"},
		{"?*", "/one"},
		{"*a", "a"},
	} {
		f.Add(seed[0], seed[1])
	}
	f.Fuzz(func(t *testing.T, pattern, name string) {
		if len(pattern) > 256 || len(name) > 256 || !strings.ContainsAny(pattern, "*?[") {
			return
		}
		want, err := path.Match(pattern, name)
		matcher, valid := compileSearchGlob(pattern)
		if valid != (err == nil) || (valid && matcher.matches([]byte(name))) != want {
			t.Fatalf("pattern %q, name %q: valid %t, match %t; want %t, %t", pattern, name,
				valid, valid && matcher.matches([]byte(name)), err == nil, want)
		}
	})
}
