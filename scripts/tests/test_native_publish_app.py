#!/usr/bin/env python3
import fcntl
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("native_publish", ROOT / "scripts/native-publish-app.py")
PUBLISH = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PUBLISH)


def bundle(path, version="1.0.0", identifier="com.example.ebb-owned-publish"):
    for directory in ["MacOS", "Helpers", "Resources"]:
        (path / "Contents" / directory).mkdir(parents=True, exist_ok=True)
    for target in ["MacOS/EbbDesktop", "Helpers/ebb"]:
        shutil.copyfile("/usr/bin/true", path / "Contents" / target)
        (path / "Contents" / target).chmod(0o755)
    (path / "Contents/Resources/AppIcon.icns").write_bytes(b"owned icon fixture")
    info = {"CFBundleIdentifier": identifier, "CFBundleName": "Owned Fixture", "CFBundleExecutable": "EbbDesktop", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version, "CFBundleVersion": "1"}
    (path / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
    sign(path)


def sign(path):
    for target in [path / "Contents/Helpers/ebb", path]:
        subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", str(target)], check=True, capture_output=True)


@unittest.skipUnless(sys.platform == "darwin", "macOS atomic rename/signature checks")
class PublicationTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="ebb-publish-owned-")
        self.root = Path(self.temporary.name).resolve()
        self.target = self.root / "Owned.app"
        self.stage = self.root / ".ebb-native-stage.owned" / "Owned.app"
        self.manifest = self.stage.parent / "destination.json"
        self.stage.parent.mkdir()
        bundle(self.stage, "2.0.0")

    def tearDown(self):
        self.temporary.cleanup()

    def test_first_publication_uses_exclusive_move_and_verified_bytes(self):
        before = PUBLISH.fingerprint(self.stage)
        PUBLISH.capture(self.target, self.manifest)
        result = PUBLISH.publish(self.stage, self.target, self.manifest)
        self.assertFalse(result["atomicExchange"])
        self.assertEqual(PUBLISH.fingerprint(self.target), before)
        self.assertFalse(self.stage.exists())

    def test_exchange_preserves_old_open_descriptor_and_retains_old_bundle_until_cleanup(self):
        bundle(self.target)
        previous = PUBLISH.fingerprint(self.target)
        PUBLISH.capture(self.target, self.manifest)
        with (self.target / "Contents/MacOS/EbbDesktop").open("rb") as old:
            old_bytes = hashlib.sha256(old.read()).hexdigest()
            result = PUBLISH.publish(self.stage, self.target, self.manifest)
            old.seek(0)
            self.assertEqual(hashlib.sha256(old.read()).hexdigest(), old_bytes)
            self.assertNotEqual(os.fstat(old.fileno()).st_ino, (self.target / "Contents/MacOS/EbbDesktop").stat().st_ino)
            self.assertEqual(PUBLISH.fingerprint(self.stage), previous)
            shutil.rmtree(self.stage)
            old.seek(0)
            self.assertEqual(hashlib.sha256(old.read()).hexdigest(), old_bytes)
        self.assertTrue(result["atomicExchange"])
        self.assertFalse(self.stage.exists())
        self.assertEqual(plistlib.loads((self.target / "Contents/Info.plist").read_bytes())["CFBundleShortVersionString"], "2.0.0")

    def test_changed_destination_is_not_overwritten(self):
        bundle(self.target)
        PUBLISH.capture(self.target, self.manifest)
        (self.target / "Contents/Resources/AppIcon.icns").write_bytes(b"new owned icon")
        sign(self.target)
        changed = PUBLISH.fingerprint(self.target)
        with self.assertRaises(PUBLISH.PublishError):
            PUBLISH.publish(self.stage, self.target, self.manifest)
        self.assertEqual(PUBLISH.fingerprint(self.target), changed)
        self.assertTrue(self.stage.exists())

    def test_invalid_prepared_signature_leaves_target_unchanged(self):
        bundle(self.target)
        PUBLISH.capture(self.target, self.manifest)
        previous = PUBLISH.fingerprint(self.target)
        (self.stage / "Contents/Resources/AppIcon.icns").write_bytes(b"unsigned change")
        with self.assertRaises(subprocess.CalledProcessError):
            PUBLISH.publish(self.stage, self.target, self.manifest)
        self.assertEqual(PUBLISH.fingerprint(self.target), previous)

    def test_running_desktop_and_helper_refuse_before_exchange(self):
        bundle(self.target)
        PUBLISH.capture(self.target, self.manifest)
        previous = PUBLISH.fingerprint(self.target)
        for executable in ["MacOS/EbbDesktop", "Helpers/ebb"]:
            with self.subTest(executable=executable), mock.patch.object(PUBLISH.subprocess, "check_output", return_value=str(self.target / "Contents" / executable) + "\n"):
                with self.assertRaises(PUBLISH.PublishError):
                    PUBLISH.publish(self.stage, self.target, self.manifest)
            self.assertEqual(PUBLISH.fingerprint(self.target), previous)

    def test_failed_inventory_is_fail_closed(self):
        with mock.patch.object(PUBLISH.subprocess, "check_output", side_effect=subprocess.CalledProcessError(7, ["ps"])):
            with self.assertRaises(PUBLISH.PublishError):
                PUBLISH.require_closed(self.target)

    def test_post_exchange_verification_failure_restores_the_old_bundle(self):
        bundle(self.target)
        previous = PUBLISH.fingerprint(self.target)
        incoming = PUBLISH.fingerprint(self.stage)
        PUBLISH.capture(self.target, self.manifest)
        real_verify = PUBLISH.verify
        def verify(path):
            if path == self.target:
                raise PUBLISH.PublishError("owned injected post-exchange failure")
            real_verify(path)
        with mock.patch.object(PUBLISH, "verify", side_effect=verify):
            with self.assertRaises(PUBLISH.PublishError):
                PUBLISH.publish(self.stage, self.target, self.manifest)
        self.assertEqual(PUBLISH.fingerprint(self.target), previous)
        self.assertEqual(PUBLISH.fingerprint(self.stage), incoming)
        real_verify(self.target)

    def test_symlink_destination_and_concurrent_publisher_are_refused(self):
        self.target.symlink_to(self.stage, target_is_directory=True)
        with self.assertRaises(PUBLISH.PublishError):
            PUBLISH.capture(self.target, self.manifest)
        self.target.unlink(); PUBLISH.capture(self.target, self.manifest)
        with (self.root / ".ebb-native-publish.lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with self.assertRaises(BlockingIOError):
                PUBLISH.publish(self.stage, self.target, self.manifest)
        lock_path = self.root / ".ebb-native-publish.lock"
        lock_path.unlink(); os.mkfifo(lock_path, 0o600)
        with self.assertRaises(PUBLISH.PublishError):
            PUBLISH.publish(self.stage, self.target, self.manifest)


@unittest.skipUnless(sys.platform == "darwin", "macOS packager integration")
class PackagerTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="ebb-package-owned-")
        self.root = Path(self.temporary.name).resolve()
        for directory in ["scripts", "packaging", "assets/brand", "mock-bin", "swift-bin"]:
            (self.root / directory).mkdir(parents=True)
        for name in ["native-app.sh", "native-publish-app.py", "macapp.sh"]:
            shutil.copy2(ROOT / "scripts" / name, self.root / "scripts" / name)
        (self.root / "packaging/SparklePublicKey").write_text("fixture-public-key\n")
        (self.root / "scripts/embed-sparkle.sh").write_text('test "$3" = "$EBB_NATIVE_RELEASE_ARCH"\n')
        shutil.copy2(ROOT / "packaging/NativeInfo.plist", self.root / "packaging/NativeInfo.plist")
        shutil.copy2(ROOT / "packaging/AppIcon.json", self.root / "packaging/AppIcon.json")
        shutil.copy2(ROOT / "assets/brand/icon-spectrum-1024.png", self.root / "assets/brand/icon-spectrum-1024.png")
        (self.root / "assets/brand/ebb-spectrum.icns").write_bytes(b"owned icon")
        shutil.copyfile("/usr/bin/true", self.root / "swift-bin/EbbDesktop")
        (self.root / "swift-bin/EbbDesktop").chmod(0o755)
        self.target = self.root / "dist/native-refined/ebb Refined.app"
        bundle(self.target, "0.8.31", "com.doguyilmaz.ebb.desktop.refined")
        self.previous = PUBLISH.fingerprint(self.target)
        self.env = os.environ.copy()
        self.env.update(PATH=str(self.root / "mock-bin") + ":/usr/bin:/bin:/usr/sbin:/sbin", EBB_NATIVE_VARIANT="refined", EBB_NATIVE_BUILD_JOBS="1", EBB_NATIVE_PREPARE_ONLY="0", EBB_PACKAGE_FIXTURE_ROOT=str(self.root), PYTHONDONTWRITEBYTECODE="1")
        self.tool("swift", '''if [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = swift ]; then exit 17; fi
if [ -n "${EBB_NATIVE_RELEASE_ARCH-}" ]; then
  case " $* " in *" --arch $EBB_NATIVE_RELEASE_ARCH "*) ;; *) exit 25 ;; esac
fi
case " $* " in *" --show-bin-path "*) printf '%s\\n' "$EBB_PACKAGE_FIXTURE_ROOT/swift-bin" ;; *) touch "$EBB_PACKAGE_FIXTURE_ROOT/swift-started" ;; esac''')
        self.tool("go", '''if [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = go ]; then exit 18; fi
if [ "$*" = "list -m" ]; then echo github.com/example/ebb; exit 0; fi
if [ "$*" = "env GOARCH" ]; then echo arm64; exit 0; fi
if [ -n "${EBB_NATIVE_UNIVERSAL_HELPER-}" ] || [ "${EBB_NATIVE_INCLUDE_TOOLS-}" = 1 ]; then
  case " $* " in *" -tags ebb_native,nethttpomithttp2 "*" ./cmd/ebb ") ;; *) exit 23 ;; esac
else
  case " $* " in *" -tags ebb_desktop "*" ./cmd/ebb-desktop ") ;; *) exit 24 ;; esac
fi
echo "$GOARCH" >> "$EBB_PACKAGE_FIXTURE_ROOT/helper-arches"
while [ "$#" -gt 0 ]; do if [ "$1" = -o ]; then output=$2; shift 2; else shift; fi; done
/bin/cp /usr/bin/true "$output"
touch "$EBB_PACKAGE_FIXTURE_ROOT/go-finished"''')
        self.tool("ps", '''if [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = inventory ]; then exit 7; fi
if [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = busy ] || { [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = late-busy ] && [ -f "$EBB_PACKAGE_FIXTURE_ROOT/go-finished" ]; }; then
  printf '%s\\n' "$EBB_PACKAGE_FIXTURE_ROOT/dist/native-refined/ebb Refined.app/Contents/MacOS/EbbDesktop"
fi''')
        self.tool("codesign", '''if [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = sign ]; then exit 19; fi
exec /usr/bin/codesign "$@"''')
        self.tool("xcrun", '''if [ "$1" = strip ]; then
  test "$2" = -x
  case "$3" in */.ebb-native-stage.*/ebb.app/Contents/MacOS/EbbDesktop) ;; *) exit 21 ;; esac
  touch "$EBB_PACKAGE_FIXTURE_ROOT/stripped"
  if [ "${EBB_PACKAGE_FIXTURE_FAIL-}" = strip ]; then exit 22; fi
fi
if [ "$*" = "--sdk macosx --show-sdk-version" ] && [ -z "${EBB_TEST_REAL_SDK-}" ]; then
  echo 15.5
  exit 0
fi
exec /usr/bin/xcrun "$@"''')

    def tearDown(self):
        self.temporary.cleanup()

    def tool(self, name, source):
        path = self.root / "mock-bin" / name
        path.write_text("#!/bin/sh\nset -eu\n" + source + "\n"); path.chmod(0o700)

    def run_package(self, failure=None, prepare=False):
        environment = self.env.copy()
        if failure:
            environment["EBB_PACKAGE_FIXTURE_FAIL"] = failure
        environment["EBB_NATIVE_PREPARE_ONLY"] = "1" if prepare else "0"
        return subprocess.run(["/bin/bash", "scripts/native-app.sh", "0.8.32", "278"], cwd=self.root, env=environment, capture_output=True, text=True, timeout=20)

    def test_success_publishes_a_complete_signed_version(self):
        result = self.run_package()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        info = plistlib.loads((self.target / "Contents/Info.plist").read_bytes())
        self.assertEqual(info["CFBundleShortVersionString"], "0.8.32")
        self.assertEqual(info["CFBundleIdentifier"], "com.doguyilmaz.ebb.desktop.refined")
        PUBLISH.verify(self.target)
        self.assertEqual(list(self.target.parent.glob(".ebb-native-stage.*")), [])

    def test_distribution_keeps_ebb_identity_while_local_build_is_separate(self):
        self.env["EBB_NATIVE_VARIANT"] = "default"
        result = self.run_package()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        local = self.root / "dist/native/ebb.app/Contents/Info.plist"
        self.assertEqual(plistlib.loads(local.read_bytes())["CFBundleIdentifier"], "com.doguyilmaz.ebb.desktop")
        self.assertFalse((self.root / "stripped").exists())
        self.assertNotIn("CFBundleIconName", plistlib.loads(local.read_bytes()))
        self.assertTrue(plistlib.loads(local.read_bytes())["EbbDesktopEngine"])
        self.assertNotIn("SUFeedURL", plistlib.loads(local.read_bytes()))

        self.tool("lipo", 'test "$1" = -archs && echo "$EBB_TEST_ARCH"')
        self.env["EBB_TEST_REAL_SDK"] = "1"
        def package(cpu):
            return subprocess.run(["/bin/bash", "scripts/macapp.sh", "0.3.1", "/usr/bin/true", cpu],
                                  cwd=self.root, env=self.env, capture_output=True, text=True, timeout=20)
        for cpu, arch in [("arm64", "arm64"), ("amd64", "x86_64")]:
            self.env["EBB_TEST_ARCH"] = arch
            result = package(cpu)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            app = self.root / "dist/macapp" / cpu / "ebb.app"
            info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
            self.assertEqual(info["CFBundleIdentifier"], "com.doguyilmaz.ebb")
            self.assertEqual(info["CFBundleExecutable"], "EbbDesktop")
            self.assertNotIn("EbbDesktopEngine", info)
            self.assertEqual(info["SUFeedURL"], f"https://github.com/example/ebb/releases/latest/download/ebb-macos-{arch}.xml")
            self.assertEqual(info["SUPublicEDKey"], "fixture-public-key")
            self.assertEqual(info["SUScheduledCheckInterval"], 3600)
            for key in ["SUEnableAutomaticChecks", "SURequireSignedFeed", "SUVerifyUpdateBeforeExtraction", "SURequireFeedBundleIdentifier"]:
                self.assertIs(info[key], True)
            self.assertIs(info["SUAllowsAutomaticUpdates"], False)
            self.assertTrue(os.access(app / "Contents/Helpers/ebb", os.X_OK))
            self.assertTrue((self.root / "stripped").exists())
            PUBLISH.verify(app)
        self.assertNotEqual(package("arm64").returncode, 0)
        self.assertNotEqual(package("universal").returncode, 0)
        self.assertTrue((self.root / "dist/macapp/arm64/ebb.app").is_dir())
        self.assertEqual((self.root / "helper-arches").read_text().splitlines(), ["arm64", "arm64", "amd64"])
        self.assertEqual((self.root / "swift-bin/EbbDesktop").read_bytes(), Path("/usr/bin/true").read_bytes())
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-version"], text=True)
        if int(sdk.split(".")[0]) >= 26 and subprocess.run(["xcrun", "--find", "actool"], capture_output=True).returncode == 0:
            self.assertEqual(info["CFBundleIconName"], "AppIcon")
            self.assertIn("Resources/Assets.car", PUBLISH.fingerprint(app)["files"])
        PUBLISH.verify(app)

    def test_direct_release_selects_matching_swift_and_go_architectures(self):
        self.env.update(EBB_NATIVE_VARIANT="default", EBB_NATIVE_RELEASE="1")
        self.tool("lipo", 'test "$1" = -archs && echo "$EBB_NATIVE_RELEASE_ARCH"')
        for arch in ["arm64", "x86_64"]:
            self.env["EBB_NATIVE_RELEASE_ARCH"] = arch
            result = self.run_package()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            app = self.root / f"dist/native-release/0.8.32-278-{arch}/ebb.app"
            info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
            self.assertTrue(info["EbbDesktopEngine"])
            self.assertTrue(info["EbbToolsURL"].endswith("/releases/latest"))
            PUBLISH.verify(app)
        self.assertEqual((self.root / "helper-arches").read_text().splitlines(), ["arm64", "amd64"])
        self.env["EBB_NATIVE_RELEASE_ARCH"] = "unknown"
        self.assertEqual(self.run_package().returncode, 2)

    def test_strip_failure_stops_before_publishing(self):
        self.env.update(EBB_NATIVE_VARIANT="default", EBB_NATIVE_RELEASE="1")
        result = self.run_package("strip")
        self.assertEqual(result.returncode, 22, result.stdout + result.stderr)
        self.assertFalse((self.root / "dist/native-release/0.8.32-278-arm64/ebb.app").exists())

    def test_dmg_stages_only_the_requested_architecture_and_preserves_the_source(self):
        app = self.root / "Universal.app"
        bundle(app)
        desktop = app / "Contents/MacOS/EbbDesktop"
        helper = app / "Contents/Helpers/ebb"
        source = self.root / "main.c"
        source.write_text("int main(void) { return 0; }\n")
        subprocess.run(["xcrun", "clang", "-arch", "arm64", "-arch", "x86_64",
                        "-mmacosx-version-min=12.0", source, "-o", desktop], check=True)
        shutil.copyfile(desktop, helper)
        sign(app)
        original = PUBLISH.fingerprint(app)
        # Use real signature verification and thinning, with no signing key or mount.
        self.tool("codesign", '''if [ "$1" = -dvv ]; then
  echo "Authority=Developer ID Application: Test"
  echo "TeamIdentifier=ABCDEFGHIJ"
  echo "flags=0x10000(runtime)"
  echo "Timestamp=test"
  exit 0
fi
exec /usr/bin/codesign "$@"''')
        self.tool("hdiutil", '''test "$1" = create
while [ "$1" != -srcfolder ]; do shift; done
test "$(readlink "$2/Applications")" = /Applications
for bin in MacOS/EbbDesktop Helpers/ebb; do
  test "$(lipo -archs "$2/ebb.app/Contents/$bin")" = "$EXPECTED_ARCH"
done
exit 42''')
        self.env["EBB_NATIVE_SIGN_IDENTITY"] = "test"
        script = ROOT / "scripts/packaging/make-dmg.sh"
        for arch, status in [("arm64", 42), ("x86_64", 42), ("unknown", 2)]:
            with self.subTest(arch=arch):
                result = subprocess.run(["/bin/bash", script, "--arch", arch, app], capture_output=True,
                                        env=dict(self.env, EXPECTED_ARCH=arch), timeout=20)
                self.assertEqual(result.returncode, status, result.stderr)
                self.assertEqual(PUBLISH.fingerprint(app), original)

    def test_compiler_go_and_signing_failures_preserve_the_old_target_and_clean_staging(self):
        for failure in ["swift", "go", "sign"]:
            with self.subTest(failure=failure):
                result = self.run_package(failure)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(PUBLISH.fingerprint(self.target), self.previous)
                PUBLISH.verify(self.target)
                self.assertEqual(list(self.target.parent.glob(".ebb-native-stage.*")), [])

    def test_running_target_and_inventory_failure_stop_before_build(self):
        for failure in ["busy", "inventory"]:
            with self.subTest(failure=failure):
                result = self.run_package(failure)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse((self.root / "swift-started").exists())
                self.assertEqual(PUBLISH.fingerprint(self.target), self.previous)

    def test_target_opened_during_build_keeps_the_old_app_and_retains_the_signed_preparation(self):
        result = self.run_package("late-busy")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(PUBLISH.fingerprint(self.target), self.previous)
        stages = list(self.target.parent.glob(".ebb-native-stage.*"))
        self.assertEqual(len(stages), 1)
        PUBLISH.verify(stages[0] / self.target.name)

    def test_prepare_only_can_build_while_the_normal_target_is_open(self):
        result = self.run_package("busy", prepare=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(PUBLISH.fingerprint(self.target), self.previous)
        prepared = self.target.parent / "Prepared/0.8.32-278" / self.target.name
        PUBLISH.verify(prepared)
        self.assertEqual(plistlib.loads((prepared / "Contents/Info.plist").read_bytes())["CFBundleVersion"], "278")


if __name__ == "__main__":
    unittest.main(verbosity=2)
