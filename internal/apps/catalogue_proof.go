package apps

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
)

// CatalogueProof keeps the read recipe and a digest, rather than retaining a
// whole catalogue per review. A zero/decoded value is never accepted as proof.
type CatalogueProof struct {
	source   CatalogueSource
	digest   [32]byte
	complete bool
	valid    bool
}

func catalogueFingerprint(c Catalogue) [32]byte {
	entries := make([]any, 0, len(c.Bundles)*2+1)
	entries = append(entries, c.Complete)
	for _, b := range c.Bundles {
		// Private stamp fields must be written explicitly: JSON intentionally
		// excludes them from public catalogue payloads.
		entries = append(entries, b, []any{b.stamp.resolved, b.stamp.infoPath, b.stamp.digest, stampValues(b.stamp.directory), stampValues(b.stamp.infoDirectory), stampValues(b.stamp.info)})
	}
	data, _ := json.Marshal(entries)
	return sha256.Sum256(data)
}

func stampValues(s fileIdentity) []any {
	return []any{s.device, s.inode, s.size, s.modified, s.changed, s.mode, s.owner, s.group, s.links}
}

func (c Catalogue) Proof() CatalogueProof {
	if !c.valid || c.Revision != hex.EncodeToString(c.fingerprint[:]) || catalogueFingerprint(c) != c.fingerprint {
		return CatalogueProof{}
	}
	return CatalogueProof{source: c.source, digest: c.fingerprint, complete: c.Complete, valid: true}
}

func (p CatalogueProof) Revalidate(ctx context.Context) error {
	if !p.valid {
		return errors.New("catalogue proof did not come from an owned read")
	}
	current, err := p.source.Read(ctx)
	if err != nil {
		return err
	}
	if current.Complete != p.complete || current.fingerprint != p.digest {
		return errors.New("installed applications changed: review them again")
	}
	return nil
}

func (p CatalogueProof) Complete() bool { return p.valid && p.complete }
