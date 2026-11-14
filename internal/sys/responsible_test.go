package sys

import "testing"

func TestResponsible(t *testing.T) {
	cases := []struct {
		name      string
		ppid      int
		exe, term string
		want      Responsibility
	}{
		{"the service from the app", 1, "/Applications/ebb.app/Contents/MacOS/ebb", "", Responsibility{Kind: "app", Path: "/Applications/ebb.app"}},
		{"the service from a bare binary", 1, "/opt/homebrew/Caskroom/ebb/0.1.4/ebb", "", Responsibility{Kind: "binary", Path: "/opt/homebrew/Caskroom/ebb/0.1.4/ebb"}},
		{"a known terminal", 4242, "/Applications/ebb.app/Contents/MacOS/ebb", "iTerm.app", Responsibility{Kind: "terminal", Name: "iTerm"}},
		{"an unknown terminal", 4242, "/opt/homebrew/bin/ebb", "", Responsibility{Kind: "terminal"}},
	}
	for _, c := range cases {
		if got := responsible(c.ppid, c.exe, c.term); got != c.want {
			t.Errorf("%s: %+v", c.name, got)
		}
	}
}

func TestNativeHelperResponsibilityUsesItsVerifiedParentBundle(t *testing.T) {
	app := "/Applications/ebb Refined.app"
	helper := app + "/Contents/Helpers/ebb"
	want := Responsibility{Kind: "app", Path: app}
	if got := responsibleWithParent(42, helper, "", app+"/Contents/MacOS/EbbDesktop"); got != want {
		t.Fatalf("native child: %+v", got)
	}
	if got := responsibleWithParent(1, helper, "", ""); got != want {
		t.Fatalf("launchd helper: %+v", got)
	}
	for _, parent := range []string{"/bin/zsh", "/Applications/Other.app/Contents/MacOS/Other", app + "/Contents/SharedSupport/EbbDesktop", ""} {
		if got := responsibleWithParent(42, helper, "iTerm.app", parent); got.Kind != "terminal" || got.Name != "iTerm" {
			t.Errorf("unverified parent %q: %+v", parent, got)
		}
	}
}
