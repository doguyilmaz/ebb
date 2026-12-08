package sys

import (
	"slices"
	"testing"
)

const loadedListing = `{
	"StandardOutPath" = "/Users/sample/.local/state/ebb/daemon.log";
	"LimitLoadToSessionType" = "Aqua";
	"Label" = "com.doguyilmaz.ebb";
	"OnDemand" = false;
	"LastExitStatus" = 0;
	"PID" = 3295;
	"Program" = "/Applications/ebb.app/Contents/MacOS/ebb";
	"ProgramArguments" = (
		"/Applications/ebb.app/Contents/MacOS/ebb";
		"daemon";
		"run";
	);
	"PerJobMachServices" = {
		"com.apple.tsm.portname" = mach-port-object;
		"Label" = mach-port-object;
	};
};
`

func TestParseLaunchAgentListing(t *testing.T) {
	job, ok := ParseLaunchAgentListing(loadedListing)
	if !ok || job.Label != "com.doguyilmaz.ebb" || job.PID != 3295 || job.Program != "/Applications/ebb.app/Contents/MacOS/ebb" ||
		!slices.Equal(job.Arguments, []string{"/Applications/ebb.app/Contents/MacOS/ebb", "daemon", "run"}) {
		t.Fatalf("%+v %v", job, ok)
	}
	stopped, ok := ParseLaunchAgentListing("{\n\t\"Label\" = \"com.doguyilmaz.ebb\";\n\t\"LastExitStatus\" = 0;\n};\n")
	if !ok || stopped.PID != 0 || stopped.Program != "" {
		t.Fatalf("%+v %v", stopped, ok)
	}
	for name, output := range map[string]string{
		"not a listing":      "Could not find service",
		"unterminated array": "{\n\t\"Label\" = \"a\";\n\t\"ProgramArguments\" = (\n\t\t\"x\";\n};\n",
		"repeated label":     "{\n\t\"Label\" = \"a\";\n\t\"Label\" = \"b\";\n};\n",
		"unquoted program":   "{\n\t\"Label\" = \"a\";\n\t\"Program\" = /bin/sh;\n};\n",
		"bad pid":            "{\n\t\"Label\" = \"a\";\n\t\"PID\" = many;\n};\n",
		"no label":           "{\n\t\"PID\" = 4;\n};\n",
	} {
		if job, ok := ParseLaunchAgentListing(output); ok {
			t.Fatalf("%s was accepted: %+v", name, job)
		}
	}
}
