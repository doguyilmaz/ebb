package apps

import "strings"

const byHostPreferences = "Preferences/ByHost"

// Host-specific preference names are <domain>.<host>.plist. Keep the host
// separate from the domain, especially for two-label application identifiers.
// Unknown host spellings may be surfaced by live discovery, but remain kept.
func byHostPreference(entry, id string, _ []string) bool {
	domain, _, ok := byHostDomain(entry)
	return ok && byID(domain, id, nil)
}

func byHostDomain(entry string) (domain string, standard bool, ok bool) {
	base, found := strings.CutSuffix(entry, ".plist")
	if !found {
		return "", false, false
	}
	index := strings.LastIndexByte(base, '.')
	if index <= 0 || index == len(base)-1 {
		return "", false, false
	}
	domain, host := base[:index], base[index+1:]
	if strings.HasPrefix(domain, ".") || strings.HasSuffix(domain, ".") || strings.Contains(domain, "..") {
		return "", false, false
	}
	return domain, standardHostID(host), true
}

// Core Foundation uses a UUID, a legacy 12-hex MAC suffix, or UnknownHostID.
// This recognizes a filename format, not which physical Mac created the file.
func standardHostID(host string) bool {
	if host == "unknownhostid" {
		return true
	}
	if len(host) != 12 && len(host) != 36 {
		return false
	}
	for index, c := range host {
		if len(host) == 36 && (index == 8 || index == 13 || index == 18 || index == 23) {
			if c != '-' {
				return false
			}
			continue
		}
		if !(c >= '0' && c <= '9' || c >= 'a' && c <= 'f') {
			return false
		}
	}
	return true
}
