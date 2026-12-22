"""Compare the simulated PWM spectrum with ideal sine-triangle PWM theory.

Reads the edge logs from sim/run.py. Each covers exactly one output cycle, so
Fourier coefficients come straight from the edge times, with no sampling or window.
Waveforms are ideal leg commands before dead time, normalised to the DC-link voltage.
"""

import csv
from pathlib import Path

import numpy as np

RESULTS = Path(__file__).parents[1] / "results"
CARRIERS = 168


def read_edges(path):
    with path.open(newline="") as file:
        rows = [[int(v) for v in row] for row in list(csv.reader(file))[1:]]
    data = np.array(rows)
    return data[:, 0] / data[-1, 0], data[:-1, 1:]


def harmonics(times, levels, highest):
    """Peak amplitude of harmonics 0..highest of a piecewise-constant periodic signal."""
    n = np.arange(1, highest + 1)[:, None]
    kernel = np.exp(-2j * np.pi * n * times)
    coefficients = ((kernel[:, :-1] - kernel[:, 1:]) * levels).sum(axis=1) / (2j * np.pi * n[:, 0])
    return np.concatenate([[abs((np.diff(times) * levels).sum())], 2 * abs(coefficients)])


def analyse(path):
    index = int(path.stem.split("_")[1]) / 1024
    times, legs = read_edges(path)
    line = harmonics(times, legs[:, 0] - legs[:, 1], 3 * CARRIERS)
    return {"mod_index": index, "line_fundamental": line[1], "theory": np.sqrt(3) / 2 * index,
            "low_order_thd_pct": 100 * np.sqrt((line[2:51] ** 2).sum()) / line[1]}, line


def plot(rows, spectrum, index, output):
    import matplotlib.pyplot as plt

    fig, (linear, bars) = plt.subplots(1, 2, figsize=(12, 4.6), gridspec_kw={"width_ratios": [1, 1.6]})
    linear.plot([0, 1], [0, np.sqrt(3) / 2], color="#6b7280", linewidth=1.2, label="Theory")
    linear.plot([r["mod_index"] for r in rows], [r["line_fundamental"] for r in rows], "o",
                color="#176b87", label="Simulated RTL")
    linear.set(title="Line-to-line fundamental", xlabel="Modulation index", ylabel="Peak / DC-link voltage")
    linear.legend(frameon=False)
    bars.vlines(np.arange(1, len(spectrum)), 0, spectrum[1:], color="#176b87", linewidth=1.6)
    bars.set(title=f"Line-to-line spectrum at modulation index {index:.2f}",
             xlabel="Harmonic of 60 Hz", ylabel="Peak / DC-link voltage", ylim=(0, 0.85))
    for multiple in (1, 2, 3):
        bars.axvline(multiple * CARRIERS, color="#bf5b35", linestyle=":", linewidth=1, zorder=0,
                     label="Carrier multiples" if multiple == 1 else None)
    bars.legend(frameon=False)
    for ax in (linear, bars):
        ax.spines[["top", "right"]].set_visible(False)
        ax.grid(alpha=0.18, axis="y")
    fig.tight_layout()
    fig.savefig(output, dpi=160)


def main():
    results = [analyse(path) for path in sorted(RESULTS.glob("edges_*.csv"))]
    rows = [row for row, _ in results]
    with (RESULTS / "harmonics.csv").open("w", newline="") as file:
        writer = csv.writer(file)
        writer.writerow([*rows[0], "error_pct"])
        for r in rows:
            error = 100 * (r["line_fundamental"] / r["theory"] - 1)
            writer.writerow([*(f"{v:.4f}" for v in r.values()), f"{error:.2f}"])
            print(f"M={r['mod_index']:.3f}  V1={r['line_fundamental']:.4f}  theory={r['theory']:.4f}  "
                  f"error={error:+.2f}%  THD(2-50)={r['low_order_thd_pct']:.2f}%")
    chosen = min(range(len(rows)), key=lambda i: abs(rows[i]["mod_index"] - 0.8))
    plot(rows, results[chosen][1], rows[chosen]["mod_index"], RESULTS / "harmonics.png")


if __name__ == "__main__":
    main()
