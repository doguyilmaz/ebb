package app

import (
	"bytes"
	"cmp"
	"context"
	"errors"
	"fmt"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/doguyilmaz/ebb/internal/api"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
	"github.com/doguyilmaz/ebb/internal/walk"
)

var (
	ErrOutsideRoot      = errors.New("path is outside the scanned folder")
	ErrNotInScan        = errors.New("path is not in the last scan")
	ErrBadChoosePurpose = errors.New("unknown folder chooser purpose")
)

func within(p, root string) bool {
	return p == root || strings.HasPrefix(p, strings.TrimSuffix(root, "/")+"/")
}

// Resolve checks a path from a client (display or real form) against the last
// scan and returns its node. Anything not absolute, carrying a NUL or lying
// outside the scanned root is refused before the tree is consulted.
func (a *App) Resolve(path string) (*ScanResult, tree.ID, error) {
	return a.resolve(context.Background(), path)
}

func (a *App) resolve(ctx context.Context, path string) (*ScanResult, tree.ID, error) {
	last, err := a.last(ctx)
	if err != nil {
		return nil, 0, err
	}
	if path == "" {
		return last, last.Tree.Root(), nil
	}
	real, err := a.scannedPath(last.Tree.RootPath(), path)
	if err != nil {
		return nil, 0, err
	}
	id, ok := last.Tree.Lookup(real)
	if !ok {
		return nil, 0, ErrNotInScan
	}
	return last, id, nil
}

func kindName(k tree.Kind) string {
	return [...]string{"dir", "file", "link", "other", "small"}[k]
}

func (a *App) item(r *ScanResult, id tree.ID, notes map[string]string) api.Item {
	return r.itemAtPath(id, a.Links.Display(r.Tree.Path(id)), notes)
}

func (r *ScanResult) itemAtPath(id tree.ID, path string, notes map[string]string) api.Item {
	t := r.Tree
	n := t.Node(id)
	var note string
	if len(notes) > 0 {
		note = notes["path:"+path]
	}
	return api.Item{Path: path, Name: n.Name, Kind: kindName(n.Kind), Alloc: n.Alloc, Bytes: t.Reclaimable(id), Files: n.Files, Modified: n.MaxMtime,
		Note: note}
}

func (a *App) Slice(path string, depth int, minShare float64, maxNodes int) (api.SliceResponse, error) {
	r, id, err := a.Resolve(path)
	if err != nil {
		return api.SliceResponse{}, err
	}
	display := a.Links.Display(r.Tree.Path(id))
	root := r.Tree.Slice(id, depth, minShare, maxNodes)
	a.browseProtection().slice(root, display, r.Tree, r.Tree.FlagAbove(id, tree.FlagSyncRoot))
	return api.SliceResponse{Path: display, Root: root}, nil
}

var ageBuckets = []api.AgeBucket{{Label: "Past week", Days: 7}, {Label: "Past month", Days: 30}, {Label: "Past 3 months", Days: 91},
	{Label: "Past year", Days: 365}, {Label: "1–2 years", Days: 730}, {Label: "Older"}}

// Ages splits a folder's bytes by how long before the scan they last changed.
func (a *App) Ages(path string) (api.AgesResponse, error) {
	r, id, err := a.Resolve(path)
	if err != nil {
		return api.AgesResponse{}, err
	}
	const day = 86400
	cuts := make([]int64, 0, len(ageBuckets)-1)
	for _, b := range ageBuckets[:len(ageBuckets)-1] {
		cuts = append(cuts, int64(b.Days)*day)
	}
	got := r.Tree.Ages(id, r.Meta.Time.Unix(), cuts)
	out := api.AgesResponse{Path: a.Links.Display(r.Tree.Path(id)), Buckets: slices.Clone(ageBuckets)}
	for i := range out.Buckets {
		out.Buckets[i].Bytes = got[i]
	}
	return out, nil
}

// Explain gathers what ebb knows about one path for people and agents alike.
func (a *App) Explain(path string) (api.Explain, error) {
	return a.ExplainContext(context.Background(), path)
}

func (a *App) ExplainContext(ctx context.Context, path string) (api.Explain, error) {
	r, id, err := a.resolve(ctx, path)
	var item api.Item
	protection := a.browseProtection()
	stored := err == nil
	if errors.Is(err, ErrNotInScan) {
		r, item, err = a.smallItem(ctx, path, protection)
	}
	if err != nil {
		return api.Explain{}, err
	}
	notes := a.Notes()
	findings := a.findings(r)
	if stored {
		item = protection.item(a.item(r, id, notes), r.Tree, id)
		item.Findings = pathFindingIDs(item.Path, findings)
		if walk.ObserveOnlineOnly(ctx, r.Tree.Path(id)) {
			item.OnlineOnly = true
			item.Bytes = 0
		}
	} else {
		item.Note = notes["path:"+item.Path]
	}
	out := api.Explain{Item: item, Findings: []api.FindingView{}, Biggest: []api.Item{}}
	findingPolicy := findingProtection{policy: protection, tree: r.Tree, links: a.Links}
	display := out.Item.Path
	ig := a.ignores()
	for _, f := range findings {
		if slices.ContainsFunc(f.Targets, func(tg finding.Target) bool { return within(tg.Path, display) || within(display, tg.Path) }) {
			f.UserNote = notes["finding:"+f.ID]
			out.Findings = append(out.Findings, findingPolicy.project(api.FindingView{Finding: f, Ignored: ignored(ig, f)}))
		}
	}
	var kids []tree.ID
	if stored && !item.OnlineOnly {
		kids = r.Tree.FirstChildren(id, 10)
	}
	for _, c := range kids {
		out.Biggest = append(out.Biggest, protection.item(a.item(r, c, notes), r.Tree, c))
	}
	if err := attachItemFindings(ctx, out.Biggest, findings); err != nil {
		return api.Explain{}, err
	}
	return out, nil
}

// Files lists the largest stored files under path, optionally only those
// untouched for olderThanDays before the scan.
func (a *App) Files(path string, minSize uint64, olderThanDays, limit int) (api.FilesResponse, error) {
	return a.FilesContext(context.Background(), path, minSize, olderThanDays, limit)
}

func (a *App) FilesContext(ctx context.Context, path string, minSize uint64, olderThanDays, limit int) (api.FilesResponse, error) {
	return a.FilesByKind(ctx, path, minSize, olderThanDays, limit, "")
}

var ErrFileKind = errors.New("unknown file kind")

func (a *App) FilesByKind(ctx context.Context, path string, minSize uint64, olderThanDays, limit int, kind string) (api.FilesResponse, error) {
	var match func([]byte) bool
	if kind != "" {
		var suffixes string
		switch kind {
		case "archives":
			suffixes = "zip 7z rar tar gz bz2 xz zst tgz tbz tbz2 txz lz4 cpio"
		case "installers":
			suffixes = "dmg pkg mpkg iso xip"
		case "photos":
			suffixes = "jpg jpeg png heic heif avif webp gif tiff tif dng cr2 cr3 nef arw raf orf rw2"
		case "videos":
			suffixes = "mov mp4 m4v mkv avi webm mpg mpeg mts m2ts wmv flv"
		case "pdf":
			suffixes = "pdf"
		default:
			return api.FilesResponse{}, ErrFileKind
		}
		extensions := make(map[string]bool)
		for _, ext := range strings.Fields(suffixes) {
			extensions[ext] = true
		}
		match = func(name []byte) bool {
			i := bytes.LastIndexByte(name, '.')
			return i > 0 && len(name)-i <= 6 && extensions[strings.ToLower(string(name[i+1:]))]
		}
	}

	r, id, err := a.resolve(ctx, path)
	if err != nil {
		return api.FilesResponse{}, err
	}
	cutoff := r.Meta.Time.Add(-time.Duration(olderThanDays) * 24 * time.Hour).Unix()
	var keepAge func(int64) bool
	if olderThanDays > 0 {
		keepAge = func(mtime int64) bool { return mtime < cutoff }
	}
	ids, err := r.Tree.TopFilesMatching(ctx, id, limit, minSize, keepAge, match)
	if err != nil {
		return api.FilesResponse{}, err
	}
	notes := a.Notes()
	out := api.FilesResponse{Path: a.Links.Display(r.Tree.Path(id)), Items: make([]api.Item, 0, len(ids))}
	protection := a.browseProtection().forDirectory(out.Path)
	for _, f := range ids {
		if err := ctx.Err(); err != nil {
			return api.FilesResponse{}, err
		}
		out.Items = append(out.Items, protection.item(a.item(r, f, notes), r.Tree, f))
	}
	if err := attachItemFindings(ctx, out.Items, a.findings(r)); err != nil {
		return api.FilesResponse{}, err
	}
	return out, nil
}

// Status is what the UI and agents see first: version, scan state, the last scan and what changed since.
func (a *App) Status(version string) api.Status {
	st := api.Status{Version: version, DefaultRoot: a.Links.Display(a.DefaultRoot()),
		FullDiskAccess: volume.HasFullDiskAccess(a.Env.Home()), Access: access(a.Env), Sandboxed: sys.Sandboxed(a.Env), Changes: a.Changes(), AskAvailable: a.AskAvailable()}
	_, _ = a.Last()
	a.mu.Lock()
	defer a.mu.Unlock()
	st.Scan = a.scanStateLocked()
	if a.cur != nil {
		m := a.cur.Meta
		st.Last = &m
	}
	return st
}

// Children lists a folder's stored children and, when asked, the small files
// folded into it, read live from disk because the scan does not keep them.
func (a *App) Children(path string, limit int, small bool) (api.ChildrenResponse, error) {
	return a.ChildrenContext(context.Background(), path, limit, small)
}

func (a *App) ChildrenContext(ctx context.Context, path string, limit int, small bool) (api.ChildrenResponse, error) {
	r, id, err := a.resolve(ctx, path)
	if err != nil {
		return api.ChildrenResponse{}, err
	}
	t := r.Tree
	notes := a.Notes()
	limit = max(0, limit)
	live := small && t.Node(id).Kind == tree.KindDir
	var children []tree.ID
	if live {
		children = t.Children(id)
	} else {
		children = t.FirstChildren(id, limit)
	}
	visible := children[:min(len(children), limit)]
	out := api.ChildrenResponse{Path: a.Links.Display(t.Path(id)), Items: make([]api.Item, 0, len(visible))}
	protection := a.browseProtection().forDirectory(out.Path)
	for _, c := range visible {
		if err := ctx.Err(); err != nil {
			return api.ChildrenResponse{}, err
		}
		out.Items = append(out.Items, protection.item(a.item(r, c, notes), t, c))
	}
	if err := attachItemFindings(ctx, out.Items, a.findings(r)); err != nil {
		return api.ChildrenResponse{}, err
	}
	if live {
		rel, err := filepath.Rel(t.RootPath(), t.Path(id))
		if err != nil {
			return api.ChildrenResponse{}, err
		}
		stored := make(map[string]bool, len(children))
		for _, c := range children {
			if err := ctx.Err(); err != nil {
				return api.ChildrenResponse{}, err
			}
			stored[t.Node(c).Name] = true
		}
		err = r.visitDirectory(ctx, rel, func(e walk.DirectoryEntry) error {
			if e.Err == nil && e.Kind != tree.KindDir && !stored[e.Name] {
				out.Small = append(out.Small, api.SmallFile{Name: e.Name, Size: e.Logical, Modified: e.Modified})
			}
			return nil
		})
		if err != nil {
			return api.ChildrenResponse{}, err
		}
		slices.SortFunc(out.Small, func(x, y api.SmallFile) int { return cmp.Compare(y.Size, x.Size) })
		out.Small = out.Small[:min(len(out.Small), limit)]
	}
	return out, nil
}

func (a *App) Search(ctx context.Context, q string, limit int) (api.SearchResponse, error) {
	r, err := a.last(ctx)
	if err != nil {
		return api.SearchResponse{}, err
	}
	ids, err := r.Tree.FindLargest(ctx, q, limit)
	if err != nil {
		return api.SearchResponse{}, err
	}
	out := api.SearchResponse{Items: make([]api.Item, 0, len(ids)), ScanID: r.Meta.ID}
	if len(ids) == 0 {
		return out, nil
	}
	notes := a.Notes()
	protection := a.browseProtection().forDirectory(a.Links.Display(r.Tree.RootPath()))
	for _, id := range ids {
		if err := ctx.Err(); err != nil {
			return api.SearchResponse{}, err
		}
		out.Items = append(out.Items, protection.item(a.item(r, id, notes), r.Tree, id))
	}
	if err := attachItemFindings(ctx, out.Items, a.findings(r)); err != nil {
		return api.SearchResponse{}, err
	}
	return out, nil
}

// Findings lists findings with notes attached; ignored ones only when asked,
// flagged, and never counted as reclaimable.
func (a *App) Findings(category string, minBytes uint64, withIgnored bool) (api.FindingsResponse, error) {
	r, err := a.Last()
	if err != nil {
		return api.FindingsResponse{}, err
	}
	out := api.FindingsResponse{Findings: []api.FindingView{}, ScanID: r.Meta.ID}
	notes, ig := a.Notes(), a.ignores()
	protection := findingProtection{policy: a.browseProtection(), tree: r.Tree, links: a.Links}
	for _, f := range a.findings(r) {
		if (category != "" && f.Category != category) || f.Bytes < minBytes {
			continue
		}
		f.UserNote = notes["finding:"+f.ID]
		v := api.FindingView{Finding: f, Ignored: ignored(ig, f)}
		if v.Ignored && !withIgnored {
			continue
		}
		v = protection.project(v)
		out.Findings = append(out.Findings, v)
		if f.Actionable() && !v.Ignored {
			if v.Protection != nil {
				out.Reclaimable += v.Protection.ReviewBytes
			} else {
				out.Reclaimable += f.Bytes
			}
		}
	}
	return out, nil
}

func (a *App) Volume() (volume.Breakdown, error) {
	r, err := a.Last()
	if err != nil {
		return volume.Breakdown{}, err
	}
	return r.Volume, nil
}

// Reveal shows a scanned path in Finder.
func (a *App) Reveal(path string) error {
	r, id, err := a.Resolve(path)
	var real string
	if err == nil {
		real = r.Tree.Path(id)
	}
	if errors.Is(err, ErrNotInScan) {
		var item api.Item
		_, item, err = a.smallItem(context.Background(), path, browseProtection{})
		if err == nil {
			real = a.Links.Real(item.Path)
		}
	}
	if err != nil {
		return err
	}
	if sys.Sandboxed(a.Env) {
		return nil
	}
	return exec.Command("open", "-R", real).Run()
}

var choosePrompts = map[string]string{"scan": "Choose a folder for ebb to scan", "protect": "Choose a folder ebb must never touch",
	"duplicates": "Choose a folder to search for duplicates"}

// ChooseFolder shows the macOS folder chooser on this Mac and returns the
// picked folder, or "" when the person cancels. A browser cannot hand a page
// a real path, so the page asks ebb. The prompt is fixed per purpose; nothing
// from the request reaches the script.
func (a *App) ChooseFolder(ctx context.Context, purpose string) (string, error) {
	prompt, ok := choosePrompts[purpose]
	if !ok {
		return "", fmt.Errorf("%w %q", ErrBadChoosePurpose, purpose)
	}
	out, err := a.Env.Run(ctx, "", "osascript", "-e", "activate", "-e", `POSIX path of (choose folder with prompt "`+prompt+`")`)
	var exit *exec.ExitError
	if errors.As(err, &exit) && bytes.Contains(exit.Stderr, []byte("(-128)")) {
		return "", nil
	}
	if err != nil {
		return "", err
	}
	p := strings.TrimSpace(string(out))
	if len(p) > 1 {
		p = strings.TrimSuffix(p, "/")
	}
	return a.Links.Display(p), nil
}

// Diff compares two snapshots; empty IDs mean the newest one and the previous
// scan of the same source.
func (a *App) Diff(fromID, toID string, minDelta uint64) (api.DiffResponse, error) {
	metas, err := a.History.List()
	if err != nil {
		return api.DiffResponse{}, err
	}
	if len(metas) == 0 {
		return api.DiffResponse{}, ErrNeverScanned
	}
	if toID == "" {
		toID = metas[0].ID
	}
	to, err := a.History.Load(toID)
	if err != nil {
		return api.DiffResponse{}, ErrNotInScan
	}
	var from *history.Snapshot
	if fromID != "" {
		if from, err = a.History.Load(fromID); err != nil {
			return api.DiffResponse{}, ErrNotInScan
		}
	} else {
		if from, err = a.History.PreviousIn(metas, to.Meta); err != nil {
			return api.DiffResponse{To: to.Meta, Changes: []history.Change{}}, nil
		}
	}
	changes := history.Explaining(history.Diff(from, to, minDelta))
	if changes == nil {
		changes = []history.Change{}
	}
	return api.DiffResponse{From: &from.Meta, To: to.Meta, Changes: changes}, nil
}

func access(env sys.Env) api.Access {
	r := sys.Responsible(env)
	return api.Access{Kind: r.Kind, Path: r.Path, Name: r.Name}
}
