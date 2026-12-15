#!/usr/bin/env python3
"""Capture/publish owned local macOS build outputs without truncating a live bundle."""
import argparse
import ctypes
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import stat
import subprocess
import sys


class PublishError(RuntimeError):
    pass


def fingerprint(bundle):
    if not bundle.exists() and not bundle.is_symlink():
        return None
    if bundle.is_symlink() or not bundle.is_dir():
        raise PublishError("The destination must be a real app directory.")
    identity = bundle.stat()
    files = {}
    resources = ["Resources/AppIcon.icns"]
    if os.path.lexists(bundle / "Contents/Resources/Assets.car"):
        resources.append("Resources/Assets.car")
    for relative in ["Info.plist", "MacOS/EbbDesktop", "Helpers/ebb", *resources, "_CodeSignature/CodeResources"]:
        path = bundle / "Contents" / relative
        for parent in [path, *path.parents]:
            if parent == bundle:
                break
            if parent.is_symlink():
                raise PublishError("Build output contains an unexpected symbolic link.")
        descriptor = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        try:
            before = os.fstat(descriptor)
            if not stat.S_ISREG(before.st_mode) or before.st_size > 256 * 1024 * 1024:
                raise PublishError("Build output contains an unsupported file.")
            digest, count = hashlib.sha256(), 0
            while True:
                data = os.read(descriptor, 1024 * 1024)
                if not data:
                    break
                count += len(data)
                if count > 256 * 1024 * 1024:
                    raise PublishError("Build output grew beyond its limit.")
                digest.update(data)
            after = os.fstat(descriptor)
            if (before.st_size, before.st_mtime_ns, before.st_ino) != (after.st_size, after.st_mtime_ns, after.st_ino):
                raise PublishError("Build output changed while being checked.")
            files[relative] = digest.hexdigest()
        finally:
            os.close(descriptor)
    return {"device": identity.st_dev, "inode": identity.st_ino, "files": files}


def require_closed(bundle):
    try:
        commands = subprocess.check_output(["ps", "-axo", "comm="], text=True).splitlines()
    except (OSError, subprocess.CalledProcessError) as error:
        raise PublishError("Could not verify that the destination is closed.") from error
    roots = {str(bundle), str(bundle.resolve())}
    executables = {root + "/Contents/" + name for root in roots for name in ["MacOS/EbbDesktop", "Helpers/ebb"]}
    if any(command.strip() in executables for command in commands):
        raise PublishError("The destination app or its owned helper is running. The prepared bundle was retained.")


def verify(bundle):
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "--deep", str(bundle)], check=True, capture_output=True)


def rename(source, destination, flags):
    # Darwin SDK: AT_FDCWD=-2, RENAME_SWAP=2, RENAME_EXCL=4.
    if sys.platform != "darwin":
        raise PublishError("Atomic app publication requires macOS.")
    library = ctypes.CDLL(None, use_errno=True)
    function = library.renameatx_np
    function.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    function.restype = ctypes.c_int
    if function(-2, os.fsencode(source), -2, os.fsencode(destination), flags) != 0:
        code = ctypes.get_errno()
        raise OSError(code, os.strerror(code))


def capture(destination, manifest):
    value = {"destination": str(destination), "fingerprint": fingerprint(destination)}
    with manifest.open("x") as output:
        json.dump(value, output)
    return value


def publish(source, destination, manifest):
    expected = json.loads(manifest.read_text())
    if expected["destination"] != str(destination):
        raise PublishError("The prepared destination does not match its capture.")
    if source.parent.parent != destination.parent or not source.parent.name.startswith(".ebb-native-stage.") or source.name != destination.name:
        raise PublishError("Publication requires an owned sibling staging directory.")
    if source.is_symlink() or source.parent.is_symlink() or destination.parent.is_symlink():
        raise PublishError("Publication paths cannot be symbolic links.")
    lock_path = destination.parent / ".ebb-native-publish.lock"
    descriptor = os.open(lock_path, os.O_CREAT | os.O_RDWR | os.O_CLOEXEC | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        if not stat.S_ISREG(os.fstat(descriptor).st_mode):
            raise PublishError("The publication lock must be a regular file.")
        fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        candidate = fingerprint(source)
        verify(source)
        if fingerprint(destination) != expected["fingerprint"]:
            raise PublishError("The destination changed during the build. It was left unchanged.")
        require_closed(destination)
        if fingerprint(source) != candidate:
            raise PublishError("The prepared bundle changed during verification.")
        existed = expected["fingerprint"] is not None
        rename(source, destination, 2 if existed else 4)
        try:
            verify(destination)
            if fingerprint(destination) != candidate:
                raise PublishError("Published bytes do not match the verified bundle.")
        except Exception:
            # Only reverse our own move if nobody replaced or changed it.
            if fingerprint(destination) == candidate:
                rename(source, destination, 2) if existed else rename(destination, source, 4)
            raise
        return {"destination": str(destination), "previousBundleAt": str(source) if existed else None, "atomicExchange": existed, "signature": "passed", "fingerprint": candidate}
    finally:
        os.close(descriptor)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["capture", "publish"])
    parser.add_argument("--destination", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--source", type=Path)
    arguments = parser.parse_args()
    destination = arguments.destination.absolute()
    try:
        if arguments.action == "capture":
            result = capture(destination, arguments.manifest)
        else:
            if arguments.source is None:
                parser.error("--source is required for publication")
            result = publish(arguments.source.absolute(), destination, arguments.manifest)
        print(json.dumps(result))
    except (OSError, ValueError, PublishError, subprocess.CalledProcessError) as error:
        print("App publication stopped: " + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
