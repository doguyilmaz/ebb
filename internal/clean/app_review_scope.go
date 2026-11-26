package clean

// AppReviewScope describes an inspection at review time. Only Items supplies
// execution targets, and those targets are independently revalidated.
type AppReviewScope struct {
	Name               string              `json:"name"`
	Path               string              `json:"path"`
	ApplicationMissing bool                `json:"applicationMissing"`
	Complete           bool                `json:"complete"`
	Outside            []AppReviewLocation `json:"outside,omitempty"`
}

type AppReviewLocation struct {
	Path        string `json:"path"`
	Reason      string `json:"reason"`
	Disposition string `json:"disposition,omitempty"` // unselected | kept
}
