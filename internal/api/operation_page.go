package api

type OperationPageResponse struct {
	Ops        []Op   `json:"ops"`
	NextCursor string `json:"nextCursor,omitempty"`
	Source     string `json:"source"`
}
