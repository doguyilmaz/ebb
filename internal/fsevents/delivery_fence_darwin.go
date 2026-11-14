package fsevents

type deliveryFence struct {
	path string
	seen chan struct{}
}
