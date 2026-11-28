package apps

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/walk"
)

// RelatedLocation is a relationship candidate, not a size measurement or
// exclusive ownership claim. Shared/uncertain data stays out of automatic removal.
type RelatedLocation struct {
	Path              string                      `json:"path"`
	Relation          string                      `json:"relation"` // identifier | name | documented | entitlement | native-host | container-metadata | recent-documents
	Shared            bool                        `json:"shared"`
	Uncertain         bool                        `json:"uncertain"`
	KeptBecause       string                      `json:"keptBecause,omitempty"`
	NativeHost        *NativeHostReference        `json:"nativeHost,omitempty"`
	ContainerMetadata *ContainerMetadataReference `json:"containerMetadata,omitempty"`
	LaunchAgent       *LaunchAgentReference       `json:"launchAgent,omitempty"`
	OtherApplication  *RelatedApplicationMatch    `json:"otherApplication,omitempty"`
}

// Keep the protection even when the optional explanation exceeds the report budget.
func (c *RelatedCandidates) recordSharedMatch(location *RelatedLocation, match *RelatedApplicationMatch) {
	if match == nil {
		return
	}
	location.Shared = true
	if size := match.textBytes(); c.matchEvidenceBytes+size <= 128<<10 {
		location.OtherApplication = match
		c.matchEvidenceBytes += size
	}
}

type relatedRoots struct {
	home, sharedLaunchAgents, systemLaunchDaemons, systemBrowserLibrary string
}

type RelatedCandidates struct {
	Locations []RelatedLocation `json:"locations"`
	Complete  bool              `json:"complete"` // requested matching places only, not all possible app data
	Issues    []CatalogueIssue  `json:"issues,omitempty"`

	relatedRoots
	resolvedHome           string
	homeStamp              fileIdentity
	bundle                 Bundle
	catalogue              CatalogueProof
	signature              AppSignature
	otherInstallations     []RelatedApplicationMatch
	matchEvidenceBytes     int
	absent                 *AbsentApplication
	nativeHosts            []nativeHostProof
	containers             []containerMetadataProof
	launchAgents           []launchAgentProof
	historicalLaunchAgents map[string]historicalLaunchAgent
	fingerprint            [32]byte
	valid                  bool
}

var errRelatedBudget = errors.New("related-file discovery reached its bounds")

// DiscoverRelated lists immediate Library entries, documented defaults and bounded
// browser native-host manifests. It never walks a matched subtree or runs a tool.
func DiscoverRelated(ctx context.Context, home string, bundle Bundle, catalogue Catalogue) (RelatedCandidates, error) {
	return discoverRelated(ctx, relatedRoots{home: home}, bundle, catalogue, nil)
}

func DiscoverAbsentRelated(ctx context.Context, home string, absent AbsentApplication, catalogue Catalogue) (RelatedCandidates, error) {
	return discoverRelated(ctx, relatedRoots{home: home}, absent.bundle, catalogue, &absent)
}

func discoverRelated(ctx context.Context, roots relatedRoots, bundle Bundle, catalogue Catalogue, absent *AbsentApplication) (RelatedCandidates, error) {
	home := roots.home
	if err := ctx.Err(); err != nil {
		return RelatedCandidates{}, err
	}
	if absent != nil && (!absent.valid || absent.env == nil || home != absent.env.Home()) {
		return RelatedCandidates{}, ErrAppAbsenceUnknown
	}
	proof := catalogue.Proof()
	if !proof.valid || bundle.stamp == (bundleStamp{}) {
		return RelatedCandidates{}, errors.New("choose an application from an owned catalogue read")
	}
	if absent == nil {
		if err := bundle.Revalidate(ctx); err != nil {
			return RelatedCandidates{}, err
		}
		// The chosen path may use a parent alias or a firmlink spelling different
		// from the catalogue. Bind the actual directory and same metadata read,
		// while retaining/revalidating the chosen display path independently.
		if !slices.ContainsFunc(catalogue.Bundles, func(entry Bundle) bool {
			return entry.stamp.directory == bundle.stamp.directory && entry.stamp.infoDirectory == bundle.stamp.infoDirectory && entry.stamp.info == bundle.stamp.info && entry.stamp.infoPath == bundle.stamp.infoPath && entry.stamp.digest == bundle.stamp.digest
		}) {
			return RelatedCandidates{}, errors.New("chosen application is not in this owned catalogue")
		}
	} else if err := absent.revalidateCatalogue(ctx, catalogue); err != nil {
		return RelatedCandidates{}, err
	}
	if !filepath.IsAbs(home) || filepath.Clean(home) != home || len(home) > 4096 || !utf8.ValidString(home) || strings.ContainsRune(home, 0) {
		return RelatedCandidates{}, errors.New("app data needs a bounded plain absolute home folder")
	}
	before, err := os.Stat(home)
	if err != nil {
		return RelatedCandidates{}, err
	}
	if !before.IsDir() || bundleDataless(before) {
		return RelatedCandidates{}, errors.New("home folder must resolve to a downloaded directory")
	}
	resolved, err := filepath.EvalSymlinks(home)
	if err != nil {
		return RelatedCandidates{}, err
	}
	root, err := os.OpenRoot(home)
	if err != nil {
		return RelatedCandidates{}, err
	}
	defer root.Close()
	opened, err := root.Stat(".")
	if err != nil || !os.SameFile(before, opened) {
		return RelatedCandidates{}, errors.New("home folder changed while opening it")
	}
	homeStamp, err := identity(opened)
	if err != nil {
		return RelatedCandidates{}, err
	}
	homeStamp.size, homeStamp.modified, homeStamp.changed, homeStamp.links = 0, 0, 0, 0
	out := RelatedCandidates{Locations: []RelatedLocation{}, Complete: true, relatedRoots: roots, resolvedHome: resolved,
		homeStamp: homeStamp, bundle: bundle, catalogue: proof, absent: absent, valid: true}
	launchAgentDirectory := filepath.Join("Library", "LaunchAgents")
	launchAgentRoot := filepath.Join(home, launchAgentDirectory)
	launchAgentCoverageComplete := true
	issue := func(path, message string) {
		out.Complete = false
		if relatedWithin(path, launchAgentRoot) {
			launchAgentCoverageComplete = false
		}
		if len(out.Issues) < 128 {
			out.Issues = append(out.Issues, CatalogueIssue{Path: path, Message: message})
		}
	}
	signature := AppSignature{State: "unavailable", Groups: []string{}}
	if absent == nil {
		signature, err = readAppSignature(ctx, bundle)
		if err != nil {
			return RelatedCandidates{}, err
		}
	}
	out.signature = signature
	groups := map[string]bool{}
	for _, group := range signature.Groups {
		groups[strings.ToLower(group)] = true
	}
	if signature.State == "recorded" && !signature.Complete {
		issue(bundle.Path, "Some declared app groups could not be read; additional shared data may exist.")
	}
	claims := compileRelatedClaims(home, bundle, catalogue.Bundles)
	// Copies are useful review evidence even when no related files were found.
	// Keep the displayed list bounded independently of shared-file protection.
	for _, claim := range claims {
		if claim.sameBundle {
			out.otherInstallations = append(out.otherInstallations, *claim.match("same-identifier"))
			if len(out.otherInstallations) == 12 {
				break
			}
		}
	}
	names := relatedNames(bundle)
	id := strings.ToLower(bundle.BundleID)
	remaining, retained := 32768, 0
	launchAgentReadBudget := int64(1 << 20)
	additionalAgents, additionalAgentReadBudget := 256, int64(1<<20)
	agentLabels := make(launchAgentLabels)
	pendingHistorical := make(map[string]historicalLaunchAgent)
	var launchAgentProofBytes uint64
	seen := map[string]bool{}
	add := func(relative, relation string, shared bool, screen func(context.Context, string, *int64) (launchAgentDefinition, error)) error {
		if err := ctx.Err(); err != nil {
			return err
		}
		path := filepath.Join(home, relative)
		if relation == "entitlement" {
			shared = true
		}
		if len(path) > 4096 || !utf8.ValidString(path) {
			issue(home, "A related location has an unsupported path.")
			return nil
		}
		if seen[path] {
			return nil
		}
		additionalAgent := screen != nil
		info, err := root.Lstat(relative)
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		if err != nil || (!info.IsDir() && !info.Mode().IsRegular()) || bundleDataless(info) {
			issue(path, "This location is unavailable, a link/special file or not downloaded; it is kept.")
			return nil
		}
		isLaunchAgent := filepath.Dir(relative) == launchAgentDirectory
		var agent launchAgentDefinition
		var agentErr error
		if isLaunchAgent {
			agentPath := filepath.Join(resolved, relative)
			if additionalAgent {
				if !info.Mode().IsRegular() {
					return nil
				}
				if additionalAgents == 0 {
					return errRelatedBudget
				}
				additionalAgents--
				agent, agentErr = screen(ctx, agentPath, &additionalAgentReadBudget)
			} else {
				agent, agentErr = readLaunchAgent(ctx, agentPath, &launchAgentReadBudget)
			}
			if err := ctx.Err(); err != nil {
				return err
			}
			if agent.reference != nil {
				agentLabels.record(agent.reference.Label, path)
			}
			labelReadFailed := agentErr != nil && !errors.Is(agentErr, errInvalidLaunchAgent) && !(additionalAgent && errors.Is(agentErr, errRelatedBudget))
			if agent.uncertainLabels || labelReadFailed {
				issue(path, "This LaunchAgent’s label could not be checked safely.")
			}
			_, inside := relatedProgramPath(bundle, agent.referencedProgram)
			if additionalAgent && (agentErr != nil || !inside) {
				if errors.Is(agentErr, errRelatedBudget) {
					return errRelatedBudget
				}
				return nil
			}
			if additionalAgent && absent == nil {
				agent.reference.Match = "program-path"
			}
			if absent != nil && inside {
				agent.reference.Match = "earlier-path"
				if absent.observedLaunchAgent(ctx, agent) {
					agent.reference.Match = "verified-earlier"
					agent.reference.ObservedAt = absent.observation.launchAgentsChecked.Format(time.RFC3339Nano)
					if agent.simpleSession {
						pendingHistorical[path] = historicalLaunchAgent{
							observedLaunchAgent: observedLaunchAgent{configuration: agent.configuration, digest: agent.digest},
							label:               agent.reference.Label, shared: roots.sharedLaunchAgents, absence: absent,
						}
					}
				}
			}
		}
		unrecognizedHost := false
		if relation == "recent-documents" {
			stamp, stampErr := identity(info)
			if !info.Mode().IsRegular() || stampErr != nil || stamp.links != 1 {
				issue(path, "Recent-document history must be a single-link regular file; this location stays kept.")
				return nil
			}
		}
		if filepath.Dir(relative) == filepath.Join("Library", byHostPreferences) {
			if !info.Mode().IsRegular() {
				issue(path, "A host-specific preference must be a regular file; this location is kept.")
				return nil
			}
			_, standard, _ := byHostDomain(strings.ToLower(filepath.Base(relative)))
			unrecognizedHost = !standard
		}
		cost := len(path)
		if agent.reference != nil {
			cost += len(agent.reference.Target) + len(agent.reference.Label)
		}
		if len(out.Locations) == 512 || retained+cost > 1<<20 {
			issue(home, "The app reached its related-location budget; review additional files separately.")
			return errRelatedBudget
		}
		historicalUncertain := absent != nil && (relation != "identifier" || relatedWithin(path, filepath.Join(home, "Library", "Application Scripts")) || relatedWithin(path, filepath.Join(home, "Library", "LaunchAgents")))
		location := RelatedLocation{Path: path, Relation: relation, Shared: shared, Uncertain: !catalogue.Complete || historicalUncertain || unrecognizedHost, LaunchAgent: agent.reference}
		if !location.Shared {
			match, err := claimedByAnother(ctx, home, path, claims)
			if err != nil {
				return err
			}
			out.recordSharedMatch(&location, match)
		}
		switch {
		case shared:
			location.KeptBecause = "Group or documented shared data may be used by other apps and extensions."
		case location.Shared:
			location.KeptBecause = "Another installed app also matches this location or an overlapping folder."
		case historicalUncertain && agent.reference != nil && agent.reference.Match == "verified-earlier":
			location.KeptBecause = "The configuration is unchanged since its program was verified in the installed app. Current service registration still needs a check."
			if !agent.simpleSession {
				location.KeptBecause = "This configuration uses a session or launch option that needs separate verification."
			}
		case historicalUncertain && agent.reference != nil && agent.reference.Match == "earlier-path":
			location.KeptBecause = "The program points to the app’s earlier location. Current ownership and service registration are unverified, so this file stays kept."
		case historicalUncertain && agent.reference != nil && agent.reference.TargetKind == "bundle-relative":
			location.KeptBecause = "This target is relative to the service’s registered app. Its current registration is unverified, so this file stays kept."
		case historicalUncertain:
			if relation == "recent-documents" {
				location.KeptBecause = "A historical app identity does not establish current ownership of this recent-document history. It stays kept."
			} else {
				location.KeptBecause = "A historical name or helper relationship does not establish current ownership. Review this location separately."
			}
		case unrecognizedHost:
			location.KeptBecause = "The filename resembles host-specific preferences, but its host suffix is not recognized. This file stays kept."
		case location.Uncertain:
			location.KeptBecause = "The app catalogue is incomplete; another app may use this data."
		}
		if isLaunchAgent && !location.Shared && !location.Uncertain {
			var proof launchAgentProof
			reason := "This LaunchAgent’s configuration could not be checked safely. It stays kept."
			if agentErr == nil {
				proof, reason = agent.verify(ctx, bundle, agent.invocation.Program)
			}
			if err := ctx.Err(); err != nil {
				return err
			}
			if reason == "" && !proof.simpleSession {
				reason = "This configuration uses a session or launch option that needs separate verification."
			}
			if reason == "" && canCheckLaunchAgentACL && checkLaunchAgentFile(ctx, proof.configuration) != nil {
				reason = "The service configuration or its folder could not be verified as private to this account."
			}
			if reason == "" {
				proof.displayPath = path
				charge := proof.retainedBytes()
				if launchAgentProofBytes+charge <= 4<<20 {
					launchAgentProofBytes += charge
					out.launchAgents = append(out.launchAgents, proof)
					location.LaunchAgent.Match = "verified"
				} else {
					reason = "This LaunchAgent went beyond the available configuration evidence budget. It stays kept."
				}
			}
			if reason != "" {
				location.Uncertain, location.KeptBecause = true, reason
			}
		}
		seen[path] = true
		retained += cost
		out.Locations = append(out.Locations, location)
		return nil
	}
	list := func(relative string, match func(string) (string, bool), shared bool) error {
		path := filepath.Join(home, relative)
		before, err := root.Lstat(relative)
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		if err != nil || !before.IsDir() || bundleDataless(before) {
			issue(path, "This app-data folder could not be read without following unavailable or linked data.")
			return nil
		}
		stamp, err := identity(before)
		if err != nil {
			return err
		}
		err = walk.VisitDirectory(ctx, resolved, relative, func(entry walk.DirectoryEntry) error {
			remaining--
			if remaining < 0 {
				issue(path, "App-data discovery reached its directory-entry budget.")
				return errRelatedBudget
			}
			if !utf8.ValidString(entry.Name) {
				issue(path, "An entry has a name the application cannot represent safely.")
				return nil
			}
			relation, ok := match(entry.Name)
			if !ok {
				return nil
			}
			if entry.Err != nil {
				issue(filepath.Join(path, entry.Name), "This matching entry could not be read; it is kept.")
				return nil
			}
			return add(filepath.Join(relative, entry.Name), relation, shared, nil)
		})
		if err != nil {
			if errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) || errors.Is(err, errRelatedBudget) {
				return err
			}
			issue(path, "This app-data folder was only partly read.")
		}
		after, err := root.Lstat(relative)
		if err != nil {
			issue(path, "This app-data folder changed during discovery.")
			return nil
		}
		current, err := identity(after)
		if err != nil || current != stamp {
			issue(path, "This app-data folder changed during discovery.")
		}
		return nil
	}
	limited := false
	for _, place := range places {
		err := list(filepath.Join("Library", place.dir), func(name string) (string, bool) {
			folded := strings.ToLower(name)
			if (place.dir == "Group Containers" || place.dir == "Application Scripts") && groups[folded] {
				return "entitlement", true
			}
			if !place.match(folded, id, names) {
				return "", false
			}
			if place.match(folded, id, nil) {
				return "identifier", true
			}
			return "name", true
		}, place.dir == "Group Containers")
		if errors.Is(err, errRelatedBudget) {
			limited = true
			break
		}
		if err != nil {
			return RelatedCandidates{}, err
		}
	}
	if !limited {
		for _, known := range knownLocations(bundle.BundleID) {
			var err error
			if known.contents {
				err = list(known.path, func(string) (string, bool) { return "documented", true }, known.shared)
			} else {
				err = add(known.path, "documented", known.shared, nil)
			}
			if errors.Is(err, errRelatedBudget) {
				break
			}
			if err != nil {
				return RelatedCandidates{}, err
			}
		}
	}
	if !limited {
		err := list(filepath.Join("Library", recentDocumentsDirectory), func(name string) (string, bool) {
			return "recent-documents", matchesRecentDocuments(name, bundle.BundleID)
		}, false)
		if errors.Is(err, errRelatedBudget) {
			limited = true
		} else if err != nil {
			return RelatedCandidates{}, err
		}
	}
	if !limited {
		if err := discoverContainerMetadata(ctx, &out, catalogue, seen, &retained, issue); err != nil {
			return RelatedCandidates{}, err
		}
	}
	if !limited {
		if err := discoverNativeHosts(ctx, &out, catalogue, seen, &retained, issue); err != nil {
			return RelatedCandidates{}, err
		}
	}
	// A matching program may live in a differently named plist even if
	// none of the first pass's filenames matched this application.
	if !limited {
		err := func() error {
			folder, proof, err := openRelatedObject(ctx, filepath.Join(resolved, launchAgentDirectory), true)
			if errors.Is(err, os.ErrNotExist) {
				return nil
			}
			if err != nil {
				issue(launchAgentRoot, "The LaunchAgent folder could not be verified.")
				return ctx.Err()
			}
			defer folder.Close()
			screen := func(ctx context.Context, path string, budget *int64) (launchAgentDefinition, error) {
				return screenLaunchAgent(ctx, folder, proof.Device(), path, budget, bundle)
			}
			err = visitLaunchAgentNames(ctx, folder, &remaining, func(name string) error {
				if !utf8.ValidString(name) {
					issue(launchAgentRoot, "A LaunchAgent has a name the application cannot represent safely.")
					return nil
				}
				return add(filepath.Join(launchAgentDirectory, name), "launch-agent-reference", false, screen)
			})
			if bindingErr := proof.Revalidate(ctx); bindingErr != nil {
				issue(launchAgentRoot, "The LaunchAgent folder changed during its check. Its configurations stay kept.")
			}
			if ctx.Err() != nil {
				return ctx.Err()
			}
			return err
		}()
		if ctxErr := ctx.Err(); ctxErr != nil {
			return RelatedCandidates{}, ctxErr
		}
		if errors.Is(err, errRelatedBudget) {
			issue(launchAgentRoot, "The file check only covered some LaunchAgent program references and service labels.")
		} else if err != nil {
			issue(launchAgentRoot, "The LaunchAgent folder was only partly read.")
		}
	}
	if !limited && roots.sharedLaunchAgents != "" {
		if err := out.readSharedLaunchAgents(ctx, agentLabels, &retained); err != nil {
			if ctx.Err() != nil {
				return RelatedCandidates{}, ctx.Err()
			}
			launchAgentCoverageComplete = false
			issue(roots.sharedLaunchAgents, "The shared LaunchAgent folder could only be partly checked.")
		}
	}
	if !limited && roots.systemLaunchDaemons != "" {
		if err := out.readSystemLaunchDaemons(ctx, &retained); err != nil {
			if ctx.Err() != nil {
				return RelatedCandidates{}, ctx.Err()
			}
			issue(roots.systemLaunchDaemons, "The LaunchDaemon folder could only be partly checked.")
		}
	}
	after, err := os.Stat(home)
	if err != nil || !os.SameFile(before, after) || !after.IsDir() {
		return RelatedCandidates{}, errors.New("home folder changed during app-data discovery")
	}
	if current, err := filepath.EvalSymlinks(home); err != nil || current != resolved {
		return RelatedCandidates{}, errors.New("home alias changed during app-data discovery")
	}
	if err := proof.Revalidate(ctx); err != nil {
		return RelatedCandidates{}, err
	}
	slices.SortFunc(out.Locations, func(a, b RelatedLocation) int { return strings.Compare(a.Path, b.Path) })
	completeAgentCoverage := !limited && launchAgentCoverageComplete
	keptAgents := out.keepAmbiguousLaunchAgents(agentLabels, completeAgentCoverage, &retained)
	for path := range keptAgents {
		delete(pendingHistorical, path)
	}
	out.checkHistoricalLaunchAgents(ctx, pendingHistorical, completeAgentCoverage)
	if err := ctx.Err(); err != nil {
		return RelatedCandidates{}, err
	}
	out.launchAgents = slices.DeleteFunc(out.launchAgents, func(proof launchAgentProof) bool { return keptAgents[proof.displayPath] })
	slices.SortFunc(out.launchAgents, func(a, b launchAgentProof) int {
		return strings.Compare(a.configuration.ResolvedPath(), b.configuration.ResolvedPath())
	})
	out.fingerprint = relatedFingerprint(out)
	return out, nil
}

func (c *RelatedCandidates) keepAmbiguousLaunchAgents(labels launchAgentLabels, complete bool, retained *int) map[string]bool {
	kept := make(map[string]bool)
	for i := range c.Locations {
		location := &c.Locations[i]
		agent := location.LaunchAgent
		if agent == nil || agent.Label == "" || agent.Scope == "system" {
			continue
		}
		if other := labels.other(agent.Label, location.Path); other != "" {
			location.KeptBecause = "Another LaunchAgent plist declares the same service label. Both configurations stay kept."
			if *retained+len(other) <= 1<<20 {
				agent.ConflictPath = other
				*retained += len(other)
			}
		} else if (agent.Match == "verified" || agent.Match == "verified-earlier") && !complete {
			location.KeptBecause = "Some LaunchAgent files could not be checked for the same service label. This configuration stays kept."
		} else {
			continue
		}
		location.Uncertain = true
		kept[location.Path] = true
		if agent.Match == "verified" {
			agent.Match = "recorded"
			if location.Relation == "launch-agent-reference" {
				agent.Match = "program-path"
			}
		}
	}
	return kept
}
