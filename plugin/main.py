# mini40's background part: looks for a newer version once a day, and installs it only when the button is pressed.
# It runs as root because an update also replaces the kernel module and its startup service.
import asyncio, json, os, pwd, re, shutil, subprocess, time
from pathlib import Path
import decky

VERSION_URL = "https://raw.githubusercontent.com/iloveswiming909/mini40/main/plugin/package.json"
SOURCE_URL = "https://codeload.github.com/iloveswiming909/mini40/tar.gz/refs/heads/main"
STATE = Path("/var/lib/odin2mini-80hz/update-check.json")
WORK = Path("/var/lib/odin2mini-80hz/update")
REBUILD = Path("/var/lib/odin2mini-80hz/rebuild.json")  # written by system/after-update.sh
MODULE = Path("/sys/module/odin2mini_80hz")
LOGS = Path("/var/lib/odin2mini-80hz/logs")  # exists while the Logs switch is on. load.sh reads it too.
# gamescope only changes the refresh rate while a game is open, but it does not count Android games, because it only looks at
# X11 windows. With this setting at 0 it goes by the app in front instead, whatever kind it is. Steam's own value is 1.
PRESENCE = "GAMESCOPE_DISPLAY_DYNAMIC_REFRESH_BASED_ON_GAME_PRESENCE"
CGROUPS = Path("/sys/fs/cgroup/user.slice")
DAY, HOUR = 86400, 3600


def note(*args):  # optional log lines. Errors and updates are always logged.
    if LOGS.exists():
        decky.logger.info(*args)


def run(*cmd, timeout, **options):
    # Decky brings its own libraries, which break system programs, so those settings are left out.
    env = {k: v for k, v in os.environ.items() if k not in ("LD_LIBRARY_PATH", "LD_PRELOAD", "PYTHONHOME", "PYTHONPATH")}
    env["PATH"] = "/usr/bin:/usr/sbin:/bin:/sbin"
    return subprocess.run(cmd, env=env, timeout=timeout, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, **options)


def download(url, target, limit, timeout):
    r = run("curl", "-fsSL", "--proto", "=https", "--max-filesize", str(limit), "-o", str(target), url, timeout=timeout)
    if r.returncode:
        decky.logger.error("download failed: %s", r.stdout.strip())
        raise RuntimeError("Could not reach GitHub. Check your internet connection.")


def version_in(folder):
    v = json.loads((Path(folder) / "package.json").read_text())["version"]
    if not re.fullmatch(r"\d+(\.\d+){1,3}", v):
        raise ValueError(f"unexpected version: {v!r}")
    return v


def newer(a, b):
    return bool(a) and [int(x) for x in a.split(".")] > [int(x) for x in b.split(".")]


# What the 40 fps mode is doing: on, waiting, building, ready (after a restart), failed or off.
def module_state():
    try:
        s = json.loads(REBUILD.read_text())
        if s["boot"] == Path("/proc/sys/kernel/random/boot_id").read_text().strip():
            return {"state": s["state"], "text": s["text"]}
    except (OSError, ValueError, KeyError):
        pass
    if MODULE.is_dir():
        return {"state": "on", "text": "Available."}
    return {"state": "off", "text": "Off. The screen stays at the normal 60 Hz. The README on GitHub says how to find out why."}


def android_game_running(uid):
    # Lepton runs each Android game from Steam in a group of its own, which is gone when the game closes.
    return any(CGROUPS.glob(f"user-{uid}.slice/user@{uid}.service/lepton.slice/lepton-steamlaunch.slice/lepton-steamlaunch-*.slice"))


def presence(uid, value=None):
    # Reads or sets the gamescope setting, as the user who runs Game Mode. Gives back what it is now, or None.
    try:
        env = dict(x.split("=", 1) for x in Path(f"/run/user/{uid}/gamescope-environment").read_text().split())
        cmd = ["xprop", "-display", env["DISPLAY"], "-root"]
        # Not through runuser, which writes to the system log every time.
        who = {"user": uid, "group": pwd.getpwuid(uid).pw_gid, "extra_groups": []}
        if value is not None:
            run(*cmd, "-f", PRESENCE, "32c", "-set", PRESENCE, str(value), timeout=5, **who)
        m = re.search(r"= (\d+)\s*$", run(*cmd, PRESENCE, timeout=5, **who).stdout)
        return int(m[1]) if m else None
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        return None


class Plugin:
    async def _main(self):
        self.running = version_in(decky.DECKY_PLUGIN_DIR)
        self.busy = asyncio.Lock()
        self.presence_changed = False
        try:
            self.saved = json.loads(STATE.read_text())
        except (OSError, ValueError):
            self.saved = {}
        self.tasks = [asyncio.create_task(self.daily()), asyncio.create_task(self.watch_module()), asyncio.create_task(self.watch_android())]

    async def _unload(self):
        for t in self.tasks:
            t.cancel()

        if self.presence_changed:
            await asyncio.to_thread(presence, pwd.getpwnam(decky.DECKY_USER).pw_uid, 1)

    # Lets 40 work in Android games. Only the 80 Hz mode needs this, so without the module nothing is touched.
    async def watch_android(self):
        uid, checked = pwd.getpwnam(decky.DECKY_USER).pw_uid, 0
        while True:
            android = MODULE.is_dir() and android_game_running(uid)
            if not android:
                checked = 0
            # Once it is set, look only once a minute whether Steam changed it back.
            if android and time.monotonic() - checked > 60 and (before := await asyncio.to_thread(presence, uid)) is not None:
                checked = time.monotonic()
            else:
                before = None
            if before == 1:
                self.presence_changed = True
                now = await asyncio.to_thread(presence, uid, 0)
                note("Android game open, refresh rate follows the app in front: %s", now == 0)
            elif self.presence_changed and not android:
                if await asyncio.to_thread(presence, uid, 1) == 1:
                    self.presence_changed = False
                    note("Android game closed, Steam's setting is back")
            await asyncio.sleep(5)

    # Tells the plugin's page when a rebuild starts, finishes or needs something.
    async def watch_module(self):
        told = "on"
        await asyncio.sleep(30)  # Game Mode is still starting
        while True:
            m = module_state()
            if m["text"] != told and m["state"] in ("waiting", "building", "ready", "failed"):
                await decky.emit("mini40_module", m["state"], m["text"])
            told = m["text"]
            await asyncio.sleep(15)

    async def set_logs(self, on):
        LOGS.parent.mkdir(parents=True, exist_ok=True)
        LOGS.touch() if on else LOGS.unlink(missing_ok=True)
        try:
            (MODULE / "parameters/logs").write_text("1" if on else "0")  # at once, without a restart
        except OSError:
            pass  # the module is not loaded, or is from before 1.2.4
        return await self.status()

    # The rebuild button. The plugin already runs as root, so no password is needed.
    async def rebuild(self):
        STATE.parent.mkdir(parents=True, exist_ok=True)
        (STATE.parent / "rebuild-requested").touch()
        r = await asyncio.to_thread(run, "systemctl", "restart", "odin2mini-80hz-rebuild.service", timeout=60)
        await asyncio.sleep(2)
        return {**await self.status(), "error": "" if r.returncode == 0 else "The rebuild could not be started."}

    # Wakes up once an hour, but only goes online if the last successful check was a day ago.
    async def daily(self):
        await asyncio.sleep(60)
        while True:
            if not 0 <= time.time() - self.saved.get("checked", 0) < DAY:
                s = await self.check()
                if s["available"] and self.saved.get("told") != s["latest"]:
                    self.save(told=s["latest"])
                    await decky.emit("mini40_update", s["latest"])
            await asyncio.sleep(HOUR)

    def save(self, **values):
        self.saved.update(values)
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps(self.saved))

    async def status(self):
        installed = version_in(decky.DECKY_PLUGIN_DIR)
        latest = self.saved.get("latest")
        return {"running": self.running, "installed": installed, "latest": latest, "checked": self.saved.get("checked", 0),
                "available": newer(latest, installed), "restart": installed != self.running, "module": module_state(), "logs": LOGS.exists(), "error": ""}

    async def check(self):
        error = ""
        try:
            async with self.busy:
                latest = await asyncio.to_thread(self.fetch_version)
                self.save(latest=latest, checked=int(time.time()))
        except Exception as e:
            decky.logger.error("check failed: %r", e)
            error = str(e) if isinstance(e, RuntimeError) else "The check failed. The details are in the plugin's log."
        return {**await self.status(), "error": error}

    async def update(self):
        error = ""
        try:
            async with self.busy:
                await asyncio.to_thread(self.install)
        except Exception as e:
            decky.logger.error("update failed: %r", e)
            error = str(e) if isinstance(e, RuntimeError) else "The update failed. The details are in the plugin's log."
        return {**await self.status(), "error": error}

    def fresh_folder(self):
        if WORK.exists():
            shutil.rmtree(WORK)
        WORK.mkdir(parents=True, mode=0o755)

    def fetch_version(self):
        self.fresh_folder()
        try:
            download(VERSION_URL, WORK / "package.json", 100_000, 40)
            return version_in(WORK)
        finally:
            shutil.rmtree(WORK, ignore_errors=True)

    def install(self):
        self.fresh_folder()
        try:
            download(SOURCE_URL, WORK / "mini40.tar.gz", 100_000_000, 600)
            new = WORK / "mini40"
            new.mkdir(mode=0o755)
            r = run("tar", "xzf", str(WORK / "mini40.tar.gz"), "-C", str(new), "--strip-components=1", "--no-same-owner", timeout=120)
            if r.returncode:
                raise RuntimeError("The download was incomplete. Please try again.")
            if not newer(version_in(new / "plugin"), version_in(decky.DECKY_PLUGIN_DIR)):
                raise RuntimeError("GitHub does not have a newer version right now.")
            r = run("bash", str(new / "system/update.sh"), decky.DECKY_USER, decky.DECKY_USER_HOME, timeout=300)
            decky.logger.info("update.sh, exit %s:\n%s", r.returncode, r.stdout)
            if r.returncode:
                raise RuntimeError((r.stdout.strip().splitlines() or ["The update failed."])[-1])
        finally:
            shutil.rmtree(WORK, ignore_errors=True)
