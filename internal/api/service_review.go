package api

// ServiceReview describes a local change before anything is queued or stopped.
// Token binds confirmation to the candidate and service setup, not permission.
type ServiceReview struct {
	Action           string `json:"action"`
	Available        bool   `json:"available"`
	Reason           string `json:"reason,omitempty"`
	Message          string `json:"message"`
	Detail           string `json:"detail,omitempty"`
	CurrentVersion   string `json:"currentVersion,omitempty"`
	CandidateVersion string `json:"candidateVersion,omitempty"`
	Token            string `json:"token,omitempty"`
}
