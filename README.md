# FPGA Mixed-Signal Audio System

A direct digital synthesis (DDS) sine generator, an audio sampling platform and a multiple-echo synthesiser on an Intel MAX 10 FPGA (Terasic DE10-Lite), with SPI data converters and op-amp circuits on a breadboard. Every result below was predicted from the code or simulated in LTspice first, then measured on the bench.

![The complete platform: the MCP6002 front end, the PAM8302A amplifier and the speaker on the breadboard, with the ADC and DAC on the FPGA board's shield](docs/img/platform.jpg)

> Built for the second-year Circuits & Systems module (ELEC50001) at Imperial College London: Labs 5–6 and the optional Challenge 3. The lab framework and the lab sheets are by Prof. Peter Cheung and are not included here. The lab designs here are my own, built on the lab sheets' templates. In place of the course's modules they use `tick_gen`, `mcp4921_dac` and `bin2bcd` from my [SAR ADC project](https://github.com/varga01tibor/fpga-sar-adc), plus `mcp3201_adc`, `rise_pulse` and `pwm`.

## Results at a glance

| Measurement | Predicted | Measured |
|---|---|---|
| DDS: first image (f<sub>s</sub> − f = 49.02 kHz), relative to the sine | −34.0 dB | −33.1 dB |
| DDS: largest harmonics (3rd and 7th) | below −71 dB from 10-bit rounding alone | −63.1 dB (DAC / scope limited) |
| DDS: frequency at SW = 20, one period on the scope | 980.4 Hz (a 51-step period) | 980.3 Hz |
| DDS: frequency readout at SW = 20 | 00977 | 00977 |
| ×3.3 input amplifier gain | −3.3 | −3.24 |
| DAC → ADC loopback, code read back | equal to SW | within 3 codes of SW over the full range |
| Echo delay | 819.2 ms | 818 ms |
| Echo amplitude / direct amplitude | 0.50 | 0.54 |
| PWM DAC at SW = 512 | 50 kHz, 51.2 % duty | 50.000 kHz, 51.200 % duty |

> These measurements and the resource figures below were taken with the course's modules (`clktick`, `spi2dac`, `spi2adc`, `pulse_gen`, `bin2bcd_16` and the lab sheet's `pwm`). The code now uses the replacements. They were checked in simulation against the course modules (the same SPI frames, PWM output, sample ticks, ADC results and display digits) but haven't been re-measured on the board.

## How it fits together

![Block diagrams of the audio sampling platform and the DDS sine generator](docs/img/system-overview.svg)

- **FPGA:** Intel MAX 10 10M50DAF484C7G on a Terasic DE10-Lite, 50 MHz clock, SystemVerilog in Quartus Prime Lite
- **DAC:** Microchip MCP4921, 12-bit, SPI, reference from the board's 3.3 V pin
- **ADC:** Microchip MCP3201, 12-bit successive approximation, SPI, sampled at 10 kS/s
- **Analog:** MCP6002 dual op-amp (×3.3 inverting amplifier and a second-order Sallen-Key low-pass filter), PAM8302A class-D amplifier, 8 Ω speaker
- **Test gear:** Keysight DSOX1102G oscilloscope (including its FFT), multimeter, LTspice

## 1. DDS sine generator (Challenge 3)

The Lab 5 sawtooth generator already had a 10-bit counter that adds the switch value SW[9:0] on every 20 µs tick. Using that count as the address of a 1024 × 10-bit sine ROM, instead of sending it straight to the DAC, turns it into a direct digital synthesiser. The count is the phase, and each tick moves it on by SW × 0.35°:

$$f_{out} = \frac{\text{SW} \times f_s}{1024} = \text{SW} \times 48.83\ \text{Hz}, \qquad f_s = 50\ \text{kHz}$$

- `gen_rom.py` writes the ROM contents, `rom_data.mif`: D = int(511 sin(2πA/1024) + 512). The offset makes the words offset binary, 1 to 1023, which is what the DAC takes.
- Holding KEY[0] turns the design into a ROM tester: the switches become the address and the displays show the stored word. Address 100 shows 00806, which matches the table.

<img src="docs/img/dds-rom-table.png" width="70%" alt="The 1024 words of the sine ROM, with the addresses used in the ROM test"/>

<p>
<img src="docs/img/dds-sine-scope.jpg" width="49%" alt="DDS output at SW = 20: a 3.3 Vpp sine at 980.3 Hz"/>
<img src="docs/img/dds-steps-scope.jpg" width="49%" alt="Zoomed in: one 20 µs step per sample"/>
</p>

For SW = 20 the output is a 3.3 Vpp sine made of 20 µs steps. The scope reads 980.3 Hz rather than the 976.56 Hz average, and the staircase explains why. A period of 1024 / 20 = 51.2 samples can only cross the trigger level on a step, so single periods last 51 or 52 samples. In every five cycles, four are 51 samples (980.4 Hz) and one is 52, and the scope timed a 51-sample period. The average is exactly 976.56 Hz, and that is what the display shows.

![Predicted output for SW = 20, sample by sample from the ROM table: single periods of 51 or 52 steps](docs/img/dds-staircase-predicted.png)

### Spectral purity

<p>
<img src="docs/img/dds-fft-harmonics.jpg" width="49%" alt="FFT 0–10 kHz: 3rd harmonic 63.1 dB below the sine"/>
<img src="docs/img/dds-fft-images.jpg" width="49%" alt="FFT 0–100 kHz: first image at 49 kHz, 33.1 dB down"/>
</p>

- **Images:** a DAC holds each sample for one period (a zero-order hold), which puts copies of the sine around every multiple of f<sub>s</sub>, weighted by sin(x)/x. At SW = 20 that predicts the first image at −34.0 dB. The FFT measured −33.1 dB.
- **Harmonics:** a 256-point DFT of the ROM table puts every rounding line below −71 dB. The scope shows the 3rd and 7th harmonics at −63 dB. That is more than the 10-bit table can produce, so they come from the analog side (the DAC's non-linearity or the scope's own 8-bit ADC). The sine at the DAC output is at least this pure.

![Predicted spectrum: the sine and the images at 50 kHz ± f and 100 kHz ± f](docs/img/dds-spectrum-predicted.png)

### Frequency readout without a divider

One switch step is 50 000 / 1024 = 48.828125 Hz, which is not a whole number of hertz, and the design has no divider. But 50 000 / 1024 = 3125 / 64 exactly, so a constant multiplication and a shift do the job:

```systemverilog
assign step  = SW[9] ? (10'd0 - SW) : SW;   // 1024 - SW when SW >= 512
assign f_x64 = step * 22'd3125;
assign freq  = (f_x64 + 22'd32) >> 6;       // +32 rounds to the nearest Hz
```

Above SW = 512 there are fewer than two samples per cycle, so the output aliases. Moving the phase on by SW looks exactly like moving it back by 1024 − SW. The readout folds SW about 512, so it always shows the frequency that actually comes out.

<img src="docs/img/dds-frequency-display.jpg" width="60%" alt="The 7-segment displays showing 00977 Hz for SW = 20"/>

**Resources:** 376 logic elements, 55 registers, 10,240 memory bits (2 M9K blocks), no embedded multipliers; Fmax 223.71 MHz against the 50 MHz clock.

**Next steps:** a reconstruction filter after the DAC to remove the images, a 16-bit phase accumulator for 0.76 Hz steps, a quarter-wave ROM, and an `.sdc` file so the timing analyser has a real target.

## 2. Audio sampling platform (Lab 6)

Audio from a phone is amplified, low-pass filtered and sampled at 10 kS/s by the ADC. It then passes through a `processor` module in the FPGA and goes back out through the DAC to the amplifier and speaker. The processor is swappable: pass-through, ×2, single echo or multiple echoes.

- **Front end.** The inverting amplifier has a gain of −330 kΩ / 100 kΩ = −3.3, and two 10 kΩ resistors bias it at 1.65 V, the middle of the ADC's 0–3.3 V range. That lifts a 0.9 Vpp phone signal to about 3 Vpp, just inside the range. Measured gain: −3.24.
- **Anti-aliasing.** The Sallen-Key filter (f<sub>0</sub> ≈ 2.7 kHz, Q = 0.5) is −3 dB at 1.7 kHz and −13 dB at f<sub>s</sub>/2 = 5 kHz. Without it, a 7 kHz tone would come out of the DAC as 3 kHz.
- **SPI ADC.** One 16-clock frame at 1 MHz every 100 µs. I decoded a frame bit by bit on the scope (code 1258), and it matched the 1.036 V on the display.
- **Voltage display without a divider.** mV = code × 3379 >> 10 (3379 / 1024 = 3.2998). The display reads 0.8–1.4 % above the multimeter, matching the 1.5 % expected from the lab sheet's "1000 = 3.3 V" scaling with the measured 3.33 V reference.
- **DAC → ADC loopback.** Both converters use the same 3.3 V reference, so the code read back should equal SW whatever the supply. It came back within 3 codes over the whole range.
- **Latency.** Worked out frame by frame, each sample reaches the DAC output 114 µs after the ADC takes it. At 1 kHz the output lagged the inverted input by 0.29 ms, against 0.28 ms predicted once the filter's phase shift and half a sample step are added.

<p>
<img src="docs/img/adc-spi-frame-scope.jpg" width="49%" alt="One MCP3201 SPI frame on the scope: chip select and data out"/>
<img src="docs/img/frontend-ltspice.png" width="49%" alt="LTspice: the ×3.3 amplifier and the Sallen-Key filter"/>
</p>
<p>
<img src="docs/img/adc-dac-loopback.jpg" width="49%" alt="DAC → ADC loopback: the multimeter reads 1.669 V and the display 1.686"/>
<img src="docs/img/sampling-1khz-scope.jpg" width="49%" alt="A 1 kHz input and the 10 kS/s staircase out of the DAC"/>
</p>

### Debugging the ×2 processor

Doubling the input should just make it louder. The first version sounded like high-pitched noise. A 10-bit doubling wraps round: +300 becomes +600, which in 10 bits is −424, so loud samples jumped to the opposite end of the range. I widened the result to 11 bits and clipped it to ±511 instead.

With clipping, only the negative half of each sound came through. The multimeter showed silence sitting at 2.45 V instead of 1.65 V, which is half of 5 V. The bias divider and op-amps had ended up on the board's 5 V pin, so silence was code 753 and doubling pushed the resting level to within 29 codes of the clip. Moving everything to the 3.3 V pin put silence back in the middle of the range.

![A doubled 1 kHz sine: three samples clipped flat at the top and bottom of each cycle](docs/img/times2-clipping-scope.jpg)

## 3. Echo synthesiser

**Single echo.** y[n] = x[n] + ½ x[n − K] with K = 8192, which is 0.819 s at 10 kS/s. The delay is an 8192-word FIFO from the IP Catalog. Quartus built it as 8192 × 9 bits in 9 M9K blocks, because the ÷2 drops bit 0. A two-state FSM (FILLING → RUNNING) holds off reading until the FIFO has filled once. The echo came 818 ms after the clap (819.2 ms predicted), at 0.54 of its size (0.50 predicted).

**Multiple echoes.** Storing the output instead of the input, and subtracting, gives y[n] = x[n] − ½ y[n − K]: echoes at T, 2T, 3T… with gains −½, +¼, −⅛…

- **Why subtract?** With an add, the loop has a DC gain of 1 / (1 − ½) = 2, so any offset left after removing the 512 bias is doubled and eats into the ±511 range. Subtracting gives 1 / (1 + ½) = ⅔, which shrinks offsets instead.
- **Saturation (not in the lab design).** In a feedback loop, a sum that wraps round would be written back into the FIFO and return as a click every 0.82 s. The sum is formed in 11 bits and clipped to ±511.
- **Measured:** echoes 824 ms apart, each about half the one before.

<p>
<img src="docs/img/echo-single-scope.jpg" width="49%" alt="A clap and its single echo 818 ms later"/>
<img src="docs/img/echo-multi-scope.jpg" width="49%" alt="A clap with two echoes, each half the previous"/>
</p>

![Predicted: add against subtract, for a short pulse and for a constant input](docs/img/echo-add-vs-subtract.png)

**Resources:** 179 logic elements, 134 registers, 73,728 memory bits (9 M9K blocks); Fmax 125.13 MHz.

## 4. Where it started: PWM and SPI DACs (Lab 5)

- **Digital PWM.** A counter and a comparator: with a 0–999 ramp the PWM runs at 50 kHz with a duty cycle of SW / 1000. At SW = 512 the scope measured exactly 50.000 kHz and 51.200 %. The Sallen-Key filter averages it to a DC level (1.685 V in LTspice, with about 12 mVpp of ripple).
- **MCP4921 over SPI.** 16-bit frames (4 configuration bits, 10 data bits, 2 zeros) every 20 µs. I decoded the frame for SW = 561 bit for bit on the scope.
- **Variable-frequency sawtooth.** The counter adds n per tick, so f = n × 48.83 Hz: 48.828 Hz measured at n = 1. When 1024 / n is not a whole number, cycles alternate between two lengths. At n = 100 they are 10 or 11 steps, and the scope's 4.533 kHz is one 11-step cycle, against the 4.883 kHz average.

<p>
<img src="docs/img/pwm-scope.jpg" width="32%" alt="PWM at SW = 512: 50.000 kHz, 51.200 % duty"/>
<img src="docs/img/dac-spi-frame-scope.jpg" width="32%" alt="The MCP4921 SPI frame for SW = 561"/>
<img src="docs/img/sawtooth-n100-scope.jpg" width="32%" alt="Sawtooth at n = 100: a visible staircase"/>
</p>

## Repository layout

```
01-pwm-and-spi-dac/       pwm.sv, task1_top.sv (PWM), task2_top.sv (PWM + SPI DAC)
02-sawtooth-generator/    ncounter.sv (adds n per tick), task3_top.sv
03-dds-sine-generator/    signalGenerator_top.sv, gen_rom.py, rom_data.mif
04-adc-audio-platform/    lab6task2_top.sv (DAC → ADC loopback with mV display), times2.sv
05-echo-synthesiser/      echo.sv (single echo), multi_echo.sv (feedback echoes)
common/                   tick_gen.sv (sample ticks), mcp4921_dac.sv and mcp3201_adc.sv (SPI DAC and ADC),
                          rise_pulse.sv (one pulse per sample), bin2bcd.sv, hexto7seg.sv
docs/img/                 photos, scope captures, plots and diagrams
```

### Not included

- **Course files:** the Lab 6 top level that connects ADC → `processor` → DAC, and the DE10-Lite pin assignments.
- **IP Catalog cores (regenerate in Quartus):** ROM: 1-PORT named `ROM` (1024 × 10, initialised from `rom_data.mif`, address and output registered) and FIFO named `fifo` (10 bits × 8192 words, normal read mode, overflow and underflow checking on).

### Building

Built with Quartus Prime Lite 25.1 for the 10M50DAF484C7G. Create a project per folder, regenerate the IP cores above, and add the files in `common/` and the DE10-Lite pin assignments. `02-sawtooth-generator` also needs `01-pwm-and-spi-dac/pwm.sv`, and `03-dds-sine-generator` needs `02-sawtooth-generator/ncounter.sv`. `times2.sv`, `echo.sv` and `multi_echo.sv` each define a module called `processor`, so add one of them per project. The Lab 6 processors also need a top level that connects `mcp3201_adc` → `processor` → `mcp4921_dac`, as `lab6task2_top.sv` does for the loopback.
