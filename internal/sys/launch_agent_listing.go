package sys

import (
	"strconv"
	"strings"
	"unicode"
)

// LaunchAgentListing is what "launchctl list <label>" reports for a loaded job.
type LaunchAgentListing struct {
	Label     string
	PID       int
	Program   string
	Arguments []string
}

// ParseLaunchAgentListing reads the quoted listing itself. plutil rejects it:
// every array element ends with a semicolon and so does the closing brace.
func ParseLaunchAgentListing(output string) (LaunchAgentListing, bool) {
	var job LaunchAgentListing
	body, ok := strings.CutPrefix(output, "{\n")
	if !ok || !strings.HasSuffix(body, "};\n") {
		return job, false
	}
	seen := map[string]bool{}
	inArguments := false
	for _, line := range strings.Split(strings.TrimSuffix(body, "};\n"), "\n") {
		if inArguments {
			if line == "\t);" {
				inArguments = false
				continue
			}
			quoted, ok := strings.CutPrefix(line, "\t\t")
			value, valid := listingString(quoted)
			if !ok || !valid {
				return job, false
			}
			job.Arguments = append(job.Arguments, value)
			continue
		}
		rest, ok := strings.CutPrefix(line, "\t\"")
		if !ok {
			continue
		}
		key, value, ok := strings.Cut(rest, "\" = ")
		if !ok {
			continue
		}
		if key != "Label" && key != "PID" && key != "Program" && key != "ProgramArguments" {
			continue
		}
		if seen[key] {
			return job, false
		}
		seen[key] = true
		valid := true
		switch key {
		case "Label":
			job.Label, valid = listingString(value)
		case "Program":
			job.Program, valid = listingString(value)
		case "PID":
			pid, err := strconv.Atoi(strings.TrimSuffix(value, ";"))
			job.PID, valid = pid, err == nil && strings.HasSuffix(value, ";")
		case "ProgramArguments":
			inArguments, valid = true, value == "("
		}
		if !valid {
			return job, false
		}
	}
	return job, !inArguments && seen["Label"]
}

func listingString(quoted string) (string, bool) {
	if !strings.HasPrefix(quoted, "\"") || !strings.HasSuffix(quoted, "\";") {
		return "", false
	}
	value, err := strconv.Unquote(strings.TrimSuffix(quoted, ";"))
	return value, err == nil && !strings.ContainsFunc(value, unicode.IsControl)
}
