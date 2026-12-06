package apps

import (
	"strconv"
	"strings"
	"text/scanner"
)

const steamLibraryLimit = 64

type steamIndexLibrary struct {
	path   string
	listed bool
}

// Accept the quoted legacy numbered paths and numbered blocks in Steam's
// library index. Only a direct apps entry can identify a game in a block.
func steamIndexedLibraries(data []byte, appID string) ([]steamIndexLibrary, bool) {
	var tokens scanner.Scanner
	tokens.Init(strings.NewReader(string(data)))
	tokens.Mode = scanner.ScanStrings | scanner.ScanComments | scanner.SkipComments
	tokens.Error = func(*scanner.Scanner, string) {}
	if tokens.Scan() != scanner.String || !strings.EqualFold(tokens.TokenText(), `"libraryfolders"`) || tokens.Scan() != '{' {
		return nil, false
	}
	var result []steamIndexLibrary
	seen := make(map[string]bool)
	for {
		key := tokens.Scan()
		if key == '}' {
			return result, tokens.Scan() == scanner.EOF && tokens.ErrorCount == 0
		}
		if key != scanner.String {
			return nil, false
		}
		name, _ := strconv.Unquote(tokens.TokenText())
		index, err := strconv.ParseUint(name, 10, 32)
		numbered := err == nil && strconv.FormatUint(index, 10) == name
		value := tokens.Scan()
		if value != '{' && value != scanner.String || numbered && (seen[name] || len(seen) == steamLibraryLimit) {
			return nil, false
		}
		if numbered {
			seen[name] = true
			if value == scanner.String {
				path, _ := strconv.Unquote(tokens.TokenText())
				result = append(result, steamIndexLibrary{path: path})
				continue
			}
			path, listsGame, valid := steamIndexedLibrary(&tokens, appID)
			if !valid {
				return nil, false
			}
			if listsGame {
				result = append(result, steamIndexLibrary{path: path, listed: true})
			}
		} else if value == '{' && !skipSteamFields(&tokens, 1) {
			return nil, false
		}
	}
}

func steamIndexedLibrary(tokens *scanner.Scanner, appID string) (string, bool, bool) {
	var path string
	var hasPath, hasApps, listsGame bool
	for {
		key := tokens.Scan()
		if key == '}' {
			return path, listsGame, hasPath && hasApps
		}
		if key != scanner.String {
			return "", false, false
		}
		name := strings.ToLower(tokens.TokenText())
		value := tokens.Scan()
		switch name {
		case `"path"`:
			if hasPath || value != scanner.String {
				return "", false, false
			}
			hasPath = true
			path, _ = strconv.Unquote(tokens.TokenText())
		case `"apps"`:
			if hasApps || value != '{' {
				return "", false, false
			}
			hasApps = true
			var valid bool
			listsGame, valid = steamIndexedApp(tokens, appID)
			if !valid {
				return "", false, false
			}
		default:
			if value != scanner.String && (value != '{' || !skipSteamFields(tokens, 2)) {
				return "", false, false
			}
		}
	}
}

func steamIndexedApp(tokens *scanner.Scanner, appID string) (bool, bool) {
	var found bool
	for {
		key := tokens.Scan()
		if key == '}' {
			return found, true
		}
		if key != scanner.String {
			return false, false
		}
		matches := tokens.TokenText() == strconv.Quote(appID)
		if tokens.Scan() != scanner.String || matches && found {
			return false, false
		}
		found = found || matches
	}
}

func skipSteamFields(tokens *scanner.Scanner, depth int) bool {
	for depth > 0 {
		switch tokens.Scan() {
		case '}':
			depth--
		case scanner.String:
			value := tokens.Scan()
			if value == '{' && depth < 16 {
				depth++
			} else if value != scanner.String {
				return false
			}
		default:
			return false
		}
	}
	return true
}
