#!/usr/bin/env python3
"""Render the recorded comparison with matplotlib (no live measurements)."""
import json
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

repo = Path(__file__).resolve().parents[1]
report = json.loads((repo / "docs/benchmarks/native-2026-11-13.json").read_text())
rows = {row["kind"]: row for row in report["results"]}
panels = [
    ("Raw enumeration · one worker", [("go-bulk-enumeration", "Go + C"), ("swift-c-bulk-enumeration", "Swift + same C"), ("go-generic-enumeration", "Go generic")]),
    ("64 binary Info.plist files", [("plutil-process", "plutil processes"), ("foundation-in-process", "Foundation in process")]),
    ("Tree query / 26 KiB API", [("go-in-process-query-and-verify", "Go in process"), ("go-loopback-http-query-decode-and-verify", "Go loopback client"), ("swift-urlsession-http-query-decode-and-verify", "Native URLSession")]),
]
plt.rcParams.update({"svg.hashsalt": "ebb-native-comparison", "font.family": "DejaVu Sans", "font.size": 10, "axes.spines.top": False, "axes.spines.right": False})
fig, axes = plt.subplots(1, 3, figsize=(15, 4.7), layout="constrained")
fig.set_facecolor("#f3f6fa")
for ax, (title, series) in zip(axes, panels):
    ax.set_facecolor("#f3f6fa")
    ax.set_title(title, loc="left", fontsize=12, fontweight="bold", pad=18)
    maximum = max(rows[key]["p95Ms"] for key, _ in series)
    for index, (key, label) in enumerate(series):
        row = rows[key]
        value, tail = row["medianMs"], row["p95Ms"]
        color = "#078276" if key in ("swift-c-bulk-enumeration", "foundation-in-process") else "#356acb"
        ax.barh(index, value, color=color, height=0.52)
        ax.plot([value, tail], [index, index], color="#64748b", linewidth=1.2)
        ax.scatter([tail], [index], color="#64748b", s=12)
        ax.text(tail + maximum * .03, index, f"med {value:.3f}", va="center", fontsize=9)
    ax.set_yticks(range(len(series)), [label for _, label in series])
    ax.invert_yaxis()
    ax.set_xlim(0, maximum * 1.29)
    ax.set_xlabel("Milliseconds · lower is faster")
    ax.xaxis.grid(True, alpha=.15)
    ax.set_axisbelow(True)
    ax.spines["left"].set_visible(False)
    ax.spines["bottom"].set_color("#c3cede")
    ax.tick_params(axis="y", length=0)
fig.suptitle("Native engine measurements · Apple M2 Pro", fontsize=17, fontweight="bold")
fig.supxlabel("Bars and labels = median; gray points = p95. Warm generated fixtures. Raw enumeration is not full scan parity. Browser rendering and cold startup excluded.", fontsize=9)
for extension in ("png", "svg"):
    path = repo / f"docs/benchmarks/native-comparison.{extension}"
    fig.savefig(path, dpi=170, facecolor=fig.get_facecolor(), metadata={"Date": None} if extension == "svg" else None)
    if extension == "svg":
        path.write_text("\n".join(line.rstrip() for line in path.read_text().splitlines()) + "\n")
    print(path)
