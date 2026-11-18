package apps

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/xml"
	"errors"
	"io"
	"path/filepath"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// LaunchAgentReference describes a bounded plist read. Only a separate private
// proof can make an installed app's configuration eligible for review.
type LaunchAgentReference struct {
	Label        string `json:"label,omitempty"`
	Target       string `json:"target,omitempty"`
	TargetKind   string `json:"targetKind,omitempty"` // program | bundle-relative
	Match        string `json:"match"`                // recorded | earlier-path | verified | verified-earlier
	ObservedAt   string `json:"observedAt,omitempty"` // earlier verified configuration
	Registration string `json:"registration,omitempty"`
	ConflictPath string `json:"conflictPath,omitempty"`
	Scope        string `json:"scope,omitempty"` // shared when discovered in the all-users directory
}

var errInvalidLaunchAgent = errors.New("invalid LaunchAgent property list")

type launchAgentDefinition struct {
	reference     *LaunchAgentReference
	strictProgram string
	simpleSession bool
	configuration walk.InspectionLocation
	digest        [32]byte
}

type launchAgentProof struct {
	configuration, program walk.InspectionLocation
	digest                 [32]byte
	displayPath            string
}

// Keep the two lowest distinct paths so the result is deterministic even when
// filesystem enumeration order changes. A third path cannot affect the lookup.
type launchAgentLabels map[string][2]string

func (labels launchAgentLabels) record(label, path string) {
	if label == "" {
		return
	}
	paths := labels[label]
	if paths[0] == path || paths[1] == path {
		return
	}
	if paths[0] == "" || path < paths[0] {
		paths[0], paths[1] = path, paths[0]
	} else if paths[1] == "" || path < paths[1] {
		paths[1] = path
	}
	labels[label] = paths
}

func (labels launchAgentLabels) other(label, path string) string {
	paths := labels[label]
	if paths[0] == path {
		return paths[1]
	}
	return paths[0]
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

func readLaunchAgent(ctx context.Context, path string, readBudget *int64) (launchAgentDefinition, error) {
	data, configuration, err := readRelatedMetadata(ctx, path, readBudget)
	if err != nil {
		return launchAgentDefinition{}, err
	}
	fields, err := plist.StringsData(ctx, data, "Label", "Program", "BundleProgram")
	if err != nil {
		if ctx.Err() != nil {
			return launchAgentDefinition{}, ctx.Err()
		}
		return launchAgentDefinition{}, errInvalidLaunchAgent
	}
	label := fields["Label"]
	if len(label) > 255 || !utf8.ValidString(label) || strings.ContainsFunc(label, unicode.IsControl) {
		label = ""
	}
	strictProgram, simpleSession := launchAgentProgram(data, label)
	if !relatedPlainPath(strictProgram) {
		strictProgram = ""
	}
	reference := LaunchAgentReference{Label: label, Match: "recorded"}
	if relative := fields["BundleProgram"]; filepath.IsLocal(relative) && filepath.Clean(relative) == relative && relative != "." && len(relative) <= 4096 && utf8.ValidString(relative) && !strings.ContainsFunc(relative, unicode.IsControl) {
		reference.Target, reference.TargetKind = relative, "bundle-relative"
	} else if strictProgram != "" {
		reference.Target, reference.TargetKind = strictProgram, "program"
	} else if program := fields["Program"]; relatedPlainPath(program) {
		reference.Target, reference.TargetKind = program, "program"
	}
	definition := launchAgentDefinition{strictProgram: strictProgram, simpleSession: simpleSession, configuration: configuration, digest: sha256.Sum256(data)}
	if reference.Target != "" || reference.Label != "" {
		definition.reference = &reference
	}
	return definition, nil
}

// Filename matches and declarations are discovery hints. Authority still
// requires the strict definition and its executable in the selected bundle.
func (d launchAgentDefinition) verify(ctx context.Context, bundle Bundle) (launchAgentProof, string) {
	if d.strictProgram == "" || d.reference == nil || !launchAgentLabelMatches(d.reference.Label, bundle.BundleID) {
		return launchAgentProof{}, "The filename matches, but the LaunchAgent’s label or program could not be verified. It stays kept."
	}
	relative, ok := relatedProgramPath(bundle, d.strictProgram)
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
	proof := launchAgentProof{configuration: d.configuration, program: target, digest: d.digest}
	if err := proof.revalidate(ctx); err != nil {
		return launchAgentProof{}, "This LaunchAgent changed during the check. It stays kept."
	}
	return proof, ""
}

func launchAgentProgram(data []byte, bundleID string) (string, bool) {
	d := xml.NewDecoder(bytes.NewReader(data))
	var label, program, arg0, key string
	depth := 0
	root, dictionary := false, false
	simpleSession := true
	seen := make(map[string]bool)
	for {
		token, err := d.Token()
		if err == io.EOF {
			break
		}
		if err != nil {
			return "", false
		}
		switch element := token.(type) {
		case xml.StartElement:
			depth++
			if element.Name.Space != "" {
				return "", false
			}
			switch depth {
			case 1:
				if root || element.Name.Local != "plist" {
					return "", false
				}
				root = true
			case 2:
				if dictionary || element.Name.Local != "dict" {
					return "", false
				}
				dictionary = true
			case 3:
				if key == "" {
					if element.Name.Local != "key" {
						return "", false
					}
					key = launchAgentXMLString(d, element)
					folded := strings.ToLower(key)
					if key == "" || seen[folded] || folded == "bundleprogram" || folded == "rootdirectory" {
						return "", false
					}
					seen[folded] = true
				} else {
					switch strings.ToLower(key) {
					case "label", "program":
						if (key != "Label" && key != "Program") || element.Name.Local != "string" {
							return "", false
						}
						value := &label
						if key == "Program" {
							value = &program
						}
						*value = launchAgentXMLString(d, element)
						if *value == "" {
							return "", false
						}
					case "programarguments":
						var array struct {
							Values []launchAgentXMLValue `xml:",any"`
						}
						if key != "ProgramArguments" || element.Name.Local != "array" || d.DecodeElement(&array, &element) != nil || len(array.Values) == 0 {
							return "", false
						}
						for _, argument := range array.Values {
							if argument.XMLName != (xml.Name{Local: "string"}) || len(argument.Children) != 0 {
								return "", false
							}
						}
						arg0 = array.Values[0].Text
						if arg0 == "" {
							return "", false
						}
					case "limitloadtosessiontype":
						if key == "LimitLoadToSessionType" && element.Name.Local == "string" {
							session := launchAgentXMLString(d, element)
							simpleSession = simpleSession && session == "Aqua"
						} else {
							simpleSession = false
							if d.Skip() != nil {
								return "", false
							}
						}
					default:
						switch key {
						case "Disabled", "KeepAlive", "RunAtLoad", "StandardErrorPath", "StandardOutPath":
						default:
							simpleSession = false
						}
						if element.Name.Local == "key" || d.Skip() != nil {
							return "", false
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
				return "", false
			}
		}
	}
	if !dictionary || depth != 0 || key != "" || !launchAgentLabelMatches(label, bundleID) {
		return "", false
	}
	if program != "" && arg0 != "" && program != arg0 {
		return "", false
	}
	if program == "" {
		return arg0, simpleSession
	}
	return program, simpleSession
}

func launchAgentLabelMatches(label, bundleID string) bool {
	label, bundleID = strings.ToLower(label), strings.ToLower(bundleID)
	return bundleID != "" && (label == bundleID || strings.HasPrefix(label, bundleID+"."))
}
