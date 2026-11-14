package apps

// libraryEntry retains the original filesystem name and its comparison form.
// Normalize once per inventory, rather than once per app for every entry.
type libraryEntry struct {
	name, folded string
}
