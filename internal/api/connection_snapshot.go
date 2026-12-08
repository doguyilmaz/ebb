package api

// ConnectionSnapshot accompanies an explicitly requested initial status. It
// carries feature discovery and current activity, never saved duplicate groups.
type ConnectionSnapshot struct {
	Capabilities []string          `json:"capabilities"`
	Duplicates   DuplicateActivity `json:"duplicates"`
}
