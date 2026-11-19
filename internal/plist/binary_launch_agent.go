package plist

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
)

type BinaryLaunchAgent struct {
	Fields          map[string]string
	SimpleSession   bool
	UncertainLabels bool
}

// BinaryLaunchAgentFields reads a bounded declaration and tells the caller when
// its labels cannot be used as complete conflict evidence. ReferencedProgram
// is present only for a direct path with consistent invocation fields.
func BinaryLaunchAgentFields(ctx context.Context, data []byte) (BinaryLaunchAgent, error) {
	if err := ctx.Err(); err != nil {
		return BinaryLaunchAgent{}, err
	}
	if len(data) > 64<<10 || !bytes.HasPrefix(data, []byte("bplist00")) {
		return BinaryLaunchAgent{}, errors.New("invalid or oversized binary LaunchAgent property list")
	}
	fields, simpleSession, keys, err := nativeBinaryLaunchAgent(data)
	if err != nil {
		return BinaryLaunchAgent{}, err
	}
	encodedKeys, simpleKeys, valid := binaryLaunchAgentKeys(data)
	uncertain := !valid || encodedKeys != keys
	return BinaryLaunchAgent{Fields: fields, SimpleSession: simpleSession && simpleKeys && !uncertain, UncertainLabels: uncertain}, ctx.Err()
}

// Foundation supplies the decoded values. Inspect the original key references
// before treating the dictionary as a simple definition: a decoder can collapse
// duplicate keys, and an unfamiliar directive can change the service context.
func binaryLaunchAgentKeys(data []byte) (uint64, bool, bool) {
	const headerSize, trailerSize = 8, 32
	if len(data) < headerSize+1+trailerSize {
		return 0, false, false
	}
	trailerStart := uint64(len(data) - trailerSize)
	trailer := data[trailerStart:]
	offsetSize, refSize := uint64(trailer[6]), uint64(trailer[7])
	objectCount := binary.BigEndian.Uint64(trailer[8:16])
	rootRef := binary.BigEndian.Uint64(trailer[16:24])
	tableStart := binary.BigEndian.Uint64(trailer[24:32])
	if tableStart <= headerSize || tableStart >= trailerStart || offsetSize == 0 || offsetSize > 8 || refSize == 0 || refSize > 8 ||
		rootRef >= objectCount || objectCount > (trailerStart-tableStart)/offsetSize || tableStart+objectCount*offsetSize != trailerStart {
		return 0, false, false
	}
	object := func(ref uint64) []byte {
		if ref >= objectCount {
			return nil
		}
		entry := tableStart + ref*offsetSize
		start := binaryPlistUint(data[entry : entry+offsetSize])
		if start < headerSize || start >= tableStart {
			return nil
		}
		return data[start:tableStart]
	}
	root := object(rootRef)
	if len(root) == 0 || root[0]>>4 != 0xd {
		return 0, false, false
	}
	count, start := binaryPlistCount(root)
	if start == 0 || count > (uint64(len(root))-start)/(2*refSize) {
		return 0, false, false
	}
	// A simple definition has at most nine keys, with no extended count.
	if count < 2 || count > 9 || start != 1 {
		return count, false, true
	}
	seen := make(map[string]bool, count)
	for offset := start; offset < start+count*refSize; offset += refSize {
		key := binaryPlistASCII(object(binaryPlistUint(root[offset : offset+refSize])))
		switch key {
		case "Label", "Program", "ProgramArguments", "LimitLoadToSessionType", "Disabled", "KeepAlive", "RunAtLoad", "StandardErrorPath", "StandardOutPath":
			if seen[key] {
				return count, false, true
			}
			seen[key] = true
		default:
			return count, false, true
		}
	}
	return count, seen["Label"] && (seen["Program"] || seen["ProgramArguments"]), true
}

func binaryPlistUint(data []byte) uint64 {
	var value uint64
	for _, digit := range data {
		value = value<<8 | uint64(digit)
	}
	return value
}

func binaryPlistASCII(object []byte) string {
	if len(object) == 0 || object[0]>>4 != 5 {
		return ""
	}
	count, start := binaryPlistCount(object)
	if start == 0 || count > uint64(len(object))-start {
		return ""
	}
	return string(object[start : start+count])
}

func binaryPlistCount(object []byte) (uint64, uint64) {
	if count := uint64(object[0] & 0xf); count != 15 {
		return count, 1
	}
	if len(object) < 2 || object[1]>>4 != 1 || object[1]&0xf > 3 {
		return 0, 0
	}
	end := 2 + (uint64(1) << (object[1] & 0xf))
	if end > uint64(len(object)) {
		return 0, 0
	}
	return binaryPlistUint(object[2:end]), end
}
