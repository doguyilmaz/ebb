package server

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"reflect"
	"testing"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/app"
	"github.com/doguyilmaz/ebb/internal/sys"
)

// Opt-in benchmark separates query work, serialization and the loopback API.
func TestNativeAPIComparison(t *testing.T) {
	root := os.Getenv("EBB_NATIVE_BENCH_ROOT")
	if root == "" {
		t.Skip("set EBB_NATIVE_BENCH_ROOT")
	}
	home := t.TempDir()
	env := &sys.Fake{HomeDir: home, GOOS: "darwin", Time: time.Now(), Envs: map[string]string{sys.HomeEnv: home, sys.SandboxEnv: "1"}, RunFn: func(string, string, ...string) ([]byte, error) { return nil, sys.ErrSandbox }}
	a, err := app.New(env)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = a.Scan(context.Background(), app.ScanOptions{Root: root, Full: true}, nil); err != nil {
		t.Fatal(err)
	}
	s := httptest.NewServer(New(a, "benchmark", "benchmark-local-token"))
	defer s.Close()
	client := s.Client()
	expected, err := a.Slice(root, 4, 0, 250)
	if err != nil {
		t.Fatal(err)
	}
	body, err := json.Marshal(expected)
	if err != nil {
		t.Fatal(err)
	}
	if out := os.Getenv("EBB_NATIVE_BENCH_SLICE"); out != "" {
		if err := os.WriteFile(out, body, 0600); err != nil {
			t.Fatal(err)
		}
	}
	query := func() error {
		got, err := a.Slice(root, 4, 0, 250)
		if err == nil && !reflect.DeepEqual(got, expected) {
			return fmt.Errorf("query changed")
		}
		return err
	}
	decode := func() error { var got api.SliceResponse; return json.Unmarshal(body, &got) }
	request := func() error {
		req, _ := http.NewRequest("GET", s.URL+"/api/v1/tree?depth=4&maxNodes=250&minShare=0", nil)
		req.Header.Set("Authorization", "Bearer benchmark-local-token")
		response, err := client.Do(req)
		if err != nil {
			return err
		}
		defer response.Body.Close()
		data, err := io.ReadAll(response.Body)
		if err != nil {
			return err
		}
		var got api.SliceResponse
		if err := json.Unmarshal(data, &got); err != nil {
			return err
		}
		if response.StatusCode != 200 || !reflect.DeepEqual(got, expected) {
			return fmt.Errorf("HTTP contract differs: %d", response.StatusCode)
		}
		return nil
	}
	for _, mode := range []struct {
		name string
		run  func() error
	}{{"go-in-process-query-and-verify", query}, {"go-json-decode", decode}, {"go-loopback-http-query-decode-and-verify", request}} {
		if err := mode.run(); err != nil {
			t.Fatal(err)
		}
		samples := make([]float64, 0, 101)
		for range 101 {
			start := time.Now()
			if err := mode.run(); err != nil {
				t.Fatal(err)
			}
			samples = append(samples, float64(time.Since(start))/float64(time.Millisecond))
		}
		data, _ := json.Marshal(map[string]any{"kind": mode.name, "milliseconds": samples, "payloadBytes": len(body)})
		fmt.Println(string(data))
	}
	if swift := os.Getenv("EBB_NATIVE_BENCH_SWIFT"); swift != "" {
		payload := os.Getenv("EBB_NATIVE_BENCH_SLICE")
		cmd := exec.CommandContext(context.Background(), swift, "--http", s.URL+"/api/v1", "benchmark-local-token", payload)
		output, err := cmd.CombinedOutput()
		if err != nil {
			t.Fatalf("native API benchmark: %v %s", err, output)
		}
		fmt.Print(string(output))
	}

}
