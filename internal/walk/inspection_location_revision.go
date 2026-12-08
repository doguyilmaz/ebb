package walk

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
)

// ObservationRevision compares two measured locations in the UI. The
// underlying private provenance is still required to prepare or run a review.
func (location InspectionLocation) ObservationRevision() string {
	if location.parent || len(location.chain) == 0 {
		return ""
	}
	h := sha256.New()
	h.Write([]byte("ebb-inspection-location-v2\x00"))
	var buffer [11 * 8]byte
	writePath := func(path string) {
		binary.LittleEndian.PutUint64(buffer[:8], uint64(len(path)))
		h.Write(buffer[:8])
		h.Write([]byte(path))
	}
	writePath(location.path)
	for _, stamp := range location.chain {
		writePath(stamp.location)
		var mount uint64
		if stamp.mount {
			mount = 1
		}
		values := [...]uint64{stamp.device, stamp.inode, uint64(stamp.mode), uint64(stamp.flags),
			uint64(stamp.owner), uint64(stamp.group), stamp.extended, mount,
			uint64(stamp.size), uint64(stamp.modified), uint64(stamp.changed)}
		for index, value := range values {
			binary.LittleEndian.PutUint64(buffer[index*8:], value)
		}
		h.Write(buffer[:])
		h.Write(stamp.volume[:])
	}
	var digest [sha256.Size]byte
	return hex.EncodeToString(h.Sum(digest[:0]))
}
