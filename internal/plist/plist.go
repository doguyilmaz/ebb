// Package plist decodes property lists by converting them to JSON with
// plutil, which reads XML and binary plists alike.
package plist

import (
	"bytes"
	"context"
	"encoding/json"
	"encoding/xml"
	"errors"
	"io"
	"os"
	"slices"
	"strings"

	"github.com/doguyilmaz/ebb/internal/sys"
)

func DecodeFile(ctx context.Context, env sys.Env, path string, v any) error {
	out, err := env.Run(ctx, "", "plutil", "-convert", "json", "-o", "-", path)
	if err != nil {
		return err
	}
	return json.Unmarshal(out, v)
}

// JSON converts an in-memory plist to JSON.
func JSON(ctx context.Context, env sys.Env, data []byte) ([]byte, error) {
	f, err := os.CreateTemp("", "ebb-*.plist")
	if err != nil {
		return nil, err
	}
	defer os.Remove(f.Name())
	if _, err := f.Write(data); err != nil {
		f.Close()
		return nil, err
	}
	if err := f.Close(); err != nil {
		return nil, err
	}
	return env.Run(ctx, "", "plutil", "-convert", "json", "-o", "-", f.Name())
}

// Strings reads top-level string values of a plist file. It goes through XML,
// which plutil writes for every plist (JSON fails on dates and data, which
// some Info.plist files hold).
func Strings(ctx context.Context, env sys.Env, path string, keys ...string) (map[string]string, error) {
	if values, handled, err := nativeStringsFile(ctx, path, keys); handled {
		return values, err
	}
	out, err := env.Run(ctx, "", "plutil", "-convert", "xml1", "-o", "-", path)
	if err != nil {
		return nil, err
	}
	return topStrings(out, keys)
}

// StringsData decodes already-read bytes, so callers can bind metadata to the
// same bounded file read they fingerprinted. It invokes no external tool.
func StringsData(ctx context.Context, data []byte, keys ...string) (map[string]string, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if len(data) == 0 || len(data) > 16<<20 {
		return nil, errors.New("property list data is empty or exceeds 16 MiB")
	}
	if values, handled, err := nativeStringsBytes(data, keys); handled {
		if err == nil {
			err = ctx.Err()
		}
		return values, err
	}
	values, err := topStrings(data, keys)
	if err == nil {
		err = ctx.Err()
	}
	return values, err
}

// BinaryLaunchAgentFields reads only the label and program declarations from
// the supplied bytes. ReferencedProgram is present for a direct declaration
// without a conflicting argument, managed target or alternate root. The caller
// still has to validate the path. These fields do not authorize a service action.
func BinaryLaunchAgentFields(ctx context.Context, data []byte) (map[string]string, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if len(data) > 64<<10 || !bytes.HasPrefix(data, []byte("bplist00")) {
		return nil, errors.New("invalid or oversized binary LaunchAgent property list")
	}
	fields, err := nativeBinaryLaunchAgent(data)
	if err == nil {
		err = ctx.Err()
	}
	return fields, err
}

func topStrings(data []byte, keys []string) (map[string]string, error) {
	d := xml.NewDecoder(bytes.NewReader(data))
	got := map[string]string{}
	depth, key := 0, ""
	root, dictionary, pending := false, false, false
	for {
		tok, err := d.Token()
		if err != nil {
			if errors.Is(err, io.EOF) {
				if !dictionary || depth != 0 || pending {
					return nil, errors.New("invalid property list dictionary")
				}
				return got, nil
			}
			return got, err
		}
		switch t := tok.(type) {
		case xml.StartElement:
			depth++
			if depth == 1 {
				if root || t.Name.Local != "plist" {
					return nil, errors.New("invalid property list root")
				}
				root = true
			}
			if depth == 2 {
				if dictionary || t.Name.Local != "dict" {
					return nil, errors.New("property list root must contain one dictionary")
				}
				dictionary = true
			}
			// plist > dict > key|string: depth 3 is the top-level dict's children.
			if depth != 3 {
				continue
			}
			if (t.Name.Local == "key") == pending {
				return nil, errors.New("property list dictionary needs alternating keys and values")
			}
			var text string
			if err := d.DecodeElement(&text, &t); err != nil {
				return got, err
			}
			depth--
			switch t.Name.Local {
			case "key":
				key = text
				pending = true
			case "string":
				if slices.Contains(keys, key) {
					got[key] = text
				}
				key = ""
				pending = false
			default:
				key = ""
				pending = false
			}
		case xml.EndElement:
			depth--
		case xml.CharData:
			if depth < 3 && strings.TrimSpace(string(t)) != "" {
				return nil, errors.New("unexpected text outside property list values")
			}
		}
	}
}
