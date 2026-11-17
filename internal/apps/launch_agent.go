package apps

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/xml"
	"io"
	"path/filepath"
	"strings"

	"github.com/doguyilmaz/ebb/internal/walk"
)

type launchAgentProof struct {
	configuration, program walk.InspectionLocation
	digest                 [32]byte
}

type launchAgentXMLValue struct {
	XMLName  xml.Name
	Text     string     `xml:",chardata"`
	Children []struct{} `xml:",any"`
}

func launchAgentXMLString(d *xml.Decoder, start xml.StartElement) string {
	var value launchAgentXMLValue
	if d.DecodeElement(&value, &start) != nil || len(value.Children) != 0 {
		return ""
	}
	return value.Text
}

func (p launchAgentProof) revalidate(ctx context.Context) error {
	if err := p.configuration.Revalidate(ctx); err != nil {
		return err
	}
	return p.program.Revalidate(ctx)
}

// A LaunchAgent filename is a discovery hint. Only a readable, unambiguous
// definition with a matching label and a verified program inside the selected
// bundle can establish a stronger association. Apple-managed relative programs
// and unsupported plist formats remain visible as kept candidates.
func checkLaunchAgent(ctx context.Context, bundle Bundle, path string, readBudget *int64) (launchAgentProof, string) {
	data, configuration, err := readRelatedMetadata(ctx, path, readBudget)
	if err != nil {
		return launchAgentProof{}, "This LaunchAgent’s configuration could not be checked safely. It stays kept."
	}
	program := launchAgentProgram(data, bundle.BundleID)
	if !relatedPlainPath(program) {
		return launchAgentProof{}, "The filename matches, but the LaunchAgent’s label or program could not be verified. It stays kept."
	}
	relative, ok := relatedProgramPath(bundle, program)
	if !ok {
		return launchAgentProof{}, "This LaunchAgent points outside the selected app. A matching filename does not establish ownership."
	}
	file, target, err := openRelatedObject(ctx, filepath.Join(bundle.stamp.resolved, relative), false)
	if err != nil {
		return launchAgentProof{}, "This LaunchAgent’s program is missing, linked or unavailable. It stays kept."
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil || info.Mode().Perm()&0111 == 0 {
		return launchAgentProof{}, "This LaunchAgent’s program could not be confirmed as executable. It stays kept."
	}
	stamp, err := identity(info)
	if err != nil || stamp.device != bundle.stamp.directory.device || stamp.links != 1 {
		return launchAgentProof{}, "This LaunchAgent’s program may be shared or on another volume. It stays kept."
	}
	proof := launchAgentProof{configuration: configuration, program: target, digest: sha256.Sum256(data)}
	if err := proof.revalidate(ctx); err != nil {
		return launchAgentProof{}, "This LaunchAgent changed during the check. It stays kept."
	}
	return proof, ""
}

func launchAgentProgram(data []byte, bundleID string) string {
	d := xml.NewDecoder(bytes.NewReader(data))
	var label, program, arg0, key string
	depth := 0
	root, dictionary := false, false
	seen := make(map[string]bool)
	for {
		token, err := d.Token()
		if err == io.EOF {
			break
		}
		if err != nil {
			return ""
		}
		switch element := token.(type) {
		case xml.StartElement:
			depth++
			if element.Name.Space != "" {
				return ""
			}
			switch depth {
			case 1:
				if root || element.Name.Local != "plist" {
					return ""
				}
				root = true
			case 2:
				if dictionary || element.Name.Local != "dict" {
					return ""
				}
				dictionary = true
			case 3:
				if key == "" {
					if element.Name.Local != "key" {
						return ""
					}
					key = launchAgentXMLString(d, element)
					folded := strings.ToLower(key)
					if key == "" || seen[folded] || folded == "bundleprogram" || folded == "rootdirectory" {
						return ""
					}
					seen[folded] = true
				} else {
					switch strings.ToLower(key) {
					case "label", "program":
						if (key != "Label" && key != "Program") || element.Name.Local != "string" {
							return ""
						}
						value := &label
						if key == "Program" {
							value = &program
						}
						*value = launchAgentXMLString(d, element)
						if *value == "" {
							return ""
						}
					case "programarguments":
						var array struct {
							Values []launchAgentXMLValue `xml:",any"`
						}
						if key != "ProgramArguments" || element.Name.Local != "array" || d.DecodeElement(&array, &element) != nil || len(array.Values) == 0 {
							return ""
						}
						for _, argument := range array.Values {
							if argument.XMLName != (xml.Name{Local: "string"}) || len(argument.Children) != 0 {
								return ""
							}
						}
						arg0 = array.Values[0].Text
						if arg0 == "" {
							return ""
						}
					default:
						if element.Name.Local == "key" || d.Skip() != nil {
							return ""
						}
					}
					key = ""
				}
				depth--
			}
		case xml.EndElement:
			depth--
		case xml.CharData:
			if strings.TrimSpace(string(element)) != "" {
				return ""
			}
		}
	}
	if !dictionary || depth != 0 || key != "" || bundleID == "" {
		return ""
	}
	label, bundleID = strings.ToLower(label), strings.ToLower(bundleID)
	if label != bundleID && !strings.HasPrefix(label, bundleID+".") {
		return ""
	}
	if program != "" && arg0 != "" && program != arg0 {
		return ""
	}
	if program == "" {
		return arg0
	}
	return program
}
