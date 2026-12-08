package sys

import (
	"context"
	"errors"
	"strings"
	"testing"
)

func TestKnownApplicationLocationsBoundsProvidersAndKeepsFakeOffHost(t *testing.T) {
	fake := &Fake{}
	if _, err := KnownApplicationLocations(context.Background(), fake, "org.example.Studio"); !errors.Is(err, ErrSandbox) {
		t.Fatal("unconfigured fake reached a host query", err)
	}
	called := false
	fake.ApplicationLocationsFn = func(context.Context, string) ([]string, error) {
		called = true
		return []string{"/owned/Studio.app"}, nil
	}
	for _, id := range []string{"", "com.example.*", `com.example."bad`, "com.example.東京", "com.example.\x00", strings.Repeat("a", 256)} {
		if _, err := KnownApplicationLocations(context.Background(), fake, id); err == nil {
			t.Fatal("query syntax/unbounded identifier accepted", id)
		}
	}
	if called {
		t.Fatal("invalid identifier reached provider")
	}
	paths, err := KnownApplicationLocations(context.Background(), Override(fake, map[string]string{HomeEnv: "/owned"}), "org.example.Studio")
	if err != nil || len(paths) != 1 || paths[0] != "/owned/Studio.app" {
		t.Fatalf("overlay did not retain provider: %+v %v", paths, err)
	}
	for _, paths := range [][]string{{"relative.app"}, {"/a/../b.app"}, {"/bad\x00path"}, {"/bad\xffpath"}, {"/" + strings.Repeat("a", 4096)}, make([]string, 257)} {
		fake.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { return paths, nil }
		if _, err := KnownApplicationLocations(context.Background(), fake, "org.example.Studio"); err == nil {
			t.Fatal("unsupported native paths accepted")
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	called = false
	fake.ApplicationLocationsFn = func(context.Context, string) ([]string, error) { called = true; return nil, nil }
	if _, err := KnownApplicationLocations(ctx, fake, "org.example.Studio"); !errors.Is(err, context.Canceled) || called {
		t.Fatal("cancelled request reached provider", err)
	}
}

func TestRunningApplicationIdentifierRequiresABoundProcessAndForwardedProvider(t *testing.T) {
	fake := &Fake{ProcessApplicationIdentifierFn: func(context.Context, ProcessIdentity) (string, error) { return "org.example.Studio", nil }}
	valid := ProcessIdentity{PID: 123, Started: 456, UID: 501}
	id, err := ProcessApplicationIdentifier(context.Background(), Override(fake, map[string]string{}), valid)
	if err != nil || id != "org.example.Studio" {
		t.Fatalf("running app provider: %s %v", id, err)
	}
	for _, process := range []ProcessIdentity{{}, {PID: 123}, {PID: -1, Started: 1}} {
		if _, err := ProcessApplicationIdentifier(context.Background(), fake, process); err == nil {
			t.Fatal("unbound process accepted")
		}
	}
	fake.ProcessApplicationIdentifierFn = nil
	if _, err := ProcessApplicationIdentifier(context.Background(), fake, valid); !errors.Is(err, ErrSandbox) {
		t.Fatal("fake reached host running-app lookup", err)
	}
}
