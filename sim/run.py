"""Compile and run the ModelSim testbench at several modulation indices.

Needs vlib, vlog and vsim on PATH, or MODELSIM_BIN set to their folder.
"""

from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil
import subprocess

SIM = Path(__file__).parent
RESULTS = SIM.parent / "results"
MOD_INDICES = [205, 410, 614, 819, 1024]


def tool(name):
    found = shutil.which(name, path=os.environ.get("MODELSIM_BIN") or os.environ["PATH"])
    if not found:
        raise SystemExit(f"{name} not found; set MODELSIM_BIN to the ModelSim folder")
    return found


def simulate(mod):
    output = subprocess.run(
        [tool("vsim"), "-c", "-l", f"run_{mod}.log", "-do", "run -all; quit -f", f"+MOD={mod}",
         f"+CSV={(RESULTS / f'edges_{mod:04d}.csv').as_posix()}", "tb_three_phase_spwm"],
        cwd=SIM, capture_output=True, text=True, timeout=300).stdout
    passed = "RESULT PASS" in output
    print(f"M={mod / 1024:.3f}: {'PASS' if passed else 'FAIL'}")
    if not passed:
        print(output)
    return passed


def main():
    RESULTS.mkdir(exist_ok=True)
    if not (SIM / "work").exists():
        subprocess.run([tool("vlib"), "work"], cwd=SIM, check=True)
    subprocess.run([tool("vlog"), "-quiet", "../rtl/dead_time.v", "../rtl/three_phase_spwm.v",
                    "tb_three_phase_spwm.v"], cwd=SIM, check=True)
    with ThreadPoolExecutor(3) as pool:
        raise SystemExit(not all(list(pool.map(simulate, MOD_INDICES))))


if __name__ == "__main__":
    main()
