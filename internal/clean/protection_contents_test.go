package clean

import (
	"context"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestDescendantRulesOnlyWalkFoldersWhereAMatchIsPossible(t *testing.T) {
	home := t.TempDir()
	folder := filepath.Join(home, "Work", "cache")
	for pattern, want := range map[string]bool{
		"~/Work/*.keep": false, "~/Work/**/*.keep": true,
		"~/Work/*/report.keep": true, "~/Other/**/*.keep": false,
		"~/Work/single/file.keep": false,
	} {
		if got := NewProtectionRules(home, []string{pattern}).mayMatchBelow(folder); got != want {
			t.Errorf("%s in %s: got %t, want %t", pattern, folder, got, want)
		}
	}
}

func BenchmarkFolderWildcardProtection(b *testing.B) {
	home := b.TempDir()
	folder := filepath.Join(home, "Work", "cache")
	if err := os.MkdirAll(folder, 0700); err != nil {
		b.Fatal(err)
	}
	for i := range 1024 {
		if err := os.WriteFile(filepath.Join(folder, strconv.Itoa(i)+".dat"), nil, 0600); err != nil {
			b.Fatal(err)
		}
	}
	for name, pattern := range map[string]string{"unrelated": "~/Other/**/*.keep", "immediate": "~/Work/*.keep", "recursive": "~/Work/**/*.keep"} {
		b.Run(name, func(b *testing.B) {
			p := NewLocationProtection(home, []string{pattern})
			for b.Loop() {
				if match, err := p.Match(context.Background(), folder, folder); err != nil || match.Pattern != "" {
					b.Fatalf("%+v %v", match, err)
				}
			}
		})
	}
}

func TestWholeFolderReviewRespectsNestedWildcardAtPlanAndExecution(t *testing.T) {
	for _, action := range []string{"trash", "delete"} {
		t.Run(action, func(t *testing.T) {
			env, home := sandboxEnv(t)
			rule := "~/Work/**/*.keep"
			folder := filepath.Join(home, "Work", "build")
			protected := filepath.Join(folder, "output", "review.keep")
			ordinary := filepath.Join(folder, "output", "sample.dat")
			mkfile(t, ordinary, 11)
			external := filepath.Join(home, "elsewhere", "archive.keep")
			mkfile(t, external, 9)
			if err := os.Symlink(filepath.Dir(external), filepath.Join(folder, "linked")); err != nil {
				t.Fatal(err)
			}
			f := findingFor(folder, finding.Regenerable, finding.Action{Kind: action})
			p := planner(env, f)
			p.Protect = []string{rule}
			review := func() *Plan {
				t.Helper()
				plan, err := p.Plan(Request{FindingIDs: []string{f.ID}})
				if err != nil || len(plan.Items) != 1 {
					t.Fatalf("review: %+v %v", plan, err)
				}
				return plan
			}
			ready := review()
			if reason := ready.Items[0].Blocked; reason != "" {
				t.Fatalf("folder without a matching descendant: %s", reason)
			}
			ready.Approved = true
			mkfile(t, protected, 7)
			if reason := review().Items[0].Blocked; !strings.Contains(reason, rule) {
				t.Fatalf("protected descendant missing from review: %q", reason)
			}
			ex := executor(env)
			ex.Guard.Protect = p.Protect
			result, err := ex.Execute(t.Context(), ready, nil)
			if err != nil || result.Done != 0 || result.Refused != 1 || len(result.Ops) != 1 || !strings.Contains(result.Ops[0].Error, "output/review.keep") || !exists(protected) || !exists(ordinary) || !exists(external) {
				t.Fatalf("folder should stay after a new match: %+v %v", result, err)
			}
		})
	}
}
