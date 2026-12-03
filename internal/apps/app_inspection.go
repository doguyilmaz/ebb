package apps

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

type InspectionOptions struct {
	Home                 string
	Links                volume.Firmlinks
	Threads              int
	SharedLaunchAgents   string
	SystemLaunchDaemons  string
	SystemBrowserLibrary string
	// ProtectionReason uses the person's settings as they stood at the start of this check.
	ProtectionReason func(context.Context, walk.InspectionLocation) (string, error)
}

func (o InspectionOptions) relatedRoots() relatedRoots {
	return relatedRoots{home: o.Home, sharedLaunchAgents: o.SharedLaunchAgents,
		systemLaunchDaemons: o.SystemLaunchDaemons, systemBrowserLibrary: o.SystemBrowserLibrary}
}

type InspectedLocation struct {
	RelatedLocation
	Role                string  `json:"role"`  // application | data
	State               string  `json:"state"` // measured | kept | unavailable
	Bytes               *uint64 `json:"bytes,omitempty"`
	Alloc               *uint64 `json:"alloc,omitempty"`
	Reason              string  `json:"reason,omitempty"`
	ObservationRevision string  `json:"observationRevision,omitempty"`
}

type InspectionSummary struct {
	ApplicationMissing bool                      `json:"applicationMissing,omitempty"` // historical identity; app is absent from checked known locations
	CatalogueRevision  string                    `json:"catalogueRevision,omitempty"`  // UI observation link; the private proof remains owned here
	Signature          *AppSignature             `json:"signature,omitempty"`
	Application        Bundle                    `json:"application"`
	Locations          []InspectedLocation       `json:"locations"`
	Complete           bool                      `json:"complete"` // all inspectable locations settled; kept paths may deliberately be unmeasured
	Issues             []CatalogueIssue          `json:"issues,omitempty"`
	Components         *EmbeddedComponents       `json:"components,omitempty"`
	SteamShortcut      *SteamShortcut            `json:"steamShortcut,omitempty"`
	OtherInstallations []RelatedApplicationMatch `json:"otherInstallations,omitempty"`
}

// Inspection retains private measured scopes. Report copies never expose the
// trees/provenance. An ordinary JSON value cannot become a planning context.
type Inspection struct {
	options InspectionOptions
	related RelatedCandidates
	report  InspectionSummary
	proofs  map[string]walk.InspectionLocation
	scopes  map[string]*tree.Tree // keyed by Links.Real(display target), never arbitrary descendants
	valid   bool
}

func InspectApplication(ctx context.Context, opt InspectionOptions, bundle Bundle, catalogue Catalogue, progress func(walk.Progress)) (*Inspection, error) {
	return inspectApplication(ctx, opt, bundle, catalogue, nil, progress)
}

func inspectApplication(ctx context.Context, opt InspectionOptions, bundle Bundle, catalogue Catalogue, selected map[string]bool, progress func(walk.Progress)) (*Inspection, error) {
	related, err := discoverRelated(ctx, opt.relatedRoots(), bundle, catalogue, nil)
	if err != nil {
		return nil, err
	}
	return inspectRelatedApplication(ctx, opt, bundle, related, selected, progress)
}

func InspectAbsentApplication(ctx context.Context, opt InspectionOptions, absent AbsentApplication, catalogue Catalogue, progress func(walk.Progress)) (*Inspection, error) {
	return inspectAbsentApplication(ctx, opt, absent, catalogue, nil, progress)
}

func inspectAbsentApplication(ctx context.Context, opt InspectionOptions, absent AbsentApplication, catalogue Catalogue, selected map[string]bool, progress func(walk.Progress)) (*Inspection, error) {
	related, err := discoverRelated(ctx, opt.relatedRoots(), absent.bundle, catalogue, &absent)
	if err != nil {
		return nil, err
	}
	return inspectRelatedApplication(ctx, opt, absent.bundle, related, selected, progress)
}

func inspectRelatedApplication(ctx context.Context, opt InspectionOptions, bundle Bundle, related RelatedCandidates, selected map[string]bool, progress func(walk.Progress)) (*Inspection, error) {
	signature := cloneAppSignature(related.signature)
	i := &Inspection{options: opt, related: related, report: InspectionSummary{CatalogueRevision: hex.EncodeToString(related.catalogue.digest[:]), Signature: &signature, Application: bundle, Locations: []InspectedLocation{}, ApplicationMissing: related.absent != nil, Complete: related.Complete, Issues: slices.Clone(related.Issues)}, proofs: map[string]walk.InspectionLocation{}, scopes: map[string]*tree.Tree{}}
	i.report.OtherInstallations = related.otherInstallations
	if related.absent == nil {
		i.report.Locations = append(i.report.Locations, InspectedLocation{RelatedLocation: RelatedLocation{Path: bundle.Path}, Role: "application"})
	}
	for _, location := range related.Locations {
		i.report.Locations = append(i.report.Locations, InspectedLocation{RelatedLocation: location, Role: "data"})
	}
	type group struct {
		paths   []string
		indexes []int
	}
	groups := map[string]*group{}
	var appProof walk.InspectionLocation
	for index := range i.report.Locations {
		location := &i.report.Locations[index]
		if location.Role == "data" && selected != nil && !selected[location.Path] {
			location.State = "kept"
			location.Reason = "Not included in this review."
			continue
		}
		if location.Role == "data" && (location.Shared || location.Uncertain || bundle.SystemProtected || bundle.Apple) {
			location.State = "kept"
			location.Reason = location.KeptBecause
			if bundle.SystemProtected {
				location.Reason = "System application data is kept."
			} else if bundle.Apple {
				// A com.apple identifier is not publisher/ownership proof. Keep
				// these data locations while permitting the downloaded bundle.
				location.Reason = "Apple-related data is kept. Review this location separately."
			}
			continue
		}
		original, err := walk.ReadInspectionLocation(ctx, location.Path)
		if err != nil {
			if ctx.Err() != nil {
				return nil, ctx.Err()
			}
			location.State = "unavailable"
			location.Reason = err.Error()
			i.report.Complete = false
			continue
		}
		real := opt.Links.Real(location.Path)
		mapped := original
		if real != location.Path {
			mapped, err = walk.ReadInspectionLocation(ctx, real)
			if err != nil || !mapped.SameObject(original) {
				if ctx.Err() != nil {
					return nil, ctx.Err()
				}
				location.State = "unavailable"
				location.Reason = "The displayed and physical locations could not be verified as the same object."
				i.report.Complete = false
				continue
			}
		}
		if location.Role == "application" {
			appProof = original
		} else if related.absent != nil && original.Contains(related.absent.parent) {
			location.State = "kept"
			location.Reason = "This folder contains the app's earlier parent location. Review its files separately."
			continue
		} else if related.absent == nil && !appProof.SameObject(appProof) {
			location.State = "kept"
			location.Reason = "The application location could not be verified. Review its data separately."
			continue
		} else if original.Contains(appProof) {
			location.State = "kept"
			location.Reason = "This folder contains the selected application path. Its files need a separate review."
			continue
		}
		i.proofs[location.Path] = original
		if real != location.Path {
			i.proofs[real] = mapped
		}
		if selected != nil && !selected[location.Path] {
			location.State = "kept"
			location.Reason = "Not included in this review."
			continue
		}
		if opt.ProtectionReason != nil {
			reason, err := opt.ProtectionReason(ctx, original)
			if err != nil {
				if ctx.Err() != nil {
					return nil, ctx.Err()
				}
				location.State = "unavailable"
				location.Reason = "The folder could not be checked against your protect list."
				i.report.Complete = false
				continue
			}
			if reason != "" {
				location.State = "kept"
				location.Reason = reason
				continue
			}
		}
		parent := filepath.Dir(real)
		if groups[parent] == nil {
			groups[parent] = &group{}
		}
		groups[parent].paths = append(groups[parent].paths, real)
		groups[parent].indexes = append(groups[parent].indexes, index)
	}
	roots := make([]string, 0, len(groups))
	for root := range groups {
		roots = append(roots, root)
	}
	slices.Sort(roots)
	for _, root := range roots {
		g := groups[root]
		// Each parent is resolved for I/O by Inspect, while its original paths
		// stay in the tree. Separate parents/devices never merge inode groups.
		res, err := walk.Inspect(ctx, walk.Options{Root: root, Threads: opt.Threads}, g.paths, 100*time.Millisecond, progress)
		if err != nil {
			return nil, err
		}
		for _, index := range g.indexes {
			location := &i.report.Locations[index]
			real := opt.Links.Real(location.Path)
			id, ok := res.Tree.Lookup(real)
			problem := slices.ContainsFunc(res.Problems, func(p walk.Problem) bool {
				return p.Path == real || strings.HasPrefix(p.Path, real+string(filepath.Separator))
			})
			if !ok || problem {
				location.State = "unavailable"
				location.Reason = "Some files could not be inspected. They are kept until a complete review."
				i.report.Complete = false
				continue
			}
			node := res.Tree.Node(id)
			boundary := tree.FlagDenied | tree.FlagPartial | tree.FlagMount | tree.FlagSyncRoot
			if node.Flags&boundary != 0 || res.Tree.FlagBelow(id, boundary) {
				location.State = "unavailable"
				location.Reason = "This location includes synced, mounted, offline or unreadable files and is kept."
				i.report.Complete = false
				continue
			}
			bytes, alloc := res.Tree.Reclaimable(id), node.Alloc
			location.Bytes, location.Alloc = &bytes, &alloc
			location.State = "measured"
			if location.Role == "application" {
				switch {
				case bundle.SystemProtected:
					location.Reason = "This application is protected by macOS and is kept."
				case bundle.RequiresAuthorization:
					location.Reason = "Move this application to the Trash in Finder to request authorization."
				}
			}
			if location.Reason == "" {
				location.ObservationRevision = i.proofs[location.Path].ObservationRevision()
			}
			i.scopes[real] = res.Tree
		}
	}
	if related.absent == nil && selected == nil {
		i.report.Components = observeEmbeddedComponents(ctx, bundle)
		i.report.SteamShortcut = observeSteamShortcut(ctx, bundle, related)
	}
	if err := related.Revalidate(ctx); err != nil {
		return nil, err
	}
	for _, proof := range i.proofs {
		if err := proof.Revalidate(ctx); err != nil {
			return nil, err
		}
	}
	i.valid = true
	return i, nil
}

func (i *Inspection) Summary() InspectionSummary {
	if i == nil {
		return InspectionSummary{Locations: []InspectedLocation{}}
	}
	report := i.report
	if report.Signature != nil {
		signature := cloneAppSignature(*report.Signature)
		report.Signature = &signature
	}
	report.Locations = slices.Clone(i.report.Locations)
	report.Issues = slices.Clone(i.report.Issues)
	report.OtherInstallations = slices.Clone(i.report.OtherInstallations)
	if report.Components != nil {
		components := *report.Components
		components.Items = slices.Clone(components.Items)
		components.Issues = slices.Clone(components.Issues)
		report.Components = &components
	}
	if report.SteamShortcut != nil {
		shortcut := *report.SteamShortcut
		report.SteamShortcut = &shortcut
	}
	for index := range report.Locations {
		location := &report.Locations[index]
		if location.NativeHost != nil {
			reference := *location.NativeHost
			location.NativeHost = &reference
		}
		if location.ContainerMetadata != nil {
			reference := *location.ContainerMetadata
			location.ContainerMetadata = &reference
		}
		if location.LaunchAgent != nil {
			reference := *location.LaunchAgent
			location.LaunchAgent = &reference
		}
		if location.OtherApplication != nil {
			match := *location.OtherApplication
			location.OtherApplication = &match
		}
		if location.Bytes != nil {
			value := *location.Bytes
			location.Bytes = &value
		}
		if location.Alloc != nil {
			value := *location.Alloc
			location.Alloc = &value
		}
	}
	return report
}

func (i *Inspection) Revalidate(ctx context.Context) error {
	if i == nil || !i.valid {
		return errors.New("application inspection did not come from an owned measurement")
	}
	if err := i.related.Revalidate(ctx); err != nil {
		return err
	}
	for _, proof := range i.proofs {
		if err := proof.Revalidate(ctx); err != nil {
			return err
		}
	}
	return nil
}

// Selection is exact membership, never a prefix grant. The caller must also
// Revalidate and run the current configuration/protection/approval guards.
func (i *Inspection) Selection(paths []string) (App, map[string]*tree.Tree, error) {
	return i.selection(paths, nil)
}

func (i *Inspection) selection(paths []string, proof *InspectionProof) (App, map[string]*tree.Tree, error) {
	if i == nil || !i.valid {
		return App{}, nil, errors.New("application inspection is unavailable")
	}
	b := i.report.Application
	a := App{Name: b.Name, BundleID: b.BundleID, Version: b.Version, Path: b.Path, Executable: b.Executable, Apple: b.Apple, RootOwned: b.RootOwned, RequiresAuthorization: b.RequiresAuthorization, Leftovers: []finding.Target{}}
	if b.SystemProtected {
		return App{}, nil, errors.New("macOS-protected applications and their data are kept")
	}
	a.liveRemovalAllowed = true
	a.absence = i.related.absent
	a.inspectedBundle = i.related.bundle
	if len(paths) == 0 || len(paths) > 513 {
		return App{}, nil, errors.New("choose measured application items to remove")
	}
	allowed := make(map[string]*InspectedLocation, len(i.report.Locations))
	for index := range i.report.Locations {
		location := &i.report.Locations[index]
		allowed[location.Path] = location
	}
	installedAgents := make(map[string]launchAgentProof, len(i.related.launchAgents))
	for _, proof := range i.related.launchAgents {
		installedAgents[proof.displayPath] = proof
	}
	scopes := map[string]*tree.Tree{}
	for _, path := range paths {
		location, ok := allowed[path]
		if !ok || location.State != "measured" || location.Bytes == nil || location.Shared || location.Uncertain || location.Reason != "" {
			return App{}, nil, fmt.Errorf("%s was not measured as an eligible application item", path)
		}
		real := i.options.Links.Real(path)
		if proof != nil {
			if _, recorded := proof.measurements[path]; !recorded {
				proof.measurements[path] = inspectionMeasurement{*location.Bytes, *location.Alloc}
				proof.proofs = append(proof.proofs, i.proofs[path])
				if real != path {
					proof.proofs = append(proof.proofs, i.proofs[real])
				}
			}
		}
		if scopes[real] != nil {
			continue
		}
		scope := i.scopes[real]
		if scope == nil {
			return App{}, nil, errors.New("measured application scope is unavailable")
		}
		scopes[real] = scope
		if location.Role == "application" {
			a.Bytes, a.Alloc = *location.Bytes, *location.Alloc
		} else {
			a.Leftovers = append(a.Leftovers, finding.Target{Path: path, Bytes: *location.Bytes, Alloc: *location.Alloc})
			a.LeftoverBytes += *location.Bytes
			if proof, ok := installedAgents[path]; ok {
				if a.installedLaunchAgents == nil {
					a.installedLaunchAgents = make(map[string]launchAgentProof)
				}
				a.installedLaunchAgents[path] = proof
			}
			if proof, ok := i.related.historicalLaunchAgents[path]; ok {
				if a.historicalLaunchAgents == nil {
					a.historicalLaunchAgents = make(map[string]historicalLaunchAgent)
				}
				a.historicalLaunchAgents[path] = proof
			}
		}
	}
	return a, scopes, nil
}

func (i *Inspection) RetainedBytes() uint64 {
	if i == nil {
		return 0
	}
	// The fixed charge covers candidate/catalogue recipes, metadata text,
	// report arrays/maps and issues, conservatively above their configured caps.
	bytes := uint64(4 << 20)
	if i.related.absent != nil {
		bytes += i.related.absent.RetainedBytes()
	}
	for _, proof := range i.related.nativeHosts {
		bytes += proof.manifest.RetainedBytes() + proof.program.RetainedBytes() + 128
	}
	for _, proof := range i.related.containers {
		bytes += proof.container.RetainedBytes() + proof.metadata.RetainedBytes() + 128
	}
	for _, proof := range i.related.launchAgents {
		bytes += proof.retainedBytes()
	}
	for _, proof := range i.related.historicalLaunchAgents {
		bytes += proof.configuration.RetainedBytes() + 128
	}
	seen := map[*tree.Tree]bool{}
	for _, scope := range i.scopes {
		if !seen[scope] {
			bytes += scope.RetainedBytes()
			seen[scope] = true
		}
	}
	for _, location := range i.report.Locations {
		bytes += uint64(512 + len(location.Path) + len(location.Reason) + len(location.ObservationRevision) + location.OtherApplication.textBytes())
	}
	if components := i.report.Components; components != nil {
		for _, item := range components.Items {
			bytes += uint64(128 + len(item.Name) + len(item.BundleID) + len(item.Path) + len(item.Kind) + len(item.ParentPath))
		}
		for _, issue := range components.Issues {
			bytes += uint64(64 + len(issue.Path) + len(issue.Message))
		}
	}
	for _, proof := range i.proofs {
		bytes += proof.RetainedBytes() + 128
	}
	return bytes
}
