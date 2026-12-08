package clean

import (
	"cmp"
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"syscall"
	"time"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

const planLifetime = 10 * time.Minute

type Item struct {
	Path                       string             `json:"path"`
	Title                      string             `json:"title,omitempty"`
	Dev                        int64              `json:"-"`
	Ino                        uint64             `json:"-"`
	Bytes                      uint64             `json:"bytes"`
	Safety                     finding.Safety     `json:"safety"`
	Action                     finding.Action     `json:"action"`
	Command                    []string           `json:"command,omitempty"`
	FindingID                  string             `json:"findingId,omitempty"`
	Warnings                   []string           `json:"warnings,omitempty"`
	Blocked                    string             `json:"blocked,omitempty"`
	AppContext                 *AppReviewContext  `json:"appContext,omitempty"`
	DuplicateKeeperPath        string             `json:"duplicateKeeperPath,omitempty"` // Presentation derived from private proof.
	TrashContents              []TrashReviewEntry `json:"trashContents,omitempty"`
	TrashSizeScoped            bool               `json:"trashSizeScoped,omitempty"`
	scanPath                   bool
	duplicate                  *duplicateProof
	folderDuplicate            *dupes.FolderSelection
	fileVersion                *dupes.FileStamp
	trashReview                *trashReview
	application                *appProcessProof
	installedLaunchAgentCheck  func(context.Context) (bool, error)
	historicalLaunchAgentCheck func(context.Context) error
}

type Plan struct {
	ID            string    `json:"id"`
	Created       time.Time `json:"created"`
	Expires       time.Time `json:"expires"`
	Source        string    `json:"source"`
	Items         []Item    `json:"items"`
	Bytes         uint64    `json:"bytes"`
	NeedsApproval bool      `json:"needsApproval"`
	Approved      bool      `json:"approved"`
	// DuplicateKeepPaths comes from the same verified groups as Items.
	DuplicateKeepPaths  []string          `json:"duplicateKeepPaths,omitempty"`
	DuplicateResultTime *time.Time        `json:"duplicateResultTime,omitempty"`
	AppReview           *AppReviewScope   `json:"appReview,omitempty"`
	ScanLocation        *PlanScanLocation `json:"scanLocation,omitempty"`
	FolderLocation      string            `json:"folderLocation,omitempty"` // Display only. Execution verifies the private folder proof.
}

// PlanScanLocation describes the bound scan for display. Execution verifies the
// engine's private source record independently of this response field.
type PlanScanLocation struct {
	Path     string `json:"path"`
	Identity string `json:"identity"`
}

// ReleaseAppInspectionProofs releases the private app and service checks
// without changing an item slice already handed to a reader.
func (p *Plan) ReleaseAppInspectionProofs() {
	p.Items = slices.Clone(p.Items)
	for i := range p.Items {
		p.Items[i].application = nil
		p.Items[i].installedLaunchAgentCheck = nil
		p.Items[i].historicalLaunchAgentCheck = nil
	}
}

type Request struct {
	FindingIDs    []string            `json:"findingIds,omitempty"`
	FindingScanID string              `json:"findingScanId,omitempty"` // scan that supplied the displayed findings
	Paths         []string            `json:"paths,omitempty"`
	PathScanID    string              `json:"pathScanId,omitempty"` // scan displayed when these paths were selected
	Preset        string              `json:"preset,omitempty"`
	App           string              `json:"app,omitempty"`
	AppPaths      *[]string           `json:"appPaths,omitempty"`      // nil selects the full app; an explicit list selects exact app-owned items
	AppInspection string              `json:"appInspection,omitempty"` // private completed inspection identity; resolved by the facade
	FolderSearch  string              `json:"folderSearch,omitempty"`  // live independent duplicate result; requires Duplicates and facade resolution
	Source        string              `json:"source,omitempty"`
	Duplicates    *DuplicateSelection `json:"duplicates,omitempty"`
}

var ErrEmptyPlan = errors.New("nothing to clean: pick findings, a preset or paths")

type Planner struct {
	Env             sys.Env
	Tree            *tree.Tree            // optional: sizes for arbitrary paths
	InspectionTrees map[string]*tree.Tree // nonnil restricts evidence to these exact physical target keys
	Links           volume.Firmlinks
	Findings        []finding.Finding
	Apps            []apps.App // for uninstall requests
	Rules           *rules.Set
	Protect         []string
	Roots           []string
	AutoExecute     string // "regenerable" (default); any other value ("never") always asks
	DuplicateResult *dupes.Result
}

func newID() string {
	b := make([]byte, 6)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

// Plan resolves a request to items with an action each, checks every item
// against the disk and the guard, and decides whether it needs approval.
func (p *Planner) Plan(req Request) (*Plan, error) {
	return p.PlanContext(context.Background(), req)
}

func (p *Planner) PlanContext(ctx context.Context, req Request) (*Plan, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	if req.AppInspection != "" || req.FolderSearch != "" {
		return nil, errors.New("private inspection identity must be resolved by its owner before planning")
	}
	if req.AppPaths != nil && req.App == "" {
		return nil, errors.New("appPaths requires an application identity")
	}
	var items []Item
	var duplicateKeepPaths []string
	if req.Duplicates != nil {
		if len(req.Paths) > 0 || len(req.FindingIDs) > 0 || req.Preset != "" || req.App != "" || req.AppPaths != nil {
			return nil, errors.New("duplicate removal cannot be combined with other cleanup selections")
		}
		var err error
		items, duplicateKeepPaths, err = p.duplicateItems(ctx, *req.Duplicates)
		if err != nil {
			return nil, err
		}
	}
	byID := map[string]finding.Finding{}
	for _, f := range p.Findings {
		byID[f.ID] = f
	}
	for _, id := range req.FindingIDs {
		f, ok := byID[id]
		if !ok {
			return nil, fmt.Errorf("unknown finding %q (rescan if the report changed)", id)
		}
		items = append(items, p.findingItems(f)...)
	}
	if req.Preset != "" {
		pr, ok := p.preset(req.Preset)
		if !ok {
			return nil, fmt.Errorf("unknown preset %q", req.Preset)
		}
		for _, f := range p.Findings {
			if PresetMatches(pr, f) {
				items = append(items, p.findingItems(f)...)
			}
		}
	}
	for _, path := range req.Paths {
		item := p.pathItem(path)
		item.scanPath = true
		items = append(items, item)
	}
	if req.App != "" {
		its, err := p.appItems(req.App, req.AppPaths)
		if err != nil {
			return nil, err
		}
		items = append(items, its...)
	}
	plan, err := p.planItems(ctx, items, req.Source)
	if err == nil {
		plan.DuplicateKeepPaths = duplicateKeepPaths
		if req.Duplicates != nil {
			resultTime := p.DuplicateResult.Time
			plan.DuplicateResultTime = &resultTime
		}
	}
	return plan, err
}

func (p *Planner) planItems(ctx context.Context, items []Item, source string) (*Plan, error) {
	items = outermost(items)
	// Emptying a Trash goes first, so what this plan moves to the Trash stays
	// there and can still be put back.
	var first, services, rest, bundles []Item
	for _, it := range items {
		if it.Action.Kind == "empty-trash" {
			first = append(first, it)
		} else if it.installedLaunchAgentCheck != nil {
			// Resolve the requested helper stops before moving app data.
			services = append(services, it)
		} else if it.application != nil && it.Path == it.application.path {
			// Keep the bundle available for identity/running checks while its
			// selected data is processed. The bundle itself goes last.
			bundles = append(bundles, it)
		} else {
			rest = append(rest, it)
		}
	}
	items = append(first, services...)
	items = append(items, rest...)
	items = append(items, bundles...)
	if len(items) == 0 {
		return nil, ErrEmptyPlan
	}
	now := p.Env.Now()
	// A value ebb does not know (a typo, "Never") asks, as "never" does.
	plan := &Plan{ID: newID(), Created: now, Expires: now.Add(planLifetime), Source: source, NeedsApproval: p.AutoExecute != "regenerable"}
	processSnapshot := &appProcessSnapshot{}
	for i := range items {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		p.check(ctx, &items[i], processSnapshot)
		if proof := items[i].duplicate; proof != nil {
			items[i].DuplicateKeeperPath = proof.keepPath
		}
	}
	if err := p.sizeSmallItems(ctx, items); err != nil {
		return nil, err
	}
	for i := range items {
		it := items[i]
		if it.Blocked == "" && it.Action.Kind != "manual" {
			plan.Bytes += it.Bytes
			if it.Safety.Rank() > finding.Regenerable.Rank() || it.Action.Kind == "empty-trash" {
				plan.NeedsApproval = true
			}
		}
	}
	plan.Items = items
	return plan, nil
}

// PresetMatches reports whether a preset covers a finding.
func PresetMatches(pr rules.Preset, f finding.Finding) bool {
	return f.Actionable() && (slices.Contains(pr.Categories, f.Category) || slices.Contains(pr.Rules, f.RuleID)) &&
		f.Safety.Rank() <= pr.MaxSafety.Rank()
}

func (p *Planner) preset(id string) (rules.Preset, bool) {
	if p.Rules == nil {
		return rules.Preset{}, false
	}
	return p.Rules.Preset(id)
}

func (p *Planner) findingItems(f finding.Finding) []Item {
	if len(f.Actions) == 0 {
		return nil
	}
	var out []Item
	for _, t := range f.Targets {
		it := Item{Path: t.Path, Title: f.Title, Bytes: t.Bytes, Safety: f.Safety, Action: f.Actions[0], Command: t.Command, FindingID: f.ID}
		switch f.Safety {
		case finding.System:
			hint := it.Action.Hint
			if hint == "" {
				hint = "remove it with the tool that owns it"
			}
			it.Action = finding.Action{Kind: "manual", Hint: hint}
		case finding.UserData:
			it.Action = finding.Action{Kind: "trash", Quit: it.Action.Quit}
			it.Warnings = append(it.Warnings, "This is your own data; it goes to the Trash so you can still restore it.")
		}
		if it.Action.Kind == "command" && len(it.Command) == 0 {
			it.Command = it.Action.Argv
		}
		out = append(out, it)
	}
	return out
}

// pathItem is a folder or file the person picked in the explorer. Unless a
// finding says more about it, it is treated with caution and trashed.
func (p *Planner) pathItem(path string) Item {
	for _, f := range p.Findings {
		for _, t := range f.Targets {
			if t.Path == path && len(f.Actions) > 0 {
				items := p.findingItems(finding.Finding{ID: f.ID, Title: f.Title, Safety: f.Safety, Actions: f.Actions, Targets: []finding.Target{t}})
				return items[0]
			}
		}
	}
	it := Item{Path: path, Title: path[strings.LastIndex(path, "/")+1:], Safety: finding.Caution, Action: finding.Action{Kind: "trash"}}
	for _, f := range p.Findings {
		if f.Safety == finding.UserData && slices.ContainsFunc(f.Targets, func(t finding.Target) bool { return within(path, t.Path) }) {
			it.Safety = finding.UserData
			it.Warnings = append(it.Warnings, "This is your own data; it goes to the Trash so you can still restore it.")
		}
	}
	if p.Tree != nil {
		if id, ok := p.Tree.Lookup(p.Links.Real(path)); ok {
			it.Bytes = p.Tree.Reclaimable(id)
		}
	}
	return it
}

// appItems prepares reviewed Trash for the bundle and its private data.
func (p *Planner) appItems(name string, selected *[]string) ([]Item, error) {
	matches := func(a apps.App) bool {
		return a.Path == name || strings.EqualFold(a.BundleID, name) || strings.EqualFold(a.Name, name)
	}
	i := slices.IndexFunc(p.Apps, matches)
	if i < 0 {
		return nil, fmt.Errorf("no app %q in the scan (see ebb apps)", name)
	}
	if slices.ContainsFunc(p.Apps[i+1:], matches) {
		return nil, fmt.Errorf("more than one app matches %q: select its exact application path", name)
	}
	a := p.Apps[i]
	if a.RemovalProtected() {
		return nil, fmt.Errorf("%s comes with macOS or from Apple: ebb does not uninstall it", a.Name)
	}
	var proof *appProcessProof
	var quit []string
	absence := a.AbsentApplication()
	if absence != nil {
		if selected == nil {
			return nil, errors.New("leftover app data needs an explicit measured selection")
		}
		proof = &appProcessProof{path: a.Path, name: a.Name, absence: absence}
	} else if p.Env.OS() == "darwin" {
		var err error
		proof, err = readAppProcessProof(a.Path, a.Name)
		if err != nil {
			return nil, err
		}
	} else if a.Executable != "" {
		// Keep the established portable CLI behavior where the native
		// macOS process-identity reader is unavailable.
		quit = []string{a.Executable}
	}
	bundle := Item{Path: a.Path, Title: a.Name, Bytes: a.Bytes, Safety: finding.Caution, Action: finding.Action{Kind: "trash", Quit: quit}, application: proof}
	if a.RootOwned && !apps.CanTrashBundle(a.Path) {
		bundle.Action = finding.Action{Kind: "manual", Hint: "macOS requires authorization to remove this bundle. Move it to the Trash in Finder, which can request the required permission."}
	}
	items := []Item{}
	if absence == nil {
		items = append(items, bundle)
	}
	for _, t := range a.Leftovers {
		it := Item{Path: t.Path, Title: a.Name + " data", Bytes: t.Bytes, Safety: finding.Caution, Action: finding.Action{Kind: "trash", Quit: quit}, application: proof}
		if slices.Contains(a.SharedPaths, t.Path) {
			it.Action = finding.Action{Kind: "manual", Hint: "This data may be shared with another app or extension. It is kept when uninstalling this app."}
		}
		if it.Action.Kind != "manual" && filepath.Base(filepath.Dir(t.Path)) == "LaunchAgents" {
			if absence != nil {
				it.historicalLaunchAgentCheck = a.HistoricalLaunchAgentCheck(t.Path)
				if it.historicalLaunchAgentCheck == nil {
					return nil, errors.New("a leftover LaunchAgent needs an exact registration check")
				}
				it.Title = a.Name + " background helper"
				it.Warnings = append(it.Warnings, "This file moves to Trash only if the service is still unregistered.")
			} else {
				it.Title = a.Name + " background helper"
				it.installedLaunchAgentCheck = a.InstalledLaunchAgentCheck(t.Path, p.Env)
				if it.installedLaunchAgentCheck == nil {
					it.Action = finding.Action{Kind: "manual", Hint: "Inspect this app in Apps to review its background helper before moving the configuration to Trash."}
				} else {
					it.Action.Unload = true
					it.Warnings = append(it.Warnings, "Stops the matching service if registered. Undo restores only the file.")
				}
			}
		}
		items = append(items, it)
	}
	if selected != nil {
		allowed := map[string]Item{}
		for _, it := range items {
			allowed[it.Path] = it
		}
		items = nil
		for _, path := range *selected {
			it, ok := allowed[path]
			if !ok {
				return nil, fmt.Errorf("%s is not a related item of %s", path, a.Name)
			}
			items = append(items, it)
		}
	}
	return items, nil
}

// OwnDirs are ebb's config and state: never cleaned, or every protection would go with them.
func OwnDirs(env sys.Env) []string { return []string{sys.ConfigDir(env), sys.StateDir(env)} }

// scanned refuses what the last scan does not vouch for: a path it never saw
// (or spelled another way), a mounted disk or a folder holding one, and
// anything in a cloud-synced folder, where a deletion reaches every device.
func (p *Planner) scanned(real string) string {
	t := p.Tree
	if p.InspectionTrees != nil {
		t = p.InspectionTrees[real]
		if t == nil {
			return "not in this application inspection"
		}
	}
	if t == nil {
		return ""
	}
	id, ok := t.Lookup(real)
	small := false
	if !ok {
		// Files under 1 MiB are counted in their folder, not listed: the folder vouches for them.
		parent, pok := t.Lookup(filepath.Dir(real))
		if !pok || t.Node(parent).Kind != tree.KindDir || t.Node(parent).Flags&(tree.FlagDenied|tree.FlagMount|tree.FlagPartial) != 0 || !smallFile(real) {
			return "not in the last scan: scan again first"
		}
		id, small = parent, true
	}
	switch {
	case t.Node(id).Flags&tree.FlagPartial != 0:
		return "only part of this folder was inspected: inspect the full location first"
	case t.FlagAbove(id, tree.FlagSyncRoot):
		return "inside a cloud-synced folder: deleting here deletes it on every device"
	case t.Node(id).Flags&tree.FlagMount != 0:
		return "a mounted disk"
	case t.Node(id).Flags&tree.FlagDenied != 0:
		return "this folder could not be read completely: restore access and scan again"
	case !small && t.FlagBelow(id, tree.FlagMount|tree.FlagSyncRoot|tree.FlagPartial|tree.FlagDenied):
		if t.FlagBelow(id, tree.FlagSyncRoot) {
			return "contains a cloud-synced folder: deleting here deletes it on every device"
		}
		if t.FlagBelow(id, tree.FlagMount) {
			return "holds a mounted disk"
		}
		return "contains files or folders that were not fully inspected: inspect them before removal"
	}
	return ""
}

func smallFile(path string) bool {
	fi, err := os.Lstat(path)
	if err != nil || !fi.Mode().IsRegular() {
		return false
	}
	st, ok := fi.Sys().(*syscall.Stat_t)
	return ok && st.Blocks*512 < 1<<20
}

// outermost drops items inside another item and duplicates. In plain byte
// order "b-c" sorts between "b" and "b/x"; with "/" before every other byte
// whatever lies inside a folder follows it directly, so comparing with the
// item kept last is enough.
func outermost(items []Item) []Item {
	slices.SortStableFunc(items, func(a, b Item) int { return comparePaths(a.Path, b.Path) })
	var out []Item
	for _, it := range items {
		if len(out) > 0 && within(it.Path, out[len(out)-1].Path) {
			if it.scanPath && it.Path == out[len(out)-1].Path {
				out[len(out)-1].scanPath = true
			}
			continue
		}
		out = append(out, it)
	}
	return out
}

// comparePaths orders paths byte by byte, "/" first.
func comparePaths(a, b string) int {
	for i := 0; i < len(a) && i < len(b); i++ {
		x, y := a[i], b[i]
		switch {
		case x == y:
			continue
		case x == '/':
			return -1
		case y == '/':
			return 1
		}
		return cmp.Compare(x, y)
	}
	return cmp.Compare(len(a), len(b))
}

// check fills Dev/Ino and Blocked from the disk, the guard and running apps.
func (p *Planner) check(ctx context.Context, it *Item, snapshot *appProcessSnapshot) {
	if it.Action.Kind == "manual" {
		return
	}
	if it.Action.Unload && it.installedLaunchAgentCheck == nil {
		it.Blocked = "this service needs a verified application inspection"
		return
	}
	if it.Action.Kind == "command" {
		bin := it.Action.Requires
		if bin == "" && len(it.Command) > 0 {
			bin = it.Command[0]
		}
		if _, err := p.Env.LookPath(bin); err != nil {
			if it.Action.Fallback == "" {
				it.Blocked = fmt.Sprintf("ebb could not find %s, so this folder was left alone. Run \"%s\" yourself or remove the folder in Browse.", bin, strings.Join(it.Command, " "))
				return
			}
			it.Warnings = append(it.Warnings, fmt.Sprintf("ebb could not find %s, so it will %s the folder instead", bin, it.Action.Fallback))
			it.Action.Kind, it.Command = it.Action.Fallback, nil
		}
	}
	real := p.Links.Real(it.Path)
	if it.Action.Kind == "delete" && isDeleteStagePath(real) {
		if !isDeleteRemainder(real) {
			it.Blocked = stagedDeleteExplanation
			return
		}
		it.Action = finding.Action{Kind: "trash"}
		it.Warnings = append(it.Warnings, remainderTrashNote)
	}
	fi, err := os.Lstat(real)
	if err != nil {
		it.Blocked = LocationReadReason(err)
		return
	}
	if it.scanPath && p.Tree != nil {
		if id, ok := p.Tree.Lookup(real); ok {
			node := p.Tree.Node(id)
			kind := tree.KindOther
			switch {
			case fi.IsDir():
				kind = tree.KindDir
			case fi.Mode().IsRegular():
				kind = tree.KindFile
			case fi.Mode()&os.ModeSymlink != 0:
				kind = tree.KindLink
			}
			if !node.Kind.MatchesListing(node.OwnMtime, kind, fi.ModTime().Unix()) {
				it.Blocked = "this item changed since the scan: scan again before including it in cleanup"
				return
			}
		}
	}
	if st, ok := fi.Sys().(*syscall.Stat_t); ok {
		it.Dev, it.Ino = int64(st.Dev), st.Ino
	}
	if version, ok := dupes.StampOf(fi); ok {
		it.fileVersion = &version
	}
	if it.duplicate != nil && !it.duplicate.target.Matches(fi) {
		it.Blocked = "changed since the duplicate search; search again before removal"
		return
	}
	g := Guard{Home: p.Env.Home(), Roots: p.Roots, Protect: p.Protect, Keep: OwnDirs(p.Env)}
	if it.Action.Kind != "empty-trash" {
		if err := g.CheckContext(ctx, it.Path); err != nil {
			it.Blocked = err.Error()
			return
		}
	}
	if why := p.scanned(real); why != "" {
		it.Blocked = why
		return
	}
	if it.Action.Unowned && it.Action.Kind == "delete" {
		if resolved, err := filepath.EvalSymlinks(real); err == nil {
			if why := unownedRefusal(ctx, p.Env, p.Links, resolved, fi, &snapshot.open); why != "" {
				it.Blocked = why
				return
			}
		}
	}
	if it.Action.Kind == "empty-trash" {
		review, contents, err := prepareTrashReview(ctx, it.Path, real, fi, g)
		if err != nil {
			it.Blocked = "The Trash contents could not be checked. Prepare a new review."
			return
		}
		if review.topLevel == 0 {
			it.Blocked = "This Trash is already empty."
			return
		}
		it.trashReview = &review
		it.TrashContents = contents
		if len(review.kept) == len(contents) {
			it.Blocked = "All checked items in this Trash will stay in place."
			it.Bytes = 0
		} else if len(review.kept) > 0 {
			it.Bytes, it.TrashSizeScoped = p.reviewedTrashSize(ctx, real, fi, contents)
			if !it.TrashSizeScoped {
				it.Warnings = append(it.Warnings, "The size of the items selected for permanent deletion could not be estimated.")
			}
		}
		notice := "1 existing Trash item was checked, including its contents if it is a folder."
		if review.topLevel != 1 {
			notice = fmt.Sprintf("%d existing Trash items were checked, including their folder contents.", review.topLevel)
		}
		it.Warnings = append(it.Warnings, notice)
	}
	for _, name := range it.Action.Quit {
		if running(p.Env, name) {
			it.Blocked = "Quit " + name + " first"
			return
		}
	}
	if it.application != nil {
		if err := it.application.check(ctx, p.Env, snapshot); err != nil {
			it.Blocked = err.Error()
		}
	}
}

func running(env sys.Env, name string) bool {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	args := []string{"-x", "--", name}
	// Process names are cut at 16 characters; longer ones are matched by command line.
	if len(name) > 15 {
		args = []string{"-f", "/" + regexp.QuoteMeta(name) + "( |$)"}
	}
	out, err := env.Run(ctx, "", "pgrep", args...)
	return err == nil && len(strings.TrimSpace(string(out))) > 0
}
