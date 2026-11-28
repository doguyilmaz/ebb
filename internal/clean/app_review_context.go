package clean

// AppReviewContext carries the selected-app observation into saved reviews and receipts.
// It is presentation metadata, never a source of removal scope or authority.
type AppReviewContext struct {
	Name         string `json:"name"`
	Role         string `json:"role"`
	Relation     string `json:"relation,omitempty"`
	Identifier   string `json:"identifier,omitempty"`
	Browser      string `json:"browser,omitempty"`
	Program      string `json:"program,omitempty"`
	ServiceLabel string `json:"serviceLabel,omitempty"`
}
