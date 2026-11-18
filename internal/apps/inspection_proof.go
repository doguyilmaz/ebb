package apps

import (
	"context"
	"errors"
	"slices"

	"github.com/doguyilmaz/ebb/internal/walk"
)

type inspectionMeasurement struct{ bytes, alloc uint64 }

// InspectionProof retains the selected recipe/provenance, never its arena.
// Execution refreshes the selected scopes before using the reviewed plan.
type InspectionProof struct {
	options      InspectionOptions
	related      RelatedCandidates
	paths        []string
	proofs       []walk.InspectionLocation
	measurements map[string]inspectionMeasurement
	valid        bool
}

func (i *Inspection) Proof(paths []string) (*InspectionProof, error) {
	if _, _, err := i.Selection(paths); err != nil {
		return nil, err
	}
	p := &InspectionProof{options: i.options, related: i.related, paths: slices.Clone(paths), measurements: map[string]inspectionMeasurement{}, valid: true}
	seen := map[string]bool{}
	for _, path := range paths {
		if seen[path] {
			continue
		}
		seen[path] = true
		p.proofs = append(p.proofs, i.proofs[path])
		if real := i.options.Links.Real(path); real != path {
			p.proofs = append(p.proofs, i.proofs[real])
		}
		for _, location := range i.report.Locations {
			if location.Path == path {
				p.measurements[path] = inspectionMeasurement{*location.Bytes, *location.Alloc}
				break
			}
		}
	}
	return p, nil
}

func (p *InspectionProof) Paths() []string {
	if p == nil {
		return nil
	}
	return slices.Clone(p.paths)
}

func (p *InspectionProof) Refresh(ctx context.Context) (*Inspection, error) {
	if p == nil || !p.valid {
		return nil, errors.New("application review has no owned measurement proof")
	}
	if err := p.related.Revalidate(ctx); err != nil {
		return nil, err
	}
	for _, proof := range p.proofs {
		if err := proof.Revalidate(ctx); err != nil {
			return nil, err
		}
	}
	catalogue, err := p.related.catalogue.source.Read(ctx)
	if err != nil {
		return nil, err
	}
	selected := map[string]bool{}
	for _, path := range p.paths {
		selected[path] = true
	}
	var fresh *Inspection
	if p.related.absent != nil {
		fresh, err = inspectAbsentApplication(ctx, p.options, *p.related.absent, catalogue, selected, nil)
	} else {
		fresh, err = inspectApplication(ctx, p.options, p.related.bundle, catalogue, selected, nil)
	}
	if err != nil {
		return nil, err
	}
	if _, _, err := fresh.Selection(p.paths); err != nil {
		return nil, err
	}
	for _, location := range fresh.report.Locations {
		if expected, ok := p.measurements[location.Path]; ok {
			if location.Bytes == nil || location.Alloc == nil || *location.Bytes != expected.bytes || *location.Alloc != expected.alloc {
				return nil, errors.New("application files changed since this review: inspect the app again")
			}
		}
	}
	return fresh, nil
}

func (p *InspectionProof) RetainedBytes() uint64 {
	if p == nil {
		return 0
	}
	bytes := uint64(4 << 20)
	for _, proof := range p.related.nativeHosts {
		bytes += proof.manifest.RetainedBytes() + proof.program.RetainedBytes() + 128
	}
	for _, proof := range p.related.containers {
		bytes += proof.container.RetainedBytes() + proof.metadata.RetainedBytes() + 128
	}
	for _, proof := range p.related.launchAgents {
		bytes += proof.retainedBytes()
	}
	for _, proof := range p.related.historicalLaunchAgents {
		bytes += proof.configuration.RetainedBytes() + 128
	}
	if p.related.absent != nil {
		bytes += p.related.absent.RetainedBytes()
	}
	for _, proof := range p.proofs {
		bytes += proof.RetainedBytes() + 128
	}
	return bytes
}
