package apps

// knownLocation is an exact default under Home, never a vendor-wide prefix or
// a path supplied by app metadata. Shared locations are review-only.
type knownLocation struct {
	path     string
	shared   bool
	contents bool // retain protected top-level home folders; review their contents
}
