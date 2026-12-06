package sys

import (
	"context"
	"errors"
	"slices"
	"strings"
	"testing"
)

func TestLaunchAgentRegistrationRequiresTheExactSessionLabelAndDomains(t *testing.T) {
	const label = "org.example.ebb.fixture"
	type call struct {
		args   []string
		result launchctlResult
	}
	calls := []call{
		{[]string{"manageruid"}, launchctlResult{stdout: "501\n"}},
		{[]string{"managername"}, launchctlResult{stdout: "Aqua\n"}},
		{[]string{"list", label}, launchctlResult{stderr: "Could not find service \"org.example.ebb.fixture\" in domain for port\n", status: 113}},
		{[]string{"print", "gui/501/" + label}, launchctlResult{stderr: "Bad request.\nCould not find service \"org.example.ebb.fixture\" in domain for user gui: 501\n", status: 113}},
		{[]string{"print", "user/501/" + label}, launchctlResult{stderr: "Bad request.\nCould not find service \"org.example.ebb.fixture\" in domain for uid: 501\n", status: 113}},
		{[]string{"print", "system/" + label}, launchctlResult{stderr: "Bad request.\nCould not find service \"org.example.ebb.fixture\" in domain for system\n", status: 113}},
		{[]string{"managername"}, launchctlResult{stdout: "Aqua\n"}},
		{[]string{"manageruid"}, launchctlResult{stdout: "501\n"}},
	}
	for _, sample := range []struct {
		name   string
		index  int
		result launchctlResult
		err    error
		want   LaunchAgentState
	}{
		{name: "complete", index: -1, want: LaunchAgentNotRegistered},
		{name: "gui-present", index: 3, result: launchctlResult{}, want: LaunchAgentRegistered},
		{name: "system-present", index: 5, result: launchctlResult{}, want: LaunchAgentRegistered},
		{name: "wrong-account", index: 0, result: launchctlResult{stdout: "0\n"}, want: LaunchAgentUnknown},
		{name: "session-changed", index: 6, result: launchctlResult{stdout: "Background\n"}, want: LaunchAgentUnknown},
		{name: "wrong-service", index: 2, result: launchctlResult{stderr: strings.Replace(calls[2].result.stderr, label, "other.label", 1), status: 113}, want: LaunchAgentUnknown},
		{name: "domain-missing", index: 3, result: launchctlResult{stderr: "Bad request.\nCould not find domain for user gui: 501\n", status: 113}, want: LaunchAgentUnknown},
		{name: "unverified-error", index: 4, result: launchctlResult{status: 3}, want: LaunchAgentUnknown},
		{name: "unexpected-output", index: 2, result: launchctlResult{stdout: "extra", stderr: calls[2].result.stderr, status: 113}, want: LaunchAgentUnknown},
		{name: "read-failed", index: 4, err: errors.New("output limit"), want: LaunchAgentUnknown},
	} {
		t.Run(sample.name, func(t *testing.T) {
			index := 0
			got := readLaunchAgentRegistration(context.Background(), 501, label, func(_ context.Context, args ...string) (launchctlResult, error) {
				if index >= len(calls) || !slices.Equal(args, calls[index].args) {
					t.Fatalf("unexpected command: %v", args)
				}
				expected := calls[index]
				index++
				if index-1 == sample.index {
					return sample.result, sample.err
				}
				return expected.result, nil
			})
			if got != sample.want || (sample.want == LaunchAgentNotRegistered && index != len(calls)) {
				t.Fatalf("registration = %q after %d calls, want %q", got, index, sample.want)
			}
		})
	}
}
