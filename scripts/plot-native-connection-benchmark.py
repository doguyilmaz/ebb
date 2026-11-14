#!/usr/bin/env python3
"""Export the verified connection samples as a standalone PNG and SVG figure."""
import argparse
import json
from pathlib import Path
import statistics

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("samples", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    data = json.loads(args.samples.read_text())
    labels = {
        "previous-parallel": "Previous native fetch\n3 parallel requests",
        "legacy-two-stage": "Compatibility fallback\nStatus, then 2 parallel requests",
        "connection-snapshot": "Connection snapshot\n1 request",
    }
    modes = data["modes"]
    medians, tails = [], []
    for mode in modes:
        samples = sorted(mode["milliseconds"])
        median = statistics.median(samples)
        tail = samples[int(0.95 * (len(samples) - 1))]
        assert abs(median - mode["medianMs"]) < 1e-9
        assert abs(tail - mode["p95Ms"]) < 1e-9
        medians.append(median); tails.append(tail)
    plt.rcParams.update({"font.family": "sans-serif", "font.size": 11, "axes.spines.top": False, "axes.spines.right": False, "axes.spines.left": False})
    figure, axes = plt.subplots(figsize=(8.0, 4.4))
    figure.subplots_adjust(left=0.34, right=0.93, top=0.77, bottom=0.24)
    colors = ["#718096", "#547794", "#168775"]
    axes.barh(range(len(modes)), medians, height=0.4, color=colors)
    axes.scatter(tails, range(len(modes)), s=42, color="#263545", zorder=3, label="p95")
    for index, (median, tail) in enumerate(zip(medians, tails)):
        axes.text(median + 0.08, index - 0.19, f"{median:.3f}", va="center", fontsize=10, color=colors[index])
        axes.text(tail + 0.1, index + 0.06, f"{tail:.3f}", va="center", fontsize=10, color="#263545")
    axes.set_yticks(range(len(modes)), [labels[mode["kind"]] for mode in modes])
    axes.invert_yaxis(); axes.tick_params(axis="y", length=0, pad=12)
    axes.set_xlim(0, max(tails) * 1.18)
    axes.set_xlabel("Milliseconds · shorter is faster", labelpad=12)
    axes.xaxis.grid(True, alpha=0.15); axes.set_axisbelow(True)
    axes.spines["bottom"].set_color("#CBD3DB")
    figure.text(0.045, 0.93, "Initial connection metadata", fontsize=18, weight="bold", color="#263545")
    sampling = f"{data['runs']} × {data['iterationsPerModePerRun']} samples per mode" if data.get("runs", 1) > 1 else f"{data['iterationsPerMode']} samples per mode"
    figure.text(0.045, 0.86, "Warm native EbbClient · median bars and p95 dots · " + sampling, fontsize=10.5, color="#566574")
    figure.text(0.045, 0.075, "Release build on " + data["hardware"]["cpu"] + ". Read, decode and verify only; excludes GUI launch, cold disk and FPS.", fontsize=9, color="#566574")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    figure.savefig(args.output, dpi=180, facecolor="white")
    figure.savefig(args.output.with_suffix(".svg"), facecolor="white")
    print("Exported verified PNG/SVG comparison")


if __name__ == "__main__":
    main()
