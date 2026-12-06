package fsevents

type deliveryFence struct {
	eventPath string
	seen      chan struct{}
}
