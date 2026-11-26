package apps

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
)

func relatedFingerprint(candidates RelatedCandidates) [32]byte {
	data, _ := json.Marshal(struct {
		Locations []RelatedLocation
		Complete  bool
		Signature AppSignature
		Absent    bool
	}{candidates.Locations, candidates.Complete, candidates.signature, candidates.absent != nil})
	digest := sha256.New()
	digest.Write(data)
	for _, proof := range candidates.nativeHosts {
		digest.Write(proof.digest[:])
	}
	for _, proof := range candidates.containers {
		digest.Write(proof.digest[:])
	}
	for _, proof := range candidates.launchAgents {
		digest.Write(proof.digest[:])
	}
	var result [32]byte
	copy(result[:], digest.Sum(nil))
	return result
}

func (candidates RelatedCandidates) Revalidate(ctx context.Context) error {
	if !candidates.valid || relatedFingerprint(candidates) != candidates.fingerprint {
		return errors.New("related-file evidence did not come from an unchanged owned discovery")
	}
	for _, proof := range candidates.nativeHosts {
		if err := proof.revalidate(ctx); err != nil {
			return err
		}
	}
	for _, proof := range candidates.containers {
		if err := proof.revalidate(ctx); err != nil {
			return err
		}
	}
	for _, proof := range candidates.launchAgents {
		if err := proof.revalidate(ctx); err != nil {
			return err
		}
	}
	catalogue, err := candidates.catalogue.source.Read(ctx)
	if err != nil {
		return err
	}
	if catalogue.fingerprint != candidates.catalogue.digest || catalogue.Complete != candidates.catalogue.complete {
		return errors.New("installed applications changed: inspect the app again")
	}
	current, err := discoverRelated(ctx, candidates.home, candidates.sharedLaunchAgents, candidates.systemLaunchDaemons, candidates.bundle, catalogue, candidates.absent)
	if err != nil {
		return err
	}
	if current.resolvedHome != candidates.resolvedHome || current.homeStamp != candidates.homeStamp || current.fingerprint != candidates.fingerprint {
		return errors.New("related app locations changed: inspect the app again")
	}
	return nil
}
