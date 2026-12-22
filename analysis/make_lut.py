"""Write the 1024-entry signed 12-bit sine table used by the RTL."""

import math
from pathlib import Path

lines = [f"{round(2047 * math.sin(2 * math.pi * i / 1024)) & 0xFFF:03x}" for i in range(1024)]
(Path(__file__).parents[1] / "sim" / "sine_lut.hex").write_text("\n".join(lines) + "\n")
