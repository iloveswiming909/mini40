// mini40: makes Steam's frame limit slider offer 12, 15, 20, 30, 40 and 60 only, and labels 40.
// It does nothing unless the built-in screen offers 80 Hz, which means the mini40 kernel module is running.
const FPS = [12, 15, 20, 30, 40, 60];
const LABEL_40 = "40FPS Limited Color";
const SETTING = "gamescope_app_target_framerate";
const SETTING_FIELD = 21002; // Steam's number for that setting
const { callable, addEventListener, removeEventListener, toaster } =
    window.__DECKY_SECRET_INTERNALS_DO_NOT_USE_OR_YOU_WILL_BE_FIRED_deckyLoaderAPIInit.connect(2, "Mini40");
const backend = { status: callable("status"), check: callable("check"), update: callable("update"), rebuild: callable("rebuild"), set_logs: callable("set_logs") };
const STATE_KEY = ["GamescopeService", "State"];

let active = false; // true while the 80 Hz mode is on offer
let stopped = false; // set when the plugin is removed: Steam's data then passes through untouched
let timer;

let logs = false; // the Logs switch
const log = (...a) => { if (logs) console.log("[mini40]", ...a); };

// ---- 1. The lock. Every Steam slider reads its choices from this one state object, so 80 is removed here. ----
function lock(state) {
    const d = state?.active_display_info;
    if (stopped || !d) return state;
    if (d.is_external || !d.supported_refresh_rates?.includes(80)) {
        // Already locked data has no 80 in it. Only a different screen or a missing module turns this off.
        if (d.is_external || d.mini40 !== true) active = false;
        return state;
    }
    active = true;
    return { ...state, active_display_info: { ...d, supported_refresh_rates: [60], supported_frame_rates: FPS, mini40: true } };
}

// Steam's data library calls this with every new result, before anything is drawn.
function share(previous, next) {
    const locked = lock(next);
    try { return JSON.stringify(previous) === JSON.stringify(locked) ? previous : locked; } catch { return locked; }
}

// ---- 2. The label, and a fix for a choice that Steam forgets to save. ----
function varint(n) { const b = []; while (n > 127) { b.push((n & 127) | 128); n >>>= 7; } b.push(n); return b; }
const encode = (fps) => btoa(String.fromCharCode(...varint(SETTING_FIELD << 3), ...varint(fps)));
const current = () => window.settingsStore?.clientSettings?.[SETTING];

// Steam's slider keeps its last value when you switch games. Choosing that same value in the next game is then
// never saved, and the slider jumps back. If the choice has not been saved after a moment, save it.
function onChange(fps) {
    clearTimeout(timer);
    const before = current(), app = window.Router?.MainRunningApp?.appid;
    timer = setTimeout(() => {
        if (!active || !FPS.includes(fps) || current() === fps || current() !== before || window.Router?.MainRunningApp?.appid !== app) return;
        log(`saving ${fps}, Steam had kept ${before}`);
        SteamClient.Settings.SetSetting(encode(fps));
    }, 900);
}

function adjust(props) {
    if (!active || !props || props.setting !== SETTING || !props.renderValue) return props;
    const steamLabel = props.renderValue, steamChange = props.onChange;
    return { ...props,
             renderValue: (v) => v === 40 ? LABEL_40 : steamLabel(v),
             onChange: (v, ...rest) => { onChange(v); steamChange?.(v, ...rest); } };
}

// Other code sometimes puts Steam's original function back, which would drop our label. Using a getter and setter
// keeps us in place whatever is written there. The `inside` flag stops two wrappers from calling each other forever.
function patchJsx() {
    const base = SP_JSX.jsx;
    let next = base, inside = false;
    const ours = function (type, props, ...rest) {
        if (inside) return base.call(this, type, props, ...rest);
        inside = true;
        try { return next.call(this, type, adjust(props), ...rest); } finally { inside = false; }
    };
    Object.defineProperty(SP_JSX, "jsx", {
        configurable: true, enumerable: true, get: () => ours,
        set: (f) => { next = f === ours ? base : f; log("another plugin changed SP_JSX.jsx, label kept"); },
    });
    return () => Object.defineProperty(SP_JSX, "jsx", { configurable: true, enumerable: true, writable: true, value: next });
}

// ---- 3. The page in the Decky menu, with the update buttons. ----
const h = (type, props, ...children) => SP_REACT.createElement(type, props, ...children);

// The outline of a monitor with 40Hz in it. It takes the menu's text color.
const icon = () => h("svg", { viewBox: "0 0 32 28", width: "1.3em", height: "1.14em", fill: "none", stroke: "currentColor", strokeWidth: 2, strokeLinecap: "round", strokeLinejoin: "round" },
    h("rect", { x: 1, y: 1, width: 30, height: 20, rx: 3 }),
    h("path", { d: "M16 21v5M10 27h12" }),
    h("text", { x: 16, y: 14.8, textAnchor: "middle", fill: "currentColor", stroke: "none", fontSize: 10.5, fontWeight: 700, fontFamily: "Arial, sans-serif", textLength: 25, lengthAdjust: "spacingAndGlyphs" }, "40Hz"));

function askRestart(title, text) {
    DFL.showModal(h(DFL.ConfirmModal, {
        strTitle: title, strDescription: `${text} Restarting closes any running game.`,
        strOKButtonText: "Restart Now", strCancelButtonText: "Later", onOK: () => SteamClient.System.RestartPC(),
    }));
}

const restartForUpdate = (s) => askRestart("mini40 was updated", `Version ${s.installed} is installed. It takes effect after a restart.`);
const restartForModule = () => askRestart("40 fps mode is ready", "It was rebuilt for your Armada version and works after a restart.");

function when(seconds) {
    return seconds ? new Date(seconds * 1000).toLocaleString([], { dateStyle: "medium", timeStyle: "short" }) : "never";
}

function Page() {
    const [state, setState] = SP_REACT.useState(null);
    const [busy, setBusy] = SP_REACT.useState("");
    const [error, setError] = SP_REACT.useState("");
    SP_REACT.useEffect(() => {
        const refresh = () => backend.status().then(setState, (e) => setError(String(e)));
        refresh();
        const l = addEventListener("mini40_module", refresh);
        return () => removeEventListener("mini40_module", l);
    }, []);
    const setLogs = (on) => backend.set_logs(on).then((s) => { logs = s.logs; setState(s); }, (e) => setError(String(e)));
    const act = async (name, after) => {
        setBusy(name); setError("");
        try {
            const s = await backend[name]();
            setState(s); setError(s.error);
            if (!s.error) after?.(s);
        } catch (e) { setError(String(e)); } finally { setBusy(""); }
    };
    const row = (key, ...children) => h(DFL.PanelSectionRow, { key }, ...children);
    const button = (key, label, onClick, description) => row(key, h(DFL.ButtonItem, { layout: "below", disabled: !!busy || !state, onClick, description }, label));
    // While the module is still being built, a restart would only make it start over.
    const m = state?.module, building = m?.state === "building" || m?.state === "waiting";
    const text = error || (!state ? "" : state.restart ? `Version ${state.installed} is installed. ${building ? "Restart when the rebuild is done." : "Restart to use it."}`
        : state.available ? `Version ${state.latest} is available.` : state.checked ? "You have the latest version." : "");
    return h(SP_REACT.Fragment, null,
        h(DFL.PanelSection, null, row("about", h("div", null, "Set the frame limit to 40 in the Performance tab. The screen then runs at 80 Hz with limited color and no zone dimming. Every other limit uses the normal 60 Hz screen.")),
            m && row("module", h(DFL.Field, { label: "40 fps mode", description: m.text, focusable: true }, { on: "On", ready: "Restart needed", building: "Rebuilding…", waiting: "Waiting", failed: "Failed", off: "Off" }[m.state])),
            m?.state === "ready" && button("module-restart", "Restart…", restartForModule),
            m && !building && m.state !== "ready" && button("module-rebuild", busy === "rebuild" ? "Starting…" : m.state === "failed" ? "Try again" : "Rebuild now", () => act("rebuild"),
                "Only needed if 40 stops working. After an Armada update this happens by itself. Needs internet and takes a few minutes.")),
        h(DFL.PanelSection, { title: "Updates" },
            row("version", h(DFL.Field, { label: "Version", description: text, focusable: true }, state?.running ?? "")),
            state?.available && button("update", busy === "update" ? "Updating…" : `Update to ${state.latest}`, () => act("update", (s) => ["building", "waiting"].includes(s.module.state) || restartForUpdate(s))),
            state?.restart && !building && button("restart", "Restart…", () => restartForUpdate(state)),
            button("check", busy === "check" ? "Checking…" : "Check for updates", () => act("check"), `Last check: ${when(state?.checked)}. Also checks by itself once a day.`)),
        h(DFL.PanelSection, { title: "Problems" },
            row("logs", h(DFL.ToggleField, { label: "Logs", checked: !!state?.logs, disabled: !state, onChange: setLogs, bottomSeparator: "none",
                description: "Off by default. Turn on before reporting a problem, to record screen switches. Errors, updates and builds are always logged." }))));
}

function index() {
    stopped = false;
    const undoJsx = patchJsx();
    const client = DFL.findModuleExport((e) => e?.getQueryCache && e?.setQueryDefaults);
    const relock = () => { const s = client.getQueryData(STATE_KEY); if (s && lock(s) !== s) client.setQueryData(STATE_KEY, lock(s)); };
    let stop = () => {};
    if (client) {
        client.setQueryDefaults(STATE_KEY, { structuralSharing: share });
        relock();
        // Safety net, in case Steam ever stores a result without going through share().
        stop = client.getQueryCache().subscribe((e) => { if (e.query?.queryKey?.[1] === STATE_KEY[1] && e.type === "updated") relock(); });
        backend.status().then((s) => { logs = s.logs; log("loaded,", active ? "80 Hz mode available, slider locked" : "80 Hz mode not available, nothing changed"); }).catch(() => {});
    } else console.error("[mini40] Steam's display data was not found, so 80 cannot be hidden. Steam has probably changed.");
    const found = addEventListener("mini40_update", (version) => toaster.toast({ title: "mini40", body: `Version ${version} is available. Update it in the Decky menu.`, logo: icon() }));
    const rebuilt = addEventListener("mini40_module", (state, body) => toaster.toast({ title: "mini40", body, logo: icon(), ...(state === "ready" ? { onClick: restartForModule } : {}) }));
    return {
        name: "Mini40",
        titleView: h("div", { className: DFL.staticClasses.Title }, "Mini40"),
        content: h(Page),
        icon: icon(),
        onDismount: () => {
            stopped = true; active = false; clearTimeout(timer); stop(); undoJsx(); removeEventListener("mini40_update", found); removeEventListener("mini40_module", rebuilt);
            client?.setQueryDefaults(STATE_KEY, {});
            client?.invalidateQueries({ queryKey: STATE_KEY });
        },
    };
}
export { index as default, lock, adjust, encode };
