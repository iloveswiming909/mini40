# mini40

Note: this feature was made with heavy Ai assistance

**Evenly paced 40 fps for the AYN Odin 2 Mini on [Armada](https://github.com/armada-os/armada).**

The Mini's screen runs at 60 Hz, and 40 fps does not divide evenly into 60, so it judders. mini40 runs the screen at 80 Hz when you set
the frame limit to 40, so every frame is shown exactly twice. All other limits use the normal 60 Hz screen.

> **Unofficial and tested on one device.** It adds a kernel module and runs the panel 33% faster than it was sold for. Damage looks
> unlikely, but a shorter life cannot be ruled out. Please read [docs/SAFETY.md](docs/SAFETY.md) first.

## What you get
The frame limit slider offers **12, 15, 20, 30, 40 and 60**. 40 is shown as **40FPS Limited Color**.

| | 40 | Everything else |
|---|---|---|
| Screen | 80 Hz | 60 Hz (stock) |
| Color | 16-bit (RGB565) with hardware dithering | 24-bit (stock) |
| Mini-LED zone dimming | off | on (stock) |

It switches by itself when you change the limit or move between games. Steam remembers the limit per game.

## Why the color is limited
The link to the screen cannot carry 80 Hz in full color. In testing the screen could support up to about 950 Mbps per lane, with it black screening at 1003. 80 Hz in 24-bit
needs 1055 Mbps. With 16-bit color it needs only 704 Mbps, which is less than stock.

Two things follow from that:
- **Dithering.** The display hardware mixes neighboring pixels to hide color steps. It works down to 6 bits per color, but red and blue
  only have 5 in this mode, so some faint banding can remain.
- **No zone dimming.** The backlight chip seems to misread 16-bit color and darkens the wrong areas, so zone dimming is off at 40. Dark
  scenes have less contrast as a result.

Two ways around this that do not help:
- **18-bit color.** The [datasheet](https://focuslcds.com/wp-content/uploads/Drivers/XM91080.pdf) (figure 44) lists 16-bit, 24-bit, and an
  18-bit format that is padded to 24 bits, so it saves nothing. The smaller packed 18-bit format is not listed, and the text says unlisted
  formats are ignored. This has not been tried on the device. Zone dimming would probably still be misread.
- **Making 16-bit data look like 24-bit.** A line needs 3240 bytes in 24-bit and has 2160 in 16-bit, so a third is missing however it is
  arranged. Filling it up needs the same data rate as full color.

### Comparison
These are **simulations** made on a computer, not photos of the screen. Open them at full size, because shrinking hides the dithering.

| | Normal | 16-bit with hardware dithering |
|---|---|---|
| Dark | ![Dark gradient, normal](images/dark-normal.png) | ![Dark gradient, dithered](images/dark-dithered.png) |
| Sky | ![Sky gradient, normal](images/sky-normal.png) | ![Sky gradient, dithered](images/sky-dithered.png) |
| Control | ![Control, normal](images/control-normal.jpg) | ![Control, dithered](images/control-dithered.png) |

The Control picture is a real screenshot, with the color reduction added afterwards. **Real screenshots cannot show the difference**, even
at 40, because they are saved in full color before the picture is reduced for the screen. 

## Install
You need an Odin 2 Mini running Armada, and [Decky Loader](https://decky.xyz) for the slider changes.

In Desktop Mode, open Konsole and run:

```
git clone https://github.com/iloveswiming909/mini40
bash mini40/install.sh
```

Then **restart the device fully**. Keep the brightness low the first time you choose 40.

- A ready-made module is included for Armada `20261226.942092c`. On any other version the installer offers to build one on your device,
  which needs internet and about 5 GB of free space. That took
  about 4 minutes on the test device, plus a one-time download of the build tools.
- **After an Armada update**, run `git -C mini40 pull` and `bash mini40/install.sh` again. Until then the mode stays off and the
  screen is stock.
- To remove it, run `bash mini40/uninstall.sh` and restart.

### Updating
The plugin's page in the Decky menu shows your version and has a **Check for updates** button. It also checks this repo once a day. Nothing
is installed until you press **Update**. That updates everything in mini40, then asks **Restart Now** or **Later**.

- The plugin runs as root, because an update also replaces the kernel module and its startup service.
- If a new version has no ready-made module for your Armada version, nothing is changed, and you need the steps above instead.
- Versions before 1.2.0 have no update button. Update those once with the steps above.
- The update button is new. It passed its tests in a container, but has not updated a real device yet.
- For releases: an update is only offered when `version` in `plugin/package.json` goes up.

## If something goes wrong
- **Black screen at 40:** hold the power button until it turns off, then start again. Menus come back at 60 Hz.
- **40 is missing:** `journalctl -b -u odin2mini-80hz` says why the mode is off.
- **To report a problem:** run `bash mini40/collect-logs.sh` and attach `~/mini40-report.txt`. It replaces your user name, but look
  through it before you post it. The installer's own log is `~/mini40-install.log`.

The mode turns itself off if the kernel, device, panel, backlight or kernel layout is not exactly what it was built for, or if 3 starts
in a row end in a crash.

## How it works
| Part | What it does |
|---|---|
| [`kernel/`](kernel/odin2mini_80hz.c) | Module that hooks the MSM display driver. For the 80 Hz mode it selects RGB565, turns on 6-bit dithering and turns zone dimming off (backlight register `0x0500`). It reverses all three for any other mode. |
| [`system/`](system) | Startup service. Checks the system, then loads the module before Game Mode starts. |
| [`session/`](session) | gamescope profile and settings that offer 80 Hz, only while the module is loaded. |
| [`plugin/`](plugin/dist/index.js) | Decky plugin. Removes 16 and 80 from the slider, labels 40, and works around a Steam bug where the slider can jump back after you switch games. Checks for updates. |

## What has been tested
On one Odin 2 Mini with Armada `20261226.942092c`, kernel 7.4.0:
- Switching between 40 and other limits, in games and the desktop: 12 times each way, with no display link errors logged.
- Building the module from scratch, which gave a file identical to the included one.
- Installing, updating and removing, in a test container with the same kernel.
- Power: no measurable difference at low brightness. At full brightness with a mostly black picture, 40 used about a third more (5.3 W
  instead of 4.0 W), because zone dimming is off ([details](docs/SAFETY.md#power-test)).
- Zone dimming after waking at 40: turns off about 0.4 seconds after the wake. Part of the screen is dark until
  then, because the backlight chip does not answer sooner on my device.

**Known issue:** after waking at 40, the controls can occasionally lag, with sticks that seem stuck and buttons that need a second press. It
happened on 2 of 14 wakes at 40 and none at 60. The cause is not known. To clear it, put the device to sleep and wake it again.

**Known issue:** the graphics chip hung twice while Control was running, once at 60 Hz and once at 80 Hz. The errors were graphics memory
faults and mini40 does not touch the graphics chip, but the cause is not known.

## A note for the Armada team
Claude, which wrote most of the code here, thinks this would be better built into Armada than kept as a separate module and Decky plugin.
The kernel part could be a small change to the panel and backlight drivers, with nothing to rebuild after updates.

## Credits
Made by [iloveswiming909](https://github.com/iloveswiming909) with Claude Code. License: [GPL-2.0](LICENSE).
