# Safety and power

27 December 2026. Prepared with Claude Code from tests on **one device**, the panel chip's datasheet and public sources.
Use at your own risk. Neither AYN nor Armada has approved this.

## Short answer
- **Sudden damage: unlikely.** No voltage or LED current setting is raised, and the data link runs at the stock speed.
- **Shorter life: cannot be ruled out, probably small.** The panel scans 33% more often than it was sold for, and the backlight
  cannot darken zones. I found no published lifespan data for this.
- **Power: about a third more** with a dark picture at full brightness, **no measurable difference** at low brightness.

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
| LEDs | Low to moderate over years, uncertain | With zone dimming off, LEDs behind dark areas stay lit. The screen looked dimmer with zone dimming off, which argues against extra current, but the current was not measured. |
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
Whole-device battery drain, brightness 13 of 255, 30 seconds per reading, frame limit switched between 30 (60 Hz) and 40 (80 Hz):

| Round | 60 Hz | 80 Hz | Difference |
|---|---|---|---|
| 1 | 2.50 W | 2.53 W | +0.02 W |
| 2 | 2.23 W | 2.17 W | -0.06 W |
| 3 | 2.14 W | 2.19 W | +0.04 W |
| **Average** | | | **0.00 W** |

(Differences are from unrounded readings.) The rounds vary by up to 0.1 W, so a smaller effect than that would not show.

(This one was measured with the 16-bit color used before version 1.2.1.)

The same test with a mostly black picture at **full brightness** (255 of 255), in the current 18-bit color:

| Round | 60 Hz | 80 Hz | Difference |
|---|---|---|---|
| 1 | 3.86 W | 5.02 W | +1.16 W |
| 2 | 3.95 W | 5.05 W | +1.10 W |
| 3 | 3.86 W | 5.20 W | +1.34 W |
| **Average** | 3.89 W | 5.09 W | **+1.20 W (about a third more)** |

In 16-bit color the difference was +1.34 W (rounds +1.28 to +1.37). That is too close to say whether 18-bit really uses less.

This is close to the worst case. Without zone dimming the backlight stays fully lit behind black areas. The low brightness result suggests
that the higher refresh rate itself costs very little. Bright scenes should differ less, but that has not been measured. In a game,
drawing 40 frames instead of 30 also costs power. All tests are from one device.

To repeat it: unplug the charger, open a still picture, and run `python3 ~/mini40/tools/power-test.py dark` (adjust the path if you put
mini40 somewhere else). It takes about 5 minutes and tells you when to switch limits.

## Sources
- XM91080 datasheet: https://focuslcds.com/wp-content/uploads/Drivers/XM91080.pdf
