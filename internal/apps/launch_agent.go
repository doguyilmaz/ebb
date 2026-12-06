package apps

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/xml"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/plist"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

// LaunchAgentReference describes a bounded plist read. Only a separate private
// proof can make an installed app's configuration eligible for review.
type LaunchAgentReference struct {
	Label        string `json:"label,omitempty"`
	Target       string `json:"target,omitempty"`
	TargetKind   string `json:"targetKind,omitempty"` // program | bundle-relative
	Match        string `json:"match"`                // recorded | program-path | earlier-path | verified | verified-earlier
	ObservedAt   string `json:"observedAt,omitempty"` // earlier verified configuration
	Registration string `json:"registration,omitempty"`
	ConflictPath string `json:"conflictPath,omitempty"`
	Scope        string `json:"scope,omitempty"` // shared (all-users agent) | system (daemon)
}

var errInvalidLaunchAgent = errors.New("invalid LaunchAgent property list")

type launchAgentDefinition struct {
	reference         *LaunchAgentReference
	referencedProgram string
	uncertainLabels   bool
	invocation        sys.LaunchAgentInvocation
	simpleSession     bool
	configuration     walk.InspectionLocation
	digest            [32]byte
}

type launchAgentProof struct {
	configuration, program walk.InspectionLocation
	digest                 [32]byte
	displayPath            string
	label                  string
	invocation             sys.LaunchAgentInvocation
	simpleSession          bool
}

func (p launchAgentProof) retainedBytes() uint64 {
	return p.configuration.RetainedBytes() + p.program.RetainedBytes() + uint64(192+len(p.displayPath)+len(p.label)+len(p.invocation.Program))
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
	definition, err := decodeLaunchAgent(ctx, data)
	definition.configuration = configuration
	return definition, err
}

func screenLaunchAgent(ctx context.Context, directory *os.File, directoryDevice uint64, path string, readBudget *int64, bundle Bundle) (launchAgentDefinition, error) {
	data, err := readRelatedMetadataAt(ctx, directory, directoryDevice, path, readBudget)
	if err != nil {
		return launchAgentDefinition{}, err
	}
	observation, err := decodeLaunchAgent(ctx, data)
	if err != nil {
		return launchAgentDefinition{}, err
	}
	if _, inside := relatedProgramPath(bundle, observation.referencedProgram); !inside {
		return observation, nil
	}
	// Positives get their own full provenance. The discovery budget has
	// already paid for these bytes; the reread must match all of them.
	confirmationBudget := int64(len(data))
	confirmed, err := readLaunchAgent(ctx, path, &confirmationBudget)
	if err != nil || confirmed.digest != observation.digest {
		return launchAgentDefinition{}, errors.New("LaunchAgent changed before its program could be confirmed")
	}
	return confirmed, nil
}

func visitLaunchAgentNames(ctx context.Context, folder *os.File, remaining *int, visit func(string) error) error {
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		entries, err := folder.ReadDir(64)
		for _, entry := range entries {
			*remaining -= 1
			if *remaining < 0 {
				return errRelatedBudget
			}
			if entry.IsDir() || !strings.EqualFold(filepath.Ext(entry.Name()), ".plist") {
				continue
			}
			if err := visit(entry.Name()); err != nil {
				return err
			}
		}
		if errors.Is(err, io.EOF) {
			return nil
		}
		if err != nil {
			return err
		}
	}
}

func decodeLaunchAgent(ctx context.Context, data []byte) (launchAgentDefinition, error) {
	binary := bytes.HasPrefix(data, []byte("bplist00"))
	var err error
	var fields map[string]string
	var simpleSession bool
	var uncertainLabels bool
	if binary {
		var decoded plist.BinaryLaunchAgent
		decoded, err = plist.BinaryLaunchAgentFields(ctx, data)
		fields, simpleSession, uncertainLabels = decoded.Fields, decoded.SimpleSession, decoded.UncertainLabels
	} else {
		fields, err = plist.StringsData(ctx, data, "Label", "Program", "BundleProgram")
	}
	if err != nil {
		if ctx.Err() != nil {
			return launchAgentDefinition{}, ctx.Err()
		}
		if binary {
			// An unreadable binary dictionary cannot rule out a label conflict.
			return launchAgentDefinition{}, err
		}
		return launchAgentDefinition{}, errInvalidLaunchAgent
	}
	label := fields["Label"]
	if len(label) > 255 || !utf8.ValidString(label) || strings.ContainsFunc(label, unicode.IsControl) {
		label = ""
	}
	var invocation sys.LaunchAgentInvocation
	program := fields["ReferencedProgram"]
	if !binary {
		invocation, simpleSession = launchAgentProgram(data, label)
		if !relatedPlainPath(invocation.Program) {
			invocation.Program = ""
		}
		program = invocation.Program
	}
	if !relatedPlainPath(program) || label == "" {
		program = ""
	}
	reference := LaunchAgentReference{Label: label, Match: "recorded"}
	if relative := fields["BundleProgram"]; filepath.IsLocal(relative) && filepath.Clean(relative) == relative && relative != "." && len(relative) <= 4096 && utf8.ValidString(relative) && !strings.ContainsFunc(relative, unicode.IsControl) {
		reference.Target, reference.TargetKind = relative, "bundle-relative"
	} else if program != "" {
		reference.Target, reference.TargetKind = program, "program"
	} else if program := fields["Program"]; relatedPlainPath(program) {
		reference.Target, reference.TargetKind = program, "program"
	}
	definition := launchAgentDefinition{referencedProgram: program, uncertainLabels: uncertainLabels, invocation: invocation, simpleSession: simpleSession, digest: sha256.Sum256(data)}
	if reference.Target != "" || reference.Label != "" {
		definition.reference = &reference
	}
	return definition, nil
}

// The installed-app path passes its independently parsed invocation. The
// presence watcher can also pass a strictly checked binary declaration for a
// historical observation, which carries no invocation for stopping a service.
func (d launchAgentDefinition) verify(ctx context.Context, bundle Bundle, program string) (launchAgentProof, string) {
	if program == "" || d.reference == nil || !launchAgentLabelMatches(d.reference.Label, bundle.BundleID) {
		return launchAgentProof{}, "The service label or program could not be verified for this app. The configuration stays kept."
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
	proof := launchAgentProof{configuration: d.configuration, program: target, digest: d.digest, label: d.reference.Label, invocation: d.invocation, simpleSession: d.simpleSession}
	if err := proof.revalidate(ctx); err != nil {
		return launchAgentProof{}, "This LaunchAgent changed during the check. It stays kept."
	}
	return proof, ""
}

func launchAgentProgram(data []byte, labelExpected string) (sys.LaunchAgentInvocation, bool) {
	d := xml.NewDecoder(bytes.NewReader(data))
	var label, program, arg0, key string
	var arguments [sha256.Size]byte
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
			return sys.LaunchAgentInvocation{}, false
		}
		switch element := token.(type) {
		case xml.StartElement:
			depth++
			if element.Name.Space != "" {
				return sys.LaunchAgentInvocation{}, false
			}
			switch depth {
			case 1:
				if root || element.Name.Local != "plist" {
					return sys.LaunchAgentInvocation{}, false
				}
				root = true
			case 2:
				if dictionary || element.Name.Local != "dict" {
					return sys.LaunchAgentInvocation{}, false
				}
				dictionary = true
			case 3:
				if key == "" {
					if element.Name.Local != "key" {
						return sys.LaunchAgentInvocation{}, false
					}
					key = launchAgentXMLString(d, element)
					folded := strings.ToLower(key)
					if key == "" || seen[folded] || folded == "bundleprogram" || folded == "rootdirectory" {
						return sys.LaunchAgentInvocation{}, false
					}
					seen[folded] = true
				} else {
					switch strings.ToLower(key) {
					case "label", "program":
						if (key != "Label" && key != "Program") || element.Name.Local != "string" {
							return sys.LaunchAgentInvocation{}, false
						}
						value := &label
						if key == "Program" {
							value = &program
						}
						*value = launchAgentXMLString(d, element)
						if *value == "" {
							return sys.LaunchAgentInvocation{}, false
						}
					case "programarguments":
						var array struct {
							Values []launchAgentXMLValue `xml:",any"`
						}
						if key != "ProgramArguments" || element.Name.Local != "array" || d.DecodeElement(&array, &element) != nil || len(array.Values) == 0 {
							return sys.LaunchAgentInvocation{}, false
						}
						args := make([]string, 0, len(array.Values))
						for _, argument := range array.Values {
							if argument.XMLName != (xml.Name{Local: "string"}) || len(argument.Children) != 0 {
								return sys.LaunchAgentInvocation{}, false
							}
							simpleSession = simpleSession && !strings.ContainsFunc(argument.Text, unicode.IsControl)
							args = append(args, argument.Text)
						}
						arg0 = args[0]
						if arg0 == "" {
							return sys.LaunchAgentInvocation{}, false
						}
						arguments = sha256.Sum256([]byte(strings.Join(args, "\x00")))
					case "limitloadtosessiontype":
						if key == "LimitLoadToSessionType" && element.Name.Local == "string" {
							session := launchAgentXMLString(d, element)
							simpleSession = simpleSession && session == "Aqua"
						} else {
							simpleSession = false
							if d.Skip() != nil {
								return sys.LaunchAgentInvocation{}, false
							}
						}
					default:
						switch key {
						case "Disabled", "KeepAlive", "RunAtLoad", "StandardErrorPath", "StandardOutPath":
						default:
							simpleSession = false
						}
						if element.Name.Local == "key" || d.Skip() != nil {
							return sys.LaunchAgentInvocation{}, false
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
				return sys.LaunchAgentInvocation{}, false
			}
		}
	}
	if !dictionary || depth != 0 || key != "" || label == "" || label != labelExpected {
		return sys.LaunchAgentInvocation{}, false
	}
	if program != "" && arg0 != "" && program != arg0 {
		return sys.LaunchAgentInvocation{}, false
	}
	if program == "" {
		program = arg0
	}
	return sys.LaunchAgentInvocation{Program: program, Arguments: arguments}, simpleSession
}

func launchAgentLabelMatches(label, bundleID string) bool {
	label, bundleID = strings.ToLower(label), strings.ToLower(bundleID)
	return bundleID != "" && (label == bundleID || strings.HasPrefix(label, bundleID+"."))
}
