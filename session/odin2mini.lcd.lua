-- mini40: AYN Odin 2 Mini LCD, ArmadaOS Game Mode: 60 Hz, plus 80 Hz for evenly paced 40 fps.
-- 80 Hz needs the odin2mini_80hz kernel module (18-bit colour). Without it, only stock 60 Hz is offered.
-- ODIN2MINI_80HZ is set by the mini40 block in ~/.config/gamescope-session-plus/sessions.d/steam when the module is loaded.
local ready = os.getenv("ODIN2MINI_80HZ") == "1"

gamescope.config.known_displays.user_odin2mini_lcd = {
    pretty_name = ready and "AYN Odin 2 Mini LCD (60/80 Hz)" or "AYN Odin 2 Mini LCD (60 Hz)",
    -- Order matters: gamescope picks from the end, so only 40 fps uses 80 Hz. 20 fps and the rest use 60.
    dynamic_refresh_rates = ready and { 80, 60 } or { 60 },
    dynamic_modegen = function(base_mode, refresh)
        local mode = base_mode
        if ready and refresh == 80 then
            mode.clock = gamescope.modegen.calc_max_clock(mode, refresh)
            mode.vrefresh = refresh
        end
        return mode
    end,
    matches = function(display)
        if display.device_id == "ayn-odin-2-mini" and display.internal and not display.has_edid then
            return 7000
        end
        return -1
    end,
}
