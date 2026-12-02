package apps

import "strings"

// libraryEntry retains the original filesystem name and its comparison form.
// Normalize once per inventory, rather than once per app for every entry.
type libraryEntry struct {
	name, folded string
}

// Both preference directories use bundle domains. Index their entries once per
// inventory, keeping the original names and order. Other directories can also
// match display names or entitlements and keep their own matching rules.
type savedLibraryEntries struct {
	byDirectory map[string][]libraryEntry
	preferences map[string]map[string][]libraryEntry
}

func indexSavedEntries(entries map[string][]libraryEntry, installed []info) savedLibraryEntries {
	index := savedLibraryEntries{byDirectory: entries}
	if len(installed) <= 1 {
		return index
	}
	identifiers := make(map[string]bool, len(installed))
	for _, app := range installed {
		if app.id != "" {
			identifiers[strings.ToLower(app.id)] = true
		}
	}
	index.preferences = make(map[string]map[string][]libraryEntry, 2)
	for _, dir := range []string{"Preferences", byHostPreferences} {
		byIdentifier := make(map[string][]libraryEntry)
		for _, entry := range entries[dir] {
			domain, ok := strings.CutSuffix(entry.folded, ".plist")
			if dir == byHostPreferences {
				domain, _, ok = byHostDomain(entry.folded)
			}
			if !ok {
				continue
			}
			fullDomain := domain
			for domain != "" {
				if identifiers[domain] && byID(fullDomain, domain, nil) {
					byIdentifier[domain] = append(byIdentifier[domain], entry)
				}
				last := strings.LastIndexByte(domain, '.')
				if last < 0 {
					break
				}
				domain = domain[:last]
			}
		}
		index.preferences[dir] = byIdentifier
	}
	return index
}

func (entries savedLibraryEntries) candidates(dir, id string) []libraryEntry {
	if byIdentifier, indexed := entries.preferences[dir]; indexed {
		return byIdentifier[id]
	}
	return entries.byDirectory[dir]
}
