# mini40

Note: this feature was made with heavy Ai assistance

**Evenly paced 40 fps for the AYN Odin 2 Mini on [Armada](https://github.com/armada-os/armada).**

## Why
The 8 gen 2 in the mini is often not powerful enough to maintain a stable 60fps in demanding games, but can still push above 30. Unlike most other 8 gen 2 handhelds, Mini's screen runs at just 60 Hz. 40 does not divide evenly into 60 causing juddering. This leave users stuck between several compromises; 30fps, 30 --> 60 framegen with noticeable artifacts, or an uncapped framerate with screen tearing.  mini40 runs the screen at 80 Hz when you set
the frame limit to 40, so every frame is shown exactly twice. All other limits use the normal 60 Hz screen.

> **Unofficial and tested on one device.** It adds a kernel module and runs the panel 33% faster than it was sold for. Damage looks
> unlikely, but a shorter life cannot be ruled out. Please read [docs/SAFETY.md](docs/SAFETY.md) first.

## What you get
The frame limit slider offers **12, 15, 20, 30, 40 and 60**. 40 is shown as **40FPS Limited Color**.

| | 40 | Everything else |
|---|---|---|
| Screen | 80 Hz | 60 Hz (stock) |
| Color | 18-bit (packed RGB666) with hardware dithering | 24-bit (stock) |
| Mini-LED zone dimming | off | on (stock) |

It switches by itself when you change the limit or move between games. Steam remembers the limit per game.

**Android games:** gamescope only changes the refresh rate while a game is open, and it does not count Android games. While one is running,
the plugin sets gamescope to go by the app in front instead. The screen can then blink when you switch between the game and Steam's own
pages. This needs Decky.

## Why the color is limited
The link to the screen cannot carry 80 Hz in full color. In testing the screen could support up to about 950 Mbps per lane, with it black screening at 1003. 80 Hz in 24-bit
needs 1055 Mbps. With packed 18-bit color it needs only 791 Mbps, the same as the stock 60 Hz picture.

Two things follow from that:
- **Dithering.** 18-bit has 64 steps each of red, green and blue instead of 256. The display hardware mixes neighboring pixels to hide the
  steps, but some faint banding can remain.
- **No zone dimming.** The backlight chip seems to misread anything but 24-bit color and darkens the wrong areas, so zone dimming is off at
  40. Dark scenes have less contrast as a result.

The [datasheet](https://focuslcds.com/wp-content/uploads/Drivers/XM91080.pdf) (figure 44) does not list packed 18-bit color, but the screen
on the test device shows it correctly. Versions before 1.2.1 used 16-bit color, which has half as many steps of red and blue.

### Comparison
The same area in both color modes, at real size on top and zoomed in below. These are **simulations** made on a computer, not photos.

![Dark gradient, 24-bit on the left and 18-bit on the right](images/compare-dark.png)

![Sky gradient, 24-bit on the left and 18-bit on the right](images/compare-sky.png)

![Control, 24-bit on the left and 18-bit on the right](images/compare-control.png)

The Control picture is a real screenshot, with the color reduction added afterwards. **Real screenshots cannot show the difference**, even
at 40, because they are saved in full color before the picture is reduced for the screen.

The effect of **no zone dimming** is not shown here. AYN has not published how the backlight chip decides how dark each zone gets, so a
simulation would be a guess.

## Install
You need an Odin 2 Mini running Armada, and [Decky Loader](https://decky.xyz) for the slider changes.

In Desktop Mode, open Konsole and run:

```
git clone https://github.com/iloveswiming909/mini40
bash mini40/install.sh
```

Then **restart the device fully**. Keep the brightness low the first time you choose 40.

- A ready-made module is included for Armada `20261227.d3b2e6d`. On any other version the installer offers to build one on your device,
  which needs internet and about 2 GB of free space. That took
  about 1 minute on the test device, plus the downloads (the kernel source and, the first time, the build tools).
- **After an Armada update** the module has to match the new system. mini40 notices this at startup and rebuilds it in the background, see
  [below](#after-an-armada-update).
- To remove it, run `bash mini40/uninstall.sh` and restart.

### Updating
The plugin's page in the Decky menu shows your version and has a **Check for updates** button. It also checks this repo once a day. Nothing
is installed until you press **Update**. That updates everything in mini40, then asks **Restart Now** or **Later**.

- The plugin runs as root, because an update also replaces the kernel module and its startup service.
- If a new version has no ready-made module for your Armada version, it is built in the background after the update.
- Versions before 1.2.0 have no update button. Update those once with the steps above.
- The update button has worked on the test device, from 1.2.0 to 1.2.1.
- For releases: an update is only offered when `version` in `plugin/package.json` goes up.

### After an Armada update
The first start after an update has the normal 60 Hz screen only. In the background, mini40 downloads what it needs, builds a module for the
new system at the lowest priority, and tells you when to restart. The plugin's page shows the progress.

- It waits until there is internet, 2 GB of free storage, and either a charger or at least 40% battery.
- The first time, it also downloads the build tools. They stay on the device for next time. The kernel source is deleted after each build.
- The new module has to pass the same startup checks as always. If building fails 3 times, the screen stays at 60 Hz and the page offers
  **Try again**.
- **Rebuild now** on the plugin's page does the same at any time, for example if 40 stops working. It needs no terminal and no password.
- Modules for the last few Armada versions are kept, so going back to one of them needs no rebuild.

### Logs
**Logs** on the plugin's page is off by default. When on, mini40 records each screen switch, the startup checks and Android games. Errors,
updates and the last build are always logged.

## If something goes wrong
- **Black screen at 40:** hold the power button until it turns off, then start again. Menus come back at 60 Hz.
- **40 is missing:** `journalctl -b -u odin2mini-80hz` says why the mode is off, and
  `journalctl -b -u odin2mini-80hz-rebuild` what a rebuild did.
- **To report a problem:** turn on **Logs** on the plugin's page, make the problem happen again, then run `bash mini40/collect-logs.sh` and attach `~/mini40-report.txt`. It replaces your user name, but look
  through it before you post it. The installer's own log is `~/mini40-install.log`.

The mode turns itself off if the kernel, device, panel, backlight or kernel layout is not exactly what it was built for, or if 3 starts
in a row end in a crash.

## How it works
| Part | What it does |
|---|---|
| [`kernel/`](kernel/odin2mini_80hz.c) | Module that hooks the MSM display driver. For the 80 Hz mode it selects packed RGB666, turns on 6-bit dithering and turns zone dimming off (backlight register `0x0500`). It reverses all three for any other mode. |
| [`system/`](system) | Startup services. One checks the system, then loads the module before Game Mode starts. The other rebuilds the module after an Armada update. |
| [`session/`](session) | gamescope profile and settings that offer 80 Hz, only while the module is loaded. |
| [`plugin/`](plugin/dist/index.js) | Decky plugin. Removes 16 and 80 from the slider, labels 40, and works around a Steam bug where the slider can jump back after you switch games. Checks for updates, shows rebuilds, and makes 40 work in Android games. |

## What has been tested
On one Odin 2 Mini with Armada `20261226.942092c`, kernel 7.4.0:
- Switching between 40 and other limits, in games and the desktop: 12 times each way in 16-bit and at least 3 in 18-bit, with
  no display link errors logged.
- Building the module from scratch, which gave a file identical to the included one.
- Installing, updating and removing, in a test container with the same kernel.
- Power, whole device with a still picture ([details](docs/SAFETY.md#power-test)). Dark scenes cost more at 40 because zone dimming is off,
  and light scenes cost less:

  | Brightness | Dark scene | Light scene |
  |---|---|---|
  | Low (13 of 255) | no measurable difference | not tested |
  | Middle of the slider (84 of 255) | 14% more | 5% less |
  | Full (255 of 255) | 31% more | 10% less |

- Zone dimming after waking at 40: turns off about 0.4 seconds after the wake. Part of the screen is dark until
  then, because the backlight chip does not answer sooner on my device.

**Not tested yet:** long term use

**Not tested yet:** the automatic rebuild after a real Armada update. The build itself and the steps around it were tested separately.

**Known issue:** after waking at 40, the controls can occasionally lag, with sticks that seem stuck and buttons that need a second press. It
happened 2 times on wakes at 40 and none at 60. The cause is not known and hasn't been reproduced. To clear it, put the device to sleep and wake it again.

**Known issue:** the graphics chip hung twice while Control was running, once at 60 Hz and once at 80 Hz. The errors were graphics memory
faults and mini40 does not touch the graphics chip, but the cause is not known.

## A note for the Armada team
I would be very happy to submit I pr for this if you ever decide to add some sort of 'danger zone' settings menu. I think it would make more sense that way rather than a decky plugin as at the moment it has to be rebuilt after every armada update, followed by the user restarting their device. The kernel part could be a small change to the panel and backlight drivers, with nothing to rebuild after updates.

## Credits
Made by [iloveswiming909](https://github.com/iloveswiming909) with Claude Code. License: [GPL-2.0](LICENSE).
