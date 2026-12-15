// Package api holds the JSON contract of the local HTTP API. These types are
// the single source: ui/src/api/types.gen.ts is generated from them.
package api

//go:generate go run ./tsgen -out ../../ui/src/api/types.gen.ts

import (
	"reflect"
	"time"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/clean"
	"github.com/doguyilmaz/ebb/internal/dupes"
	"github.com/doguyilmaz/ebb/internal/finding"
	"github.com/doguyilmaz/ebb/internal/history"
	"github.com/doguyilmaz/ebb/internal/rules"
	"github.com/doguyilmaz/ebb/internal/sources"
	"github.com/doguyilmaz/ebb/internal/tree"
	"github.com/doguyilmaz/ebb/internal/volume"
)

type Progress struct {
	EstimatedItems uint64 `json:"estimatedItems,omitempty"`
	Phase          string `json:"phase,omitempty"`
	Dirs           uint64 `json:"dirs"`
	Files          uint64 `json:"files"`
	Bytes          uint64 `json:"bytes"`
	Problems       uint64 `json:"problems"`
	Path           string `json:"path"`
	ElapsedMs      int64  `json:"elapsedMs"`
}

type ScanState struct {
	Running   bool      `json:"running"`
	Stopped   bool      `json:"stopped"`
	Root      string    `json:"root,omitempty"`
	Progress  *Progress `json:"progress"`
	Error     string    `json:"error,omitempty"`
	ErrorCode string    `json:"errorCode,omitempty"`
}

type Status struct {
	Version        string              `json:"version"`
	Scan           ScanState           `json:"scan"`
	Last           *history.Meta       `json:"last"`
	DefaultRoot    string              `json:"defaultRoot"`
	FullDiskAccess bool                `json:"fullDiskAccess"`
	Access         Access              `json:"access"`
	AskAvailable   bool                `json:"askAvailable"`
	Sandboxed      bool                `json:"sandboxed"`
	Changes        *Changes            `json:"changes"`
	Connection     *ConnectionSnapshot `json:"connection,omitempty"`
}

// Access names what to turn on in Full Disk Access: the app or binary the
// background service runs, or the terminal ebb runs in.
type Access struct {
	Kind string `json:"kind"` // app | binary | terminal
	Path string `json:"path,omitempty"`
	Name string `json:"name,omitempty"`
}

// Changes counts folders that changed on disk since the last scan, while ebb
// watches. Lost means the next scan has to be complete, and LostWhy says why;
// Ready that no replay of history is running (the one since the scan, or the
// one that fills the gap after macOS dropped events).
type Changes struct {
	Folders int    `json:"folders"`
	Lost    bool   `json:"lost"`
	Ready   bool   `json:"ready"`
	LostWhy string `json:"lostWhy,omitempty"`
}

type ScanRequest struct {
	Root                 string `json:"root,omitempty"`
	ExpectedRootIdentity string `json:"expectedRootIdentity,omitempty"`
	Threads              int    `json:"threads,omitempty"`
	Gentle               bool   `json:"gentle,omitempty"`
	// Full reads every folder; otherwise only folders changed since the last scan are listed again when that is known.
	Full bool `json:"full,omitempty"`
}

type SliceResponse struct {
	Path string          `json:"path"`
	Root *tree.SliceNode `json:"root"`
}

// AgeBucket holds the bytes last changed less than Days days before the scan;
// Days is 0 for the oldest bucket.
type AgeBucket struct {
	Label string `json:"label"`
	Days  int    `json:"days"`
	Bytes uint64 `json:"bytes"`
}

type AgesResponse struct {
	Path    string      `json:"path"`
	Buckets []AgeBucket `json:"buckets"`
}

// ChooseRequest asks ebb to show the macOS folder chooser; Purpose is
// "scan", "protect" or "duplicates".
type ChooseRequest struct {
	Purpose string `json:"purpose"`
}

// ChooseResponse has the picked folder, or an empty path when the person cancelled.
type ChooseResponse struct {
	Path string `json:"path"`
}

type Item struct {
	Path           string   `json:"path"`
	Name           string   `json:"name"`
	Kind           string   `json:"kind"` // dir | file | link | other
	Alloc          uint64   `json:"alloc"`
	Bytes          uint64   `json:"bytes"` // reclaimable
	Files          uint32   `json:"files"`
	Modified       int64    `json:"modified"` // unix seconds, newest in subtree
	Findings       []string `json:"findings,omitempty"`
	Note           string   `json:"note,omitempty"`
	CloudProtected bool     `json:"cloudProtected,omitempty"`
	RecordedIssue  string   `json:"recordedIssue,omitempty"`  // live listing: missing | unreadable | changed since scan
	OnlineOnly     bool     `json:"onlineOnly,omitempty"`     // observed live; alloc may be from the scan
	RuleProtection string   `json:"ruleProtection,omitempty"` // rule | contains-rule | contains-cloud | top-level
	ReadOnlyVolume bool     `json:"readOnlyVolume,omitempty"`
}

type SmallFile struct {
	Name     string `json:"name"`
	Size     uint64 `json:"size"`
	Modified int64  `json:"modified"`
}

// AskRequest asks the person's own AI (claude) about a path or a finding.
// Only metadata goes to it: paths, sizes, dates and what ebb's rules know.
type AskRequest struct {
	Path      string `json:"path,omitempty"`
	FindingID string `json:"findingId,omitempty"`
	Question  string `json:"question"`
}

// AskResponse is the answer as Markdown.
type AskResponse struct {
	Answer string `json:"answer"`
}

// Explain is everything ebb knows about one path: its sizes, the findings
// covering it (with why and what removing costs) and what is biggest inside.
type Explain struct {
	Item     Item          `json:"item"`
	Findings []FindingView `json:"findings"`
	Biggest  []Item        `json:"biggest"`
}

// FilesResponse lists stored files (1 MB and up) under a path, largest first.
type FilesResponse struct {
	Path  string `json:"path"`
	Items []Item `json:"items"`
}

type ChildrenResponse struct {
	Path  string      `json:"path"`
	Items []Item      `json:"items"`
	Small []SmallFile `json:"small,omitempty"`
}

type SearchResponse struct {
	Items  []Item `json:"items"`
	ScanID string `json:"scanId,omitempty"`
}

type FindingView struct {
	finding.Finding
	Ignored    bool               `json:"ignored,omitempty"`
	Protection *FindingProtection `json:"protection,omitempty"`
}

type FindingProtection struct {
	KeptLocations int    `json:"keptLocations"`
	ReviewBytes   uint64 `json:"reviewBytes"`
}

type (
	PlanRequest = clean.Request
	Plan        = clean.Plan
	PlanItem    = clean.Item
	PlanEvent   = clean.Event
	PlanResult  = clean.Result
	Op          = clean.Op
)

type NoteRequest struct {
	Key  string `json:"key"` // "finding:<id>" or "path:<path>"
	Text string `json:"text"`
}

type IgnoreRequest struct {
	FindingID string `json:"findingId"`
}

type OpsResponse struct {
	Ops []Op `json:"ops"`
}

type FindingsResponse struct {
	Findings    []FindingView `json:"findings"`
	Reclaimable uint64        `json:"reclaimable"`
	Notes       []string      `json:"notes"` // what the numbers include and leave out
	ScanID      string        `json:"scanId,omitempty"`
}

type HistoryResponse struct {
	Snapshots []history.Meta `json:"snapshots"`
}

// DiffResponse compares two snapshots; From is null while there is no earlier
// scan of the same folder to compare with.
type DiffResponse struct {
	From    *history.Meta    `json:"from"`
	To      history.Meta     `json:"to"`
	Changes []history.Change `json:"changes"`
}

type Settings struct {
	Root            string   `json:"root"`
	Threads         int      `json:"threads"`
	StaleDays       int      `json:"staleDays"`
	LargeFile       string   `json:"largeFile"`
	Protect         []string `json:"protect"`
	BackgroundScans bool     `json:"backgroundScans"`
	LowSpaceGB      int      `json:"lowSpaceGb"`
}

type DuplicatesRequest struct {
	Path          string `json:"path,omitempty"`          // empty: the home folder
	MinSize       uint64 `json:"minSize,omitempty"`       // at least 1 MiB
	ReferencePath string `json:"referencePath,omitempty"` // optional eligible scanned file below Path; its size replaces MinSize
}

type DuplicatesState struct {
	Running  bool            `json:"running"`
	Stopped  bool            `json:"stopped"` // the latest search was stopped; Result is from an earlier one
	Progress *dupes.Progress `json:"progress"`
	Result   *dupes.Result   `json:"result"`
	Error    string          `json:"error,omitempty"`
}

// PendingPlans wait for the person's approval: made by an agent or the CLI.
type PendingPlans struct {
	Plans []Plan `json:"plans"`
}

type AppsResponse struct {
	Apps []apps.App `json:"apps"`
	Note string     `json:"note,omitempty"`
}

// Daemon is the background service: whether it is set up, running, and what
// it did last. Supported, Installed and Running are worked out when read.
type Daemon struct {
	Version      string         `json:"version,omitempty"`
	Capabilities []string       `json:"capabilities,omitempty"`
	Change       *ServiceChange `json:"change,omitempty"`
	Supported    bool           `json:"supported"`
	Installed    bool           `json:"installed"`
	Running      bool           `json:"running"`
	Paused       bool           `json:"paused,omitempty"`
	Waiting      bool           `json:"waiting"` // another ebb serves the window; the service takes over when it closes
	PID          int            `json:"pid"`
	Exe          string         `json:"exe"` // the binary the service runs, which is what Full Disk Access must name
	Started      time.Time      `json:"started"`
	LastCheck    time.Time      `json:"lastCheck"`
	LastWork     string         `json:"lastWork"` // update or full
	LastWorkAt   time.Time      `json:"lastWorkAt"`
	LastAlert    time.Time      `json:"lastAlert"`
	Error        string         `json:"error"`
	Log          string         `json:"log"`
}

type PresetView struct {
	rules.Preset
	Bytes uint64 `json:"bytes"`
}

type PathRequest struct {
	Path string `json:"path"`
}

type WebAccess struct {
	Allowed []string `json:"allowed"`
	Paired  []string `json:"paired"`
}

type PairRequest struct {
	Key string `json:"key"` // from the link `ebb open` opened
}

type PairResponse struct {
	Token   string `json:"token"`
	Device  string `json:"device"`
	Version string `json:"version"`
}

type Health struct {
	Capabilities []string `json:"capabilities,omitempty"`
	OK           bool     `json:"ok"`
	Version      string   `json:"version"`
	Allowed      bool     `json:"allowed"`
	Device       string   `json:"device,omitempty"`
	Port         int      `json:"port,omitempty"` // the port this ebb listens on, also behind a dev proxy
}

type Error struct {
	Error string `json:"error"`
	Code  string `json:"code,omitempty"`
}

// Server-sent event names.
const (
	EventHello                = "hello"
	EventSyncRequired         = "sync.required" // this subscriber missed events; reread authoritative state
	EventScanProgress         = "scan.progress"
	EventScanDone             = "scan.done"
	EventFindingsChanged      = "findings.changed"
	EventProtectionChanged    = "protection.changed"
	EventPlanProgress         = "plan.progress"
	EventPlanDone             = "plan.done"
	EventHistoryChanged       = "history.changed"
	EventPlansChanged         = "plans.changed" // a plan waits for approval, or no longer does
	EventDupesProgress        = "duplicates.progress"
	EventDupesDone            = "duplicates.done"
	EventAppInspectionChanged = "apps.inspection.changed"
)

// Types lists everything the UI receives or sends, for the TS generator.
var Types = []any{
	Status{}, ConnectionSnapshot{}, DuplicateActivity{}, ScanRequest{}, SliceResponse{}, AgesResponse{}, AskRequest{}, AskResponse{}, Explain{}, FilesResponse{}, ChooseRequest{}, ChooseResponse{}, ChildrenResponse{}, SearchResponse{}, FindingsResponse{},
	HistoryResponse{}, DiffResponse{}, Settings{}, Daemon{}, AppsResponse{}, AppCatalogueRequest{}, AppInspectionRequest{}, AppInspectionState{}, AppPresenceRequest{}, AppPresenceState{}, apps.Catalogue{}, PendingPlans{}, DuplicatesRequest{}, DuplicatesState{}, FolderDuplicatesRequest{}, FolderDuplicatesState{}, ImageCatalogRequest{}, ImageCatalogState{}, ImageCatalogPage{}, ImageCatalogCheckRequest{}, ImageCatalogCheck{}, PresetView{}, PathRequest{}, WebAccess{}, PairRequest{}, PairResponse{}, Health{},
	Error{}, volume.Breakdown{}, volume.Disk{}, sources.Flows{}, sources.Packages{}, PlanRequest{}, Plan{}, PlanEvent{}, PlanResult{}, NoteRequest{}, IgnoreRequest{}, OpsResponse{}, OperationPageResponse{}, ReviewsResponse{}, PlanExecutionFailure{}, RestoreResult{}, RestoreFailure{}, ServiceReview{}, DirectoryResponse{},
	clean.DuplicateReviewLocations{},
}

// Names gives types from other packages their API name in TypeScript.
var Names = map[reflect.Type]string{
	reflect.TypeFor[clean.Request](): "PlanRequest",
	reflect.TypeFor[clean.Plan]():    "Plan",
	reflect.TypeFor[clean.Item]():    "PlanItem",
	reflect.TypeFor[clean.Event]():   "PlanEvent",
	reflect.TypeFor[clean.Result]():  "PlanResult",
	reflect.TypeFor[clean.Op]():      "Op",
}

var Events = []string{EventHello, EventSyncRequired, EventScanProgress, EventScanDone, EventFindingsChanged, EventProtectionChanged, EventPlanProgress, EventPlanDone, EventHistoryChanged, EventPlansChanged, EventDupesProgress, EventDupesDone, EventAppInspectionChanged}

// DirectoryResponse combines scanned children with live small-file metadata.
// Unreadable entries and newly created large files are reported, never silently
// presented as a complete current scan. Items are the largest matching entries.
type DirectoryResponse struct {
	Path       string `json:"path"`
	Items      []Item `json:"items"`
	Total      int    `json:"total"`
	Matched    int    `json:"matched"`
	Truncated  bool   `json:"truncated"`
	Unreadable int    `json:"unreadable"`
	Changed    int    `json:"changed"`
}
