#!/usr/bin/env python3
"""Link the real debug UI with an isolated fixture; never edit production entry points."""
import argparse
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--fixture", choices=["Homebrew", "Duplicates"], default="Homebrew")
parser.add_argument("--scratch-path", required=True)
parser.add_argument("--output", required=True)
parser.add_argument("--version", default="0.8.139")
parser.add_argument("--build", type=int, default=385)
args = parser.parse_args()
if not re.fullmatch(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", args.version) or args.build < 0:
    parser.error("Use MAJOR.MINOR.PATCH and a nonnegative integer build number")
repo = Path(__file__).resolve().parents[2]
scratch = Path(args.scratch_path).resolve(strict=True)
debug = scratch / "arm64-apple-macosx/debug"
output = Path(args.output).resolve()
assert not output.exists(), "Keep previous QA artifacts; choose a new destination"
assert output.suffix == ".app"
objects = []
shipping_entry_points = {"EbbDesktopApp.swift.o", "EbbDesktopEntryPoint.swift.o"}
for target in ["EbbDesktop", "EbbRuntime", "EbbCore", "CEbbProcess"]:
    values = sorted((debug / (target + ".build")).glob("*.o"))
    assert values, "Build EbbDesktop in debug before linking the fixture"
    objects.extend(p for p in values if target != "EbbDesktop" or p.name not in shipping_entry_points)
sources = sorted((repo / "macos/InteractionFixtures" / args.fixture).glob("*.swift"))
name = "HomebrewInteraction" if args.fixture == "Homebrew" else "DuplicateInteraction"
output.parent.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix=".ebb-native-fixture-", dir=output.parent) as staging:
    bundle = Path(staging) / output.name
    binary = bundle / "Contents/MacOS" / name
    binary.parent.mkdir(parents=True)
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6", "-g", "-module-name", name,
               "-I", str(debug / "Modules"), "-I", str(debug / "CEbbProcess.build"),
               "-Xcc", "-I" + str(repo / "macos/Sources/CEbbProcess/include"),
               *map(str, sources), *map(str, objects), "-o", str(binary)]
    result = subprocess.run(command)
    if result.returncode:
        raise SystemExit(result.returncode)
    info = {"CFBundleExecutable": binary.name, "CFBundleIdentifier": "com.doguyilmaz.ebb." + ("brewinteraction" if args.fixture == "Homebrew" else "duplicateinteraction") + ".qa",
            "CFBundleName": "ebb " + args.fixture + " Interaction QA", "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": args.version, "CFBundleVersion": str(args.build),
            "NSHighResolutionCapable": True, "LSEnvironment": {"EBB_SANDBOX": "1"}}
    (bundle / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
    subprocess.run(["codesign", "--force", "--sign", "-", str(bundle)], check=True)
    subprocess.run(["codesign", "--verify", "--strict", "--deep", str(bundle)], check=True)
    bundle.rename(output)
print(output)
