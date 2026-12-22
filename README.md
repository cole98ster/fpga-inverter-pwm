# FPGA Inverter PWM

Three-phase sinusoidal PWM generator in Verilog for driving a two-level inverter, with dead-time insertion and a latched fault trip. The RTL is simulated in ModelSim and its output spectrum is compared with sine-triangle PWM theory.

![Fundamental voltage against theory, and the line-to-line spectrum](results/harmonics.png)

## Design

| Parameter | Default |
| --- | --- |
| Clock | 50 MHz |
| Carrier | 10.08 kHz triangle, 168 carrier periods per output cycle |
| Output | 60 Hz, set by a 32-bit phase increment |
| Modulation index | 0 to 1.0 in 1/1024 steps, clamped above 1.0 |
| Dead time | 1 us (50 clocks) |
| Fault input | Active low, synchronised, latched until cleared |

```mermaid
flowchart LR
    P[Phase accumulator] --> R[Sine ROM]
    R --> M[Multiply by modulation index]
    M --> C[Compare registers A, B, C]
    T[Triangular carrier] --> K[Comparators]
    C --> K
    K --> D[Dead time per leg]
    D --> G[Six gate signals]
    F[Fault latch] --> D
```

- **Shared arithmetic.** One sine ROM and one multiplier serve all three phases. The values are calculated after the carrier peak and loaded together at the valley, so a compare value never changes in the middle of a pulse.
- **Dead time.** Both gates turn off as soon as a command changes, and the new gate turns on after the delay. Pulses shorter than the dead time are dropped.
- **Fault trip.** All gates turn off within four clocks (80 ns) and stay off until the fault has gone and `fault_clear` is asserted.

## Results

| Modulation index | Line-to-line fundamental (peak / Vdc) | Theory, (√3/2)·M | Error | THD, harmonics 2 to 50 |
| ---: | ---: | ---: | ---: | ---: |
| 0.200 | 0.1732 | 0.1734 | -0.09% | 0.14% |
| 0.400 | 0.3465 | 0.3467 | -0.06% | 0.13% |
| 0.600 | 0.5190 | 0.5193 | -0.05% | 0.13% |
| 0.800 | 0.6922 | 0.6927 | -0.06% | 0.12% |
| 1.000 | 0.8656 | 0.8660 | -0.05% | 0.12% |

The spectrum uses the ideal leg commands before dead time, because voltage during dead time depends on load current. In a real inverter, dead time lowers the fundamental and adds low-order harmonics. The THD figure leaves out the switching harmonics around multiples of the carrier, which a filter or the motor inductance would attenuate.

Quartus II 13.0sp1 estimate for a Cyclone II EP2C35F672C6: 325 logic elements, 12,288 memory bits, six 9-bit multiplier elements, and a 100.5 MHz slow-model Fmax. No pins are assigned, and input and output paths are not timed.

## Verification

The testbench checks every clock over a full output cycle and fails if:

- the high and low gates of a leg are on together
- a gate turns on less than 50 clocks after its partner turned off
- gates switch while disabled, or after a fault that has not been cleared
- a fault takes longer than four clocks to turn the gates off, or operation does not resume after clearing

To check the testbench itself, three bugs were introduced one at a time: a 48-clock dead time, a missing interlock and an ignored fault latch. Each one made it fail.

## Run it

Needs ModelSim (tested with ModelSim-Altera 10.1d) and Python with NumPy and Matplotlib.

```bash
python -m pip install -r requirements.txt
python sim/run.py
python analysis/harmonics.py
```

Set `MODELSIM_BIN` to the ModelSim folder if it is not on `PATH`. For the resource and timing estimate, run `quartus_sh -t build.tcl` inside `syn`.

## Limits

This is an AI-assisted learning project tested only in simulation. It has not run on an FPGA board or driven a power stage. The fault path is clocked, so real hardware would also need gate-driver protection that works without the clock.

## Next steps

- Run on an FPGA board and measure dead time with an oscilloscope.
- Add third-harmonic injection to raise the linear output range by about 15%.
- Model dead-time distortion with an RL load.
