package apps

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"path/filepath"
	"strings"
	"unicode"
	"unicode/utf8"
)

const nativeHostMaxBytes = relatedMetadataMaxBytes

func nativeHostPlainPath(path string) bool {
	return filepath.IsAbs(path) && filepath.Clean(path) == path && len(path) <= 4096 &&
		utf8.ValidString(path) && !strings.ContainsFunc(path, unicode.IsControl)
}

// Only the program path is retained. Duplicate keys, case aliases, trailing
// documents and non-stdio records cannot become app-removal evidence.
func nativeHostProgram(data []byte) (string, error) {
	invalid := errors.New("browser registration is not an unambiguous native-host document")
	if len(data) > nativeHostMaxBytes || !utf8.Valid(data) {
		return "", invalid
	}
	d := json.NewDecoder(bytes.NewReader(data))
	start, err := d.Token()
	if err != nil || start != json.Delim('{') {
		return "", invalid
	}
	seen := map[string]bool{}
	var program, kind string
	for d.More() {
		token, err := d.Token()
		key, ok := token.(string)
		if err != nil || !ok || seen[key] {
			return "", invalid
		}
		seen[key] = true
		var value json.RawMessage
		if err := d.Decode(&value); err != nil {
			return "", invalid
		}
		switch key {
		case "path":
			if err := json.Unmarshal(value, &program); err != nil {
				return "", invalid
			}
		case "type":
			if err := json.Unmarshal(value, &kind); err != nil {
				return "", invalid
			}
		default:
			if strings.EqualFold(key, "path") || strings.EqualFold(key, "type") {
				return "", invalid
			}
		}
	}
	if end, err := d.Token(); err != nil || end != json.Delim('}') {
		return "", invalid
	}
	if _, err := d.Token(); !errors.Is(err, io.EOF) {
		return "", invalid
	}
	if kind != "stdio" || !nativeHostPlainPath(program) {
		return "", invalid
	}
	return program, nil
}
