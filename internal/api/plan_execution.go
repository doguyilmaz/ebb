package api

// PlanExecutionFailure preserves an execution receipt alongside a non-2xx
// response. Preflight refusals have no result and use the normal Error shape.
type PlanExecutionFailure struct {
	Error  string     `json:"error"`
	Code   string     `json:"code"`
	Result PlanResult `json:"result"`
}
