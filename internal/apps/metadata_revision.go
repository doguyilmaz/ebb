package apps

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
)

// metadataRevision identifies an owned bundle/Info.plist observation without
// exposing its private stamp. It adds no filesystem reads. This is not a content
// digest of the executable or resources and cannot become removal authority.
func metadataRevision(stamp bundleStamp) string {
	h := sha256.New()
	h.Write([]byte("ebb-app-metadata-v1\x00"))
	var length [8]byte
	for _, value := range []string{stamp.resolved, stamp.infoPath} {
		binary.LittleEndian.PutUint64(length[:], uint64(len(value)))
		h.Write(length[:])
		h.Write([]byte(value))
	}
	for _, identity := range []fileIdentity{stamp.directory, stamp.infoDirectory, stamp.info} {
		values := [9]uint64{identity.device, identity.inode, uint64(identity.size), uint64(identity.modified), uint64(identity.changed), uint64(identity.mode), uint64(identity.owner), uint64(identity.group), identity.links}
		var encoded [9 * 8]byte
		for index, value := range values {
			binary.LittleEndian.PutUint64(encoded[index*8:], value)
		}
		h.Write(encoded[:])
	}
	h.Write(stamp.digest[:])
	var digest [32]byte
	var encoded [64]byte
	hex.Encode(encoded[:], h.Sum(digest[:0]))
	return string(encoded[:])
}
