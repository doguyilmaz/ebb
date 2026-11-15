package apps

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/walk"
)

var ErrAppPresent = errors.New("this app or a related copy is present; refresh the app library")
var ErrAppAbsenceUnknown = errors.New("the app's current locations could not be verified; its data is kept")

// AbsentApplication binds one owned historical observation to fresh catalogue,
// parent, registered/indexed-location and current-account process checks. It is
// not a whole-disk uninstallation proof, data ownership or removal authority.
type AbsentApplication struct {
	observation PresenceObservation
	bundle      Bundle
	catalogue   CatalogueProof
	parent      walk.InspectionLocation
	env         sys.Env
	valid       bool
	owner       func() error
	expires     time.Time
}

// BindOwner can only narrow a private proof to one expiring helper owner. The
// callback must be concurrency-safe, cheap and perform no filesystem I/O. It is
// checked at every namespace guard, including each selected execution item.
// A bound proof cannot be rebound; public JSON carries neither guard.
func (absent AbsentApplication) BindOwner(expires time.Time, validate func() error) (AbsentApplication, error) {
	if !absent.valid || absent.env == nil || absent.owner != nil || validate == nil || !absent.env.Now().Before(expires) {
		return AbsentApplication{}, ErrAppAbsenceUnknown
	}
	if err := validate(); err != nil {
		return AbsentApplication{}, err
	}
	absent.owner, absent.expires = validate, expires
	return absent, nil
}

func (observation PresenceObservation) VerifyAbsent(ctx context.Context, env sys.Env) (AbsentApplication, Catalogue, error) {
	if !observation.valid || len(observation.bundles) != 1 {
		return AbsentApplication{}, Catalogue{}, ErrAppAbsenceUnknown
	}
	bundle := observation.bundles[0]
	if bundle.Apple || bundle.SystemProtected || !bundleLike(bundle.BundleID) {
		return AbsentApplication{}, Catalogue{}, ErrAppAbsenceUnknown
	}
	catalogue, err := observation.source.Read(ctx)
	if err != nil {
		return AbsentApplication{}, Catalogue{}, err
	}
	proof := catalogue.Proof()
	if !proof.Complete() {
		return AbsentApplication{}, Catalogue{}, ErrAppAbsenceUnknown
	}
	changes, err := observation.Compare(ctx, catalogue)
	if err != nil {
		return AbsentApplication{}, Catalogue{}, err
	}
	if len(changes) != 1 || changes[0].Kind != "missing" {
		if len(changes) == 1 && changes[0].Kind == "unavailable" {
			return AbsentApplication{}, Catalogue{}, ErrAppAbsenceUnknown
		}
		return AbsentApplication{}, Catalogue{}, ErrAppPresent
	}
	parent, err := walk.ReadInspectionParent(ctx, filepath.Dir(bundle.Path))
	if err != nil {
		if ctx.Err() != nil {
			return AbsentApplication{}, Catalogue{}, ctx.Err()
		}
		return AbsentApplication{}, Catalogue{}, fmt.Errorf("%w: %v", ErrAppAbsenceUnknown, err)
	}
	matched := false
	for _, prior := range observation.directories {
		if prior.path == parent.Path() && parent.MatchesObject(prior.stamp.device, prior.stamp.inode) {
			matched = true
			break
		}
	}
	if !matched || parent.ResolvedPath() != filepath.Dir(bundle.stamp.resolved) {
		return AbsentApplication{}, Catalogue{}, ErrAppAbsenceUnknown
	}
	absent := AbsentApplication{observation: observation, bundle: bundle, catalogue: proof, parent: parent, env: env, valid: true}
	if err := absent.revalidateCatalogue(ctx, catalogue); err != nil {
		return AbsentApplication{}, Catalogue{}, err
	}
	return absent, catalogue, nil
}

func (absent AbsentApplication) Application() Bundle { return absent.bundle }

// CheckLocation is the cheap per-item namespace guard. A fresh review also
// requires Revalidate: this method alone grants no relationship/size proof.
func (absent AbsentApplication) CheckLocation(ctx context.Context) error {
	if !absent.valid {
		return ErrAppAbsenceUnknown
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	if absent.owner != nil {
		if !absent.env.Now().Before(absent.expires) {
			return ErrAppAbsenceUnknown
		}
		if err := absent.owner(); err != nil {
			return err
		}
	}
	if err := absent.parent.Revalidate(ctx); err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("%w: %v", ErrAppAbsenceUnknown, err)
	}
	for _, path := range []string{absent.bundle.Path, absent.bundle.stamp.resolved} {
		_, err := os.Lstat(path)
		if err == nil {
			return ErrAppPresent
		}
		if !errors.Is(err, os.ErrNotExist) {
			return ErrAppAbsenceUnknown
		}
	}
	return ctx.Err()
}

func (absent AbsentApplication) Revalidate(ctx context.Context) error {
	if !absent.valid {
		return ErrAppAbsenceUnknown
	}
	catalogue, err := absent.catalogue.source.Read(ctx)
	if err != nil {
		return err
	}
	return absent.revalidateCatalogue(ctx, catalogue)
}

// CheckRunningApplications is the per-item execution guard after the batch's
// fresh catalogue/index validation. It rechecks executable identities and the
// old namespace; it is not an atomic application-launch fence.
func (absent AbsentApplication) CheckRunningApplications(ctx context.Context) error {
	if err := absent.CheckLocation(ctx); err != nil {
		return err
	}
	if err := absent.checkProcesses(ctx); err != nil {
		return err
	}
	return absent.CheckLocation(ctx)
}

func (absent AbsentApplication) revalidateCatalogue(ctx context.Context, catalogue Catalogue) error {
	if err := absent.CheckLocation(ctx); err != nil {
		return err
	}
	proof := catalogue.Proof()
	if !proof.Complete() || proof.digest != absent.catalogue.digest {
		return errors.New("installed applications changed; check the leftover files again")
	}
	changes, err := absent.observation.Compare(ctx, catalogue)
	if err != nil {
		return err
	}
	if len(changes) != 1 || changes[0].Kind != "missing" {
		return ErrAppPresent
	}
	locations, err := sys.KnownApplicationLocations(ctx, absent.env, absent.bundle.BundleID)
	if err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("%w: %v", ErrAppAbsenceUnknown, err)
	}
	for _, path := range locations {
		// Only the selected old path has a verified, still-available historical
		// parent. Other unreachable registered/indexed copies stay uncertain.
		if relatedWithin(path, absent.bundle.Path) || relatedWithin(path, absent.bundle.stamp.resolved) {
			continue
		}
		if absent.inOwnTrash(ctx, path) {
			continue
		}
		if _, err := os.Lstat(path); err != nil {
			return ErrAppAbsenceUnknown
		}
		return ErrAppPresent
	}
	if err := absent.checkProcesses(ctx); err != nil {
		return err
	}
	return absent.CheckLocation(ctx)
}

func (absent AbsentApplication) inOwnTrash(ctx context.Context, path string) bool {
	trash := filepath.Join(absent.env.Home(), ".Trash")
	if path == trash || !relatedWithin(path, trash) {
		return false
	}
	parent, err := walk.ReadInspectionParent(ctx, trash)
	if err != nil {
		return false
	}
	info, err := os.Lstat(trash)
	if err != nil || !info.IsDir() || info.Mode()&os.ModeSymlink != 0 {
		return false
	}
	target, err := walk.ReadInspectionLocation(ctx, path)
	return err == nil && target.ResolvedPath() != parent.ResolvedPath() && relatedWithin(target.ResolvedPath(), parent.ResolvedPath()) && parent.Revalidate(ctx) == nil && target.Revalidate(ctx) == nil
}

func (absent AbsentApplication) checkProcesses(ctx context.Context) error {
	processes, err := sys.Processes(ctx, absent.env)
	if err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("%w: running application identities unavailable", ErrAppAbsenceUnknown)
	}
	if len(processes) > 65536 {
		return ErrAppAbsenceUnknown
	}
	seen := map[string]string{}
	processIdentifiers := map[[3]uint64]string{}
	textBytes := 0
	remainingMetadata := int64(16 << 20)
	reserve := func(bytes int64) bool {
		if bytes > remainingMetadata {
			return false
		}
		remainingMetadata -= bytes
		return true
	}
	for _, process := range processes {
		if err := ctx.Err(); err != nil {
			return err
		}
		textBytes += len(process.Executable)
		if !filepath.IsAbs(process.Executable) || filepath.Clean(process.Executable) != process.Executable || !utf8.ValidString(process.Executable) || strings.ContainsRune(process.Executable, 0) || len(process.Executable) > 4096 || textBytes > 16<<20 {
			return ErrAppAbsenceUnknown
		}
		if relatedWithin(process.Executable, absent.bundle.Path) || relatedWithin(process.Executable, absent.bundle.stamp.resolved) {
			return fmt.Errorf("Quit %s before reviewing its data", absent.bundle.Name)
		}
		for parent, steps := filepath.Dir(process.Executable), 0; parent != "/"; parent, steps = filepath.Dir(parent), steps+1 {
			if steps >= 256 {
				return ErrAppAbsenceUnknown
			}
			if !strings.EqualFold(filepath.Ext(parent), ".app") {
				continue
			}
			identifier, observed := seen[parent]
			if !observed {
				if len(seen) >= 1024 {
					return ErrAppAbsenceUnknown
				}
				info, statErr := os.Stat(parent)
				if statErr == nil {
					object, identityErr := identity(info)
					if identityErr != nil {
						return ErrAppAbsenceUnknown
					}
					if object.device == absent.bundle.stamp.directory.device && object.inode == absent.bundle.stamp.directory.inode {
						return fmt.Errorf("Quit %s before reviewing its data", absent.bundle.Name)
					}
					identifier, _ = readProcessBundleIdentifier(ctx, parent, reserve)
				}
				seen[parent] = identifier
			}
			if identifier == "" {
				var identityErr error
				identifier, identityErr = absent.runningProcessIdentifier(ctx, process, processIdentifiers)
				if identityErr != nil {
					if ctx.Err() != nil {
						return ctx.Err()
					}
					// An unidentified .app-shaped container is not evidence that
					// this selected app is running. Preserve uncertainty when its
					// historical bundle/display name matches, without treating a
					// shared executable name (Electron, node, etc.) as ownership.
					if absent.matchesAppName(parent) {
						return identityErr
					}
					continue
				}
			}
			if absent.matchesIdentifier(identifier) {
				return fmt.Errorf("Quit %s before reviewing its data", absent.bundle.Name)
			}
		}
	}
	return nil
}

func (absent AbsentApplication) matchesAppName(path string) bool {
	if strings.EqualFold(filepath.Base(path), filepath.Base(absent.bundle.Path)) {
		return true
	}
	name := strings.ToLower(strings.TrimSuffix(filepath.Base(path), filepath.Ext(path)))
	for _, known := range relatedNames(absent.bundle) {
		if name == known {
			return true
		}
	}
	return false
}

func (absent AbsentApplication) matchesIdentifier(identifier string) bool {
	id, selected := strings.ToLower(identifier), strings.ToLower(absent.bundle.BundleID)
	return id == selected || strings.HasPrefix(id, selected+".")
}

func (absent AbsentApplication) runningProcessIdentifier(ctx context.Context, process sys.ProcessIdentity, cache map[[3]uint64]string) (string, error) {
	key := [3]uint64{uint64(process.PID), process.Started, uint64(process.UID)}
	if id, ok := cache[key]; ok {
		return id, nil
	}
	id, err := sys.ProcessApplicationIdentifier(ctx, absent.env, process)
	if err != nil {
		if ctx.Err() != nil {
			return "", ctx.Err()
		}
		return "", fmt.Errorf("%w: a running app identity could not be verified", ErrAppAbsenceUnknown)
	}
	cache[key] = id
	return id, nil
}

func (absent AbsentApplication) RetainedBytes() uint64 {
	return presenceObservationBytes(absent.observation) + absent.parent.RetainedBytes() + 4096
}
