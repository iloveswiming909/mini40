# Safety and power

28 December 2026. Prepared with Claude Code from tests on **one device**, the panel chip's datasheet and public sources.
Use at your own risk. Neither AYN nor Armada has approved this.

## Short answer
- **Sudden damage: unlikely.** No voltage or LED current setting is raised, and the data link runs at the stock speed.
- **Shorter life: cannot be ruled out, probably small.** The panel scans 33% more often than it was sold for, and the backlight
  cannot darken zones. I found no published lifespan data for this.
- **Power: depends on the picture.** Dark scenes used up to 31% more, light scenes up to 10% less, and at low brightness there was no
  measurable difference.

## What changes at 40 fps
| | Stock 60 Hz | 40 fps mode | Compared with stock |
|---|---|---|---|
| Data link per lane | 791 Mbps | 791 Mbps | same |
| Pixel clock | 131.9 MHz | 175.9 MHz | 33% higher |
| Time per line | 8.52 us | 6.39 us | 25% shorter |
| Panel refreshes per second | 60 | 80 | 33% higher |
| Panel voltages and startup commands | stock | stock | same |
| LED brightness register (0x0000) | set by slider | set by slider | same |
| Zone dimming register (0x0500) | on | off | the on/off switch in AYN's own driver |

0x0500 is the only backlight register mini40 writes, and only when it already reads as on (0x8000) or off (0x0000).

## Risks, part by part
| Part | Risk | Why |
|---|---|---|
| Panel chip and data link | Low | Link speed is the same as stock and inside the datasheet's 300-1200 Mbps. Voltages are unchanged. The 18-bit color format is not in the datasheet, but only changes how the picture data is packed. |
| LCD glass | Low, uncertain | Pixels get 25% less time to change. The likely result is slightly weaker contrast, faint flicker or temporary image retention, not breakage. The datasheet gives 60 Hz as typical and states no maximum. |
| Panel heat | Low, uncertain | More switching makes more heat, and so does the backlight staying fully lit in dark scenes. There is no panel temperature sensor to read, so this is not measured. |
| LEDs | Low to moderate over years, uncertain | With zone dimming off, LEDs behind dark areas stay lit. The screen looks visually brighter  with zone dimming off, but the current was not measured. |
| Backlight chip (FPGA) | Low, uncertain | It receives picture data it seems to misread. Its make and limits are unknown. |
| System stability | Low to moderate | An unofficial kernel module could cause a freeze and loss of unsaved data. After 3 crashes in a row at startup it stays off. |
| Other units | Unknown | Panels vary. Another unit might not manage 80 Hz as cleanly. |
| Warranty | Unknown | AYN may not cover it. |

## Sensible use
1. Use 40 only in games that need it. Every other limit runs the stock screen.
2. Raise the brightness gradually the first time. Changing it was fine on the test device, but most testing was at low brightness.
3. Go back to 60 if you see lasting ghost images, new flicker, lines, uneven patches, or the screen getting unusually hot.
4. Avoid static pictures for hours in this mode.

## Power test
Whole-device battery drain with a still picture, three rounds each, 30 seconds per reading, frame limit switched between 30 (60 Hz) and
40 (80 Hz). All tests are from one device.

| Scene | Brightness | 60 Hz | 80 Hz | Difference | Rounds |
|---|---|---|---|---|---|
| Dark | 13 of 255 (low) | 2.29 W | 2.30 W | **0.00 W** | -0.06 to +0.04 |
| Dark | 84 of 255 (middle of the slider) | 3.00 W | 3.44 W | **+0.43 W (14% more)** | +0.37 to +0.48 |
| Dark | 255 of 255 (full) | 3.89 W | 5.09 W | **+1.20 W (31% more)** | +1.10 to +1.34 |
| Light | 84 of 255 (middle of the slider) | 3.43 W | 3.27 W | **-0.16 W (5% less)** | -0.23 to -0.08 |
| Light | 255 of 255 (full) | 5.91 W | 5.32 W | **-0.59 W (10% less)** | -0.61 to -0.56 |

(Differences are from unrounded readings. The low brightness test used the 16-bit color from before version 1.2.1. The others used 18-bit.
Dark at full brightness in 16-bit gave +1.34 W, too close to say whether 18-bit really uses less.)

What this suggests:
- **Dark scenes cost more at 40**, and more so the higher the brightness. Without zone dimming the backlight stays lit behind black areas.
- **Light scenes cost less at 40.** The likely reason is that with zone dimming on, the backlight chip drives bright zones harder than it
  does with zone dimming off. That is a guess from the power readings. The light itself was not measured.
- **At 40 the picture hardly matters**: 5.1 W for dark and 5.3 W for light at full brightness. That fits a backlight that is evenly lit.
- The higher refresh rate itself seems to cost very little.
- In a game, drawing 40 frames instead of 30 also costs power. That is not part of these numbers.

**The brightness slider is not linear.** Steam's slider at these positions set these values on the test device:

| Slider | 10% | 20% | 30% | 40% | 50% | 60% | 70% | 80% | 90% | 100% |
|---|---|---|---|---|---|---|---|---|---|---|
| Value (of 255) | 5 | 9 | 19 | 38 | 75 | 98 | 127 | 165 | 214 | 255 |

Armada passes the value on unchanged for this device, and its backlight driver looks it up in a table of 256 register settings. How much
light each setting gives is not documented.

To repeat a test: unplug the charger, open a still picture, and run `python3 ~/mini40/tools/power-test.py my-test` (adjust the path if you
put mini40 somewhere else, and use any name). It takes about 5 minutes and tells you when to switch limits.

## Sources
- XM91080 datasheet: https://focuslcds.com/wp-content/uploads/Drivers/XM91080.pdf
