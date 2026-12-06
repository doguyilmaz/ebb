package api

import "time"

type ServiceCandidate struct {
	Version      string   `json:"version"`
	OS           string   `json:"os"`
	Arch         string   `json:"arch"`
	Capabilities []string `json:"capabilities"`
}

type ServiceChange struct {
	ID       string    `json:"id"`
	Action   string    `json:"action"`
	Phase    string    `json:"phase"`
	Started  time.Time `json:"started"`
	Finished time.Time `json:"finished,omitempty"`
	Error    string    `json:"error,omitempty"`
	Recovery bool      `json:"recovery,omitempty"`
	Log      string    `json:"log,omitempty"`
}
