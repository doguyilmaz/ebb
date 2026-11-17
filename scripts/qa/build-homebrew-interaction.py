#!/usr/bin/env python3
"""Link the real debug UI with an injected Homebrew fixture; never edit production entry points."""
import argparse
from pathlib import Path
import plistlib
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--scratch-path", required=True)
parser.add_argument("--output", required=True)
args = parser.parse_args()
repo = Path(__file__).resolve().parents[2]
scratch = Path(args.scratch_path).resolve(strict=True)
debug = scratch / "arm64-apple-macosx/debug"
output = Path(args.output).resolve()
assert not output.exists(), "Keep previous QA artifacts; choose a new destination"
assert output.suffix == ".app"
objects = []
for target in ["EbbDesktop", "EbbRuntime", "EbbCore", "CEbbProcess"]:
    values = sorted((debug / (target + ".build")).glob("*.o"))
    assert values, "Build EbbDesktop in debug before linking the fixture"
    objects.extend(p for p in values if p.name != "EbbDesktopApp.swift.o")
sources = sorted((repo / "macos/InteractionFixtures/Homebrew").glob("*.swift"))
output.parent.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix=".ebb-brew-fixture-", dir=output.parent) as staging:
    bundle = Path(staging) / output.name
    binary = bundle / "Contents/MacOS/HomebrewInteraction"
    binary.parent.mkdir(parents=True)
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6", "-g", "-module-name", "HomebrewInteraction",
               "-I", str(debug / "Modules"), "-I", str(debug / "CEbbProcess.build"),
               "-Xcc", "-I" + str(repo / "macos/Sources/CEbbProcess/include"),
               *map(str, sources), *map(str, objects), "-o", str(binary)]
    result = subprocess.run(command)
    if result.returncode:
        raise SystemExit(result.returncode)
    info = {"CFBundleExecutable": binary.name, "CFBundleIdentifier": "com.doguyilmaz.ebb.brewinteraction.qa",
            "CFBundleName": "ebb Homebrew Interaction QA", "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "0.8.139", "CFBundleVersion": "385",
            "NSHighResolutionCapable": True, "LSEnvironment": {"EBB_SANDBOX": "1"}}
    (bundle / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
    subprocess.run(["codesign", "--force", "--sign", "-", str(bundle)], check=True)
    subprocess.run(["codesign", "--verify", "--strict", "--deep", str(bundle)], check=True)
    bundle.rename(output)
print(output)
