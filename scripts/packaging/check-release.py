"""Check both release profiles before GoReleaser archives them."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def extract(source, cpu, target):
    subprocess.run(["lipo", source, "-thin", cpu, "-output", target], check=True)
    return target.read_bytes()


def check(app, cli):
    contents = app / "Contents"
    desktop = contents / "MacOS/EbbDesktop"
    helper = contents / "Helpers/ebb"
    files = [p for p in contents.rglob("*") if p.is_file()]
    for path in files:
        require(path in (desktop, helper) or not os.access(path, os.X_OK),
                f"Unexpected executable inside ebb.app: {path}")
        require(not any(part.endswith((".dSYM", ".swiftmodule", ".xctest", ".framework", ".dylib",
                                       ".js", ".css", ".woff2", ".map"))
                        for part in path.relative_to(contents).parts), f"Unexpected distribution file: {path}")
    resources = sum(p.stat().st_size for p in files if p not in (desktop, helper))
    shell = Path("internal/server/assets/dist/index.html").read_bytes()
    require(shell, "Missing web frontend for the standalone CLI")
    rows = ["### ebb release sizes (decimal MB, before notarization)", "",
            "| CPU | Swift | App helper | App total | Standalone CLI with web UI |",
            "| --- | ---: | ---: | ---: | ---: |"]
    with tempfile.TemporaryDirectory(prefix="ebb-size-") as scratch:
        target = Path(scratch) / "slice"
        for cpu in ("arm64", "x86_64"):
            ui = extract(desktop, cpu, target)
            engine = extract(helper, cpu, target)
            metadata = subprocess.check_output(["go", "version", "-m", target], text=True)
            tags = {tag for flag in metadata.split() if flag.startswith("-tags=") for tag in flag[6:].split(",")}
            require({"ebb_native", "nethttpomithttp2"} <= tags, f"{cpu} helper lacks the native build tags")
            standalone = extract(cli, cpu, target)
            require(shell in standalone, f"{cpu} standalone CLI has no matching web UI")
            require(shell not in engine and shell not in ui, f"{cpu} app embeds the browser UI")
            require(all(marker not in ui for marker in (b"EbbDesktopTests", b"EbbNativeSmoke", b"EbbBenchmark")),
                    f"{cpu} desktop includes test or benchmark targets")
            sizes = [len(ui), len(engine), len(ui) + len(engine) + resources, len(standalone)]
            rows.append(f"| {cpu} | " + " | ".join(f"{size / 1_000_000:.2f}" for size in sizes) + " |")
    return "\n".join(rows)


if __name__ == "__main__":
    report = check(Path(sys.argv[1]), Path(sys.argv[2]))
    print(report)
    if summary := os.getenv("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as output:
            print(report, file=output)
