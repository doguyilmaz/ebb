package tree

import (
	"bufio"
	"compress/gzip"
	"encoding/binary"
	"errors"
	"io"
)

const (
	magic           = "EBBT"
	version         = uint32(3)
	groupRecordSize = 32 // key, link count, seen count, allocated bytes, first node, common ancestor
)

var le = binary.LittleEndian

// Save writes the tree as gzip(BestSpeed) of fixed-width little-endian arrays.
func (t *Tree) Save(w io.Writer) error {
	t.mu.RLock()
	defer t.mu.RUnlock()
	for _, flags := range t.flags {
		if flags&(FlagPartial|FlagInspection) != 0 {
			return errors.New("partial inspections cannot be saved as complete scan snapshots")
		}
	}
	zw, _ := gzip.NewWriterLevel(w, gzip.BestSpeed)
	bw := bufio.NewWriterSize(zw, 128<<10)
	put := func(v any) error { return binary.Write(bw, le, v) }
	if _, err := bw.WriteString(magic); err != nil {
		return err
	}
	for _, v := range []any{version, uint32(len(t.rootPath))} {
		if err := put(v); err != nil {
			return err
		}
	}
	if _, err := bw.WriteString(t.rootPath); err != nil {
		return err
	}
	if err := put(uint64(len(t.parent))); err != nil {
		return err
	}
	for _, v := range []any{t.parent, t.first, t.next, t.nameOff, t.nameLen, t.depth, t.markers, t.kind, t.flags, t.alloc, t.unique,
		t.logical, t.smallAlloc, t.files, t.smallCount, t.maxMtime, t.ownMtime} {
		if err := writeColumn(bw, v); err != nil {
			return err
		}
	}
	if err := put(uint64(len(t.names))); err != nil {
		return err
	}
	if _, err := bw.Write(t.names); err != nil {
		return err
	}
	var record [groupRecordSize]byte
	for _, m := range []map[uint64]*group{t.links, t.clones} {
		if err := put(uint64(len(m))); err != nil {
			return err
		}
		for key, g := range m {
			le.PutUint64(record[0:8], key)
			le.PutUint32(record[8:12], g.nlink)
			le.PutUint32(record[12:16], g.seen)
			le.PutUint64(record[16:24], g.alloc)
			le.PutUint32(record[24:28], uint32(g.first))
			le.PutUint32(record[28:32], uint32(g.lca))
			if _, err := bw.Write(record[:]); err != nil {
				return err
			}
		}
	}
	if err := bw.Flush(); err != nil {
		return err
	}
	return zw.Close()
}

func Load(r io.Reader) (*Tree, error) {
	zr, err := gzip.NewReader(r)
	if err != nil {
		return nil, err
	}
	br := bufio.NewReaderSize(zr, 128<<10)
	get := func(v any) error { return binary.Read(br, le, v) }
	head := make([]byte, len(magic))
	if _, err := io.ReadFull(br, head); err != nil || string(head) != magic {
		return nil, errors.New("not an ebb tree file")
	}
	var ver, rootLen uint32
	if err := get(&ver); err != nil || ver != version {
		return nil, errors.New("unsupported tree file version")
	}
	if err := get(&rootLen); err != nil || rootLen > 4096 {
		return nil, errors.New("corrupt tree file: root path")
	}
	root := make([]byte, rootLen)
	if _, err := io.ReadFull(br, root); err != nil {
		return nil, err
	}
	var n uint64
	if err := get(&n); err != nil || n == 0 || n > maxNodes {
		return nil, errors.New("corrupt tree file: node count")
	}
	t := &Tree{rootPath: string(root), links: map[uint64]*group{}, clones: map[uint64]*group{},
		parent: make([]uint32, n), first: make([]uint32, n), next: make([]uint32, n), nameOff: make([]uint32, n),
		nameLen: make([]uint16, n), depth: make([]uint16, n), markers: make([]uint16, n), kind: make([]Kind, n), flags: make([]Flag, n), alloc: make([]uint64, n),
		unique: make([]uint64, n), logical: make([]uint64, n), smallAlloc: make([]uint64, n), files: make([]uint32, n),
		smallCount: make([]uint32, n), maxMtime: make([]int64, n), ownMtime: make([]int64, n)}
	for _, v := range []any{t.parent, t.first, t.next, t.nameOff, t.nameLen, t.depth, t.markers, t.kind, t.flags, t.alloc, t.unique,
		t.logical, t.smallAlloc, t.files, t.smallCount, t.maxMtime, t.ownMtime} {
		if err := readColumn(br, v); err != nil {
			return nil, err
		}
	}
	nodes := n
	if err := get(&n); err != nil || n > maxNames {
		return nil, errors.New("corrupt tree file: names")
	}
	t.names = make([]byte, n)
	if _, err := io.ReadFull(br, t.names); err != nil {
		return nil, err
	}
	var record [groupRecordSize]byte
	maxGroups := nodes * 64
	for _, m := range []map[uint64]*group{t.links, t.clones} {
		if err := get(&n); err != nil {
			return nil, err
		}
		if n > maxGroups {
			// Small files share directory nodes, but each may have its own
			// hardlink or clone group. Count them only for dense tables.
			entries := nodes
			for _, count := range t.smallCount {
				entries += uint64(count)
			}
			if n > entries {
				return nil, errors.New("corrupt tree file: shared groups")
			}
			maxGroups = entries
		}
		for range n {
			if _, err := io.ReadFull(br, record[:]); err != nil {
				return nil, err
			}
			key := le.Uint64(record[0:8])
			g := &group{
				nlink: le.Uint32(record[8:12]), seen: le.Uint32(record[12:16]),
				alloc: le.Uint64(record[16:24]), first: ID(le.Uint32(record[24:28])), lca: ID(le.Uint32(record[28:32])),
			}
			if uint64(g.first) >= nodes || uint64(g.lca) >= nodes {
				return nil, errors.New("corrupt tree file: shared group location")
			}
			m[key] = g
		}
	}
	if _, err := io.Copy(io.Discard, br); err != nil {
		return nil, err
	}
	attached, err := t.validate()
	if err != nil {
		return nil, err
	}
	// Older incremental scans saved superseded files outside the child lists.
	if attached < len(t.parent) {
		t.Compact()
	}
	return t, nil
}

func writeColumn(w *bufio.Writer, column any) error {
	switch values := column.(type) {
	case []uint16:
		return encodeColumn(w, values)
	case []uint32:
		return encodeColumn(w, values)
	case []uint64:
		return encodeColumn(w, values)
	case []int64:
		return encodeColumn(w, values)
	case []Kind:
		return encodeColumn(w, values)
	case []Flag:
		return encodeColumn(w, values)
	default:
		return errors.New("unsupported tree column")
	}
}

// Encode into the existing buffer. binary.Write otherwise allocates a
// temporary byte slice as large as each complete column.
func encodeColumn[T columnValue](w *bufio.Writer, values []T) error {
	var zero T
	width := binary.Size(zero)
	if w.Size() < width {
		return io.ErrShortBuffer
	}
	for len(values) > 0 {
		if w.Available() < width {
			if err := w.Flush(); err != nil {
				return err
			}
		}
		count := min(len(values), w.Available()/width)
		data := w.AvailableBuffer()[:count*width]
		switch width {
		case 1:
			for i, v := range values[:count] {
				data[i] = byte(v)
			}
		case 2:
			for i, v := range values[:count] {
				le.PutUint16(data[i*2:], uint16(v))
			}
		case 4:
			for i, v := range values[:count] {
				le.PutUint32(data[i*4:], uint32(v))
			}
		case 8:
			for i, v := range values[:count] {
				le.PutUint64(data[i*8:], uint64(v))
			}
		}
		if _, err := w.Write(data); err != nil {
			return err
		}
		values = values[count:]
	}
	return nil
}

func readColumn(r *bufio.Reader, column any) error {
	switch values := column.(type) {
	case []uint16:
		return decodeColumn(r, values)
	case []uint32:
		return decodeColumn(r, values)
	case []uint64:
		return decodeColumn(r, values)
	case []int64:
		return decodeColumn(r, values)
	case []Kind:
		return decodeColumn(r, values)
	case []Flag:
		return decodeColumn(r, values)
	default:
		return errors.New("unsupported tree column")
	}
}

type columnValue interface {
	~uint8 | uint16 | uint32 | uint64 | int64
}

// Decode directly from the reader's buffer rather than making a temporary
// copy of each full column. Peek keeps the bytes valid through decoding.
func decodeColumn[T columnValue](r *bufio.Reader, values []T) error {
	var zero T
	width := binary.Size(zero)
	for len(values) > 0 {
		count := min(len(values), r.Size()/width)
		size := count * width
		data, err := r.Peek(size)
		if err != nil {
			return err
		}
		switch width {
		case 1:
			for i, v := range data {
				values[i] = T(v)
			}
		case 2:
			for i := range values[:count] {
				values[i] = T(le.Uint16(data[i*2:]))
			}
		case 4:
			for i := range values[:count] {
				values[i] = T(le.Uint32(data[i*4:]))
			}
		case 8:
			for i := range values[:count] {
				values[i] = T(le.Uint64(data[i*8:]))
			}
		}
		if _, err := r.Discard(size); err != nil {
			return err
		}
		values = values[count:]
	}
	return nil
}

const (
	maxNodes = 1 << 31
	maxNames = 1 << 34
)

// validate checks every index a reader will follow, so a damaged file fails
// to load instead of crashing a query later.
func (t *Tree) validate() (int, error) {
	n := uint32(len(t.parent))
	none := uint32(None)
	for i := range n {
		if (i == 0) != (t.parent[i] == none) || (t.parent[i] != none && t.parent[i] >= i) ||
			(t.first[i] != none && t.first[i] >= n) || (t.next[i] != none && t.next[i] >= n) ||
			uint64(t.nameOff[i])+uint64(t.nameLen[i]) > uint64(len(t.names)) || t.kind[i] > KindSmall {
			return 0, errors.New("corrupt tree file: node links")
		}
	}
	// Parents precede their children. Each attached child must therefore
	// occur once, in its own parent's list. The count also bounds cycles.
	attached := 1
	detachedDirs := 0
	for parent, child := range t.first {
		if parent != 0 && t.kind[parent] == KindDir {
			detachedDirs++
		}
		for ; child != none; child = t.next[child] {
			if t.parent[child] != uint32(parent) || attached >= len(t.parent) {
				return 0, errors.New("corrupt tree file: child list")
			}
			attached++
			if t.kind[child] == KindDir {
				detachedDirs--
			}
		}
	}
	if detachedDirs != 0 {
		return 0, errors.New("corrupt tree file: detached directory")
	}
	return attached, nil
}
