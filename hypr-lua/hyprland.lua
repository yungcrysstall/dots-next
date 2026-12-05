--  _   _                  _                 _     _____              __ _
-- | | | |                | |               | |   /  __ \            / _(_)
-- | |_| |_   _ _ __  _ __| | __ _ _ __   __| |   | /  \/ ___  _ __ | |_ _  __ _
-- |  _  | | | | '_ \| '__| |/ _` | '_ \ / _` |   | |    / _ \| '_ \|  _| |/ _` |
-- | | | | |_| | |_) | |  | | (_| | | | | (_| |   | \__/\ (_) | | | | | | | (_| |
-- \_| |_/\__, | .__/|_|  |_|\__,_|_| |_|\__,_|    \____/\___/|_| |_|_| |_|\__, |
--         __/ | |                                                          __/ |
--        |___/|_|                                                         |___/
--
-- Github link: https://github.com/swrneko
--
-- Lua config, requires Hyprland >= 0.55 (hyprlang is deprecated since 0.55).
-- Place at ~/.config/hypr/hyprland.lua — if this file exists, Hyprland loads it
-- and ignores hyprland.conf entirely.
--
-- API reference: /usr/share/hypr/stubs/hl.meta.lua (ships with Hyprland)
-- Wiki: https://wiki.hypr.land/Configuring/Start/

-- ======== --
-- FEATURES --
-- ======== --
-- Flip these instead of commenting blocks out.

local features = {
    -- Requires the dynamic-cursors plugin. Loaded below from a local build
    -- (no hyprpm, no root). The load is guarded, so a missing .so is harmless;
    -- set to false if you do not want the tilt/stretch effects at all.
    dynamic_cursors = true,


    -- Uncomment-free NVIDIA setup: set to true on an Nvidia GPU.
    nvidia = false,

    -- Optional user apps at login (telegram, steam, discord, ...).
    extra_autostart = false,
}

-- ======== --
-- PLUGINS --
-- ======== --
-- hyprpm keeps its state under /var/cache and shells out to sudo on every
-- install, so loading a local build directly avoids root entirely.
-- Rebuild after a Hyprland update: make -C ~/.local/src/hypr-dynamic-cursors -j
if features.dynamic_cursors then
    local so = (os.getenv("HOME") or "") .. "/.local/src/hypr-dynamic-cursors/out/dynamic-cursors.so"
    local fh = io.open(so, "r")
    if fh then
        fh:close()
        hl.plugin.load(so)
    end
end

-- Liquid Glass (hyprglass) — optional, off by default. The whole setup lives in
-- liquid-glass.lua and is loaded only while ~/.config/hypr/liquid-glass.enabled
-- exists. Toggle with ~/.local/bin/liquid-glass on|off.
-- Radii and squircle (decoration.rounding / rounding_power) stay in this file
-- and do not depend on glass.
do
    local config_home = os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config")
    local marker = io.open(config_home .. "/hypr/liquid-glass.enabled", "r")
    if marker then
        marker:close()
        package.path = config_home .. "/hypr/?.lua;" .. package.path
        package.loaded["liquid-glass"] = nil  -- перечитать файл при каждом reload
        require("liquid-glass")
    end
end

-- ======== --
-- PROGRAMS --
-- ======== --

local terminal     = "kitty"
local fileManager  = "nemo"
local browser      = "zen-browser"
local taskManager  = terminal .. " -e btop"
local menu         = "noctalia msg panel-toggle launcher"

-- ======== --
-- MONITORS --
-- ======== --
-- Universal fallback. Run `hyprctl monitors` and replace with your own, e.g.:
--   hl.monitor({ output = "DP-1", mode = "2560x1440@144", position = "0x0", scale = 1 })

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-- ========= --
-- AUTOSTART --
-- ========= --
-- Unlike the config body (which re-runs on every reload), "hyprland.start"
-- fires once per session — this is the exec-once equivalent.

hl.on("hyprland.start", function()
    -- Core components
    -- KWallet: первым, до Noctalia и любых приложений, которым нужен Secret Service.
    -- pam_kwallet5.so в /etc/pam.d/ly (auth + session auto_start) запускает
    -- /usr/bin/ksecretd --pam-login: он держит пароль входа и ждёт сокет
    -- /run/user/<uid>/kwallet5.socket. Один вызов pam_kwallet_init в сессии
    -- отдаёт пароль и передаёт демону имя org.freedesktop.secrets. Обычно это
    -- делает XDG-autostart pam_kwallet_init.desktop, но Hyprland XDG-autostart
    -- не обрабатывает. Свой ksecretd НЕ запускать: второй демон захватывает имя,
    -- кошелёк остаётся запертым и KWallet спрашивает пароль на старте.
    hl.exec_cmd("/usr/lib/pam_kwallet_init")

    hl.exec_cmd("hyprpm reload")
    -- Блокировка — через Noctalia (было: hyprlock). Hyprlock и его конфиг оставлены для отката.
    hl.exec_cmd("noctalia -d")

    -- User apps / proxy
    hl.exec_cmd("tg-ws-proxy")

    -- System services
    hl.exec_cmd("/usr/lib/xdg-desktop-portal-hyprland")
    hl.exec_cmd("/usr/lib/xdg-desktop-portal-gtk")
    hl.exec_cmd("xrdb ~/.Xresources")
    hl.exec_cmd("xembedsniproxy") -- wine tray integration

    if features.extra_autostart then
        hl.exec_cmd("Telegram -startintray")
        hl.exec_cmd("udiskie -s -m flat --menu-update-workaround")
        -- Second argument is a window rule applied to the spawned window:
        hl.exec_cmd("steam -silent", { workspace = "10 silent" })
        hl.exec_cmd("discord --start-minimized", { workspace = "10 silent" })
        hl.exec_cmd("zen-browser", { workspace = "1 silent" })
    end
end)

-- ===================== --
-- ENVIRONMENT VARIABLES --
-- ===================== --

hl.env("XDG_CURRENT_DESKTOP", "Hyprland")

-- Qt / GTK scaling
hl.env("QT_SCALE_FACTORS", "1.3")
hl.env("QT_ENABLE_HIGHDPI_SCALING", "1")
hl.env("QT_FONT_DPI", "81")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_SCALE_FACTOR_ROUNDING_POLICY", "RoundPreferFloor")
hl.env("GTK_SCALE", "1")
hl.env("GDK_DPI_SCALE", "1")
hl.env("GTK_USE_PORTAL", "1")

-- Cursor (hyprcursor-capable theme: sharp at any scale + clean magnify)
hl.env("XCURSOR_THEME", "macOS-White")
hl.env("XCURSOR_SIZE", "32")
hl.env("HYPRCURSOR_THEME", "macOS-White")
hl.env("HYPRCURSOR_SIZE", "32")

if features.nvidia then
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("XDG_SESSION_TYPE", "wayland")
    hl.env("GBM_BACKEND", "nvidia-drm")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end

-- =========== --
-- PERMISSIONS --
-- =========== --
-- Only relevant with ecosystem.enforce_permissions = true.
--
-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")

-- ============= --
-- LOOK AND FEEL --
-- ============= --

hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 15,
        border_size = 2,

        col = {
            active_border   = "rgb(7366bd)",
            inactive_border = "rgb(4c4f69)",
        },

        layout                  = "dwindle",
        allow_tearing           = false,
        resize_on_border        = true,
        extend_border_grab_area = 15,
    },

    decoration = {
        rounding           = 22,
        rounding_power     = 4.0,
        active_opacity     = 1.0,
        fullscreen_opacity = 1.0,

        blur = {
            enabled            = true,
            size               = 8,
            passes             = 3,
            new_optimizations  = true,
            popups             = false,
            popups_ignorealpha = 0.15,
            ignore_opacity     = true,
        },

        shadow = {
            enabled = false,
        },

        dim_inactive = true,
        dim_strength = 0.25,
        dim_around   = 0.1,
    },

    input = {
        kb_layout      = "us, ru",
        kb_options     = "grp:alt_shift_toggle",
        force_no_accel = true,
        follow_mouse   = 1,
        sensitivity    = 0,

        touchpad = {
            natural_scroll = false,
        },
    },

    dwindle = {
        -- dwindle:pseudotile was removed upstream; pseudo is a per-window
        -- dispatcher/rule now (see the SUPER + SHIFT + P bind below).
        preserve_split = true,
        force_split    = 2,
    },

    cursor = {
        no_warps            = true,
        no_hardware_cursors = true,
    },

    xwayland = {
        enabled              = true,
        force_zero_scaling   = true,
        use_nearest_neighbor = true,
    },

    group = {
        auto_group = false,
    },

    misc = {
        force_default_wallpaper   = 0,
        disable_hyprland_logo     = true,
        layers_hog_keyboard_focus = true,
    },

    animations = {
        enabled = true,
    },
})

-- Plugin options live under the `plugin` table. Hyprland's Lua API rewrites
-- `plugin:dynamic-cursors:mode` to `plugin.dynamic_cursors.mode` (':' -> '.',
-- '-' -> '_'), so the plugin name is spelled with an underscore here.
-- The get_config guard matters on the very first parse of a session: the .so
-- is not loaded yet, so these keys do not exist and would error.
if features.dynamic_cursors and hl.get_config("plugin.dynamic_cursors.mode") then
    hl.config({
        plugin = {
            dynamic_cursors = {
                enabled   = true,
                mode      = "tilt",
                threshold = 1,

                rotate  = { length = 20, offset = 0.0 },
                tilt    = { limit = 5000, activation = "negative_quadratic", window = 100, full = 60 },
                stretch = { limit = 3000, activation = "quadratic", window = 100 },
                shake   = { enabled = false },

                hyprcursor = {
                    nearest    = 1,
                    enabled    = true,
                    resolution = -1,
                    fallback   = "clientside",
                },
            },
        },
    })
end

-- ========== --
-- ANIMATIONS --
-- ========== --
-- Curves are named separately, then referenced by animation leaves.
-- Bezier points from the old config map 1:1 onto {x1,y1},{x2,y2}.

hl.curve("wind",   { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1 } } })
hl.curve("winIn",  { type = "bezier", points = { { 0.1, 1 }, { 0.1, 1.05 } } })
hl.curve("winOut", { type = "bezier", points = { { 0.3, 0 }, { 0, 1 } } })
hl.curve("layIn",  { type = "bezier", points = { { 0.1, 1 }, { 0.1, 1.1 } } })
hl.curve("layOut", { type = "bezier", points = { { 0.3, 0 }, { 0, 1 } } })
hl.curve("liner",  { type = "bezier", points = { { 1, 1 }, { 1, 1 } } })

hl.animation({ leaf = "windows",             enabled = true, speed = 6,  bezier = "wind",   style = "slide" })
hl.animation({ leaf = "windowsIn",           enabled = true, speed = 6,  bezier = "winIn",  style = "slide" })
hl.animation({ leaf = "windowsOut",          enabled = true, speed = 6,  bezier = "winOut", style = "slide" })
hl.animation({ leaf = "windowsMove",         enabled = true, speed = 6,  bezier = "wind",   style = "slide" })
hl.animation({ leaf = "border",              enabled = true, speed = 1,  bezier = "liner" })
hl.animation({ leaf = "borderangle",         enabled = true, speed = 30, bezier = "liner",  style = "loop" })
hl.animation({ leaf = "fade",                enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "workspaces",          enabled = true, speed = 5,  bezier = "wind" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 5,  bezier = "winIn",  style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 6,  bezier = "winOut", style = "slidevert" })
hl.animation({ leaf = "layersIn",            enabled = true, speed = 5,  bezier = "layIn",  style = "slide" })
hl.animation({ leaf = "layersOut",           enabled = true, speed = 5,  bezier = "layOut", style = "slide" })

-- ======== --
-- KEYBINDS --
-- ======== --

local mainMod = "SUPER"

local function bind(keys, dispatcher, opts)
    return hl.bind(mainMod .. " + " .. keys, dispatcher, opts)
end

-- Program launch
bind("Return", hl.dsp.exec_cmd(terminal))
bind("E",      hl.dsp.exec_cmd(fileManager))
bind("Y",      hl.dsp.exec_cmd(browser))
bind("Space",  hl.dsp.exec_cmd(menu))
bind("U",      hl.dsp.exec_cmd(taskManager))

-- ======== --
-- MINIMIZE --
-- ======== --
-- В Hyprland нет настоящего «свернуть»: окно прячется на спец-стол
-- special:minimized (тот же механизм, что у scratchpad). «Свернуть всё» —
-- тот же приём для текущего стола, повторное нажатие возвращает окна.

local MINIMIZED_WS   = "minimized"
local MINIMIZED_FULL = "special:" .. MINIMIZED_WS

local function move_windows_to(windows, workspace)
    for _, w in ipairs(windows) do
        hl.dispatch(hl.dsp.window.move({
            workspace = workspace,
            window    = w,
            follow    = false, -- не уводить вид на полку
        }))
    end
end

local function toggle_minimize_all()
    local ws = hl.get_active_workspace() -- обычный стол, даже если показана полка
    if not ws then return end

    local special = hl.get_active_special_workspace()
    local shelf = hl.get_workspace(MINIMIZED_FULL)
    local shelved = shelf and hl.get_workspace_windows(shelf) or {}
    local on_desk = hl.get_workspace_windows(ws)

    -- Разворачиваем: полка открыта ИЛИ стол пуст, а на полке есть окна.
    local shelf_open = special ~= nil and special.name == MINIMIZED_FULL
    if shelf_open or (#shelved > 0 and #on_desk == 0) then
        if shelf_open then
            hl.dispatch(hl.dsp.workspace.toggle_special(MINIMIZED_WS))
        end
        move_windows_to(shelved, ws.name)
        return
    end

    -- Сворачиваем все окна текущего стола.
    move_windows_to(on_desk, MINIMIZED_FULL)
end

-- Свернуть только активное (выбранное) окно на ту же полку.
local function minimize_active_window()
    local win = hl.get_active_window()
    if not win then return end
    move_windows_to({ win }, MINIMIZED_FULL)
end

-- ========== --
-- COMPACTION --
-- ========== --
-- Уплотнение рабочих столов: занятые столы перенумеровываются подряд с 1,
-- поэтому между ними не остаётся пустых (окна со стола 3 переезжают на 2).
-- Срабатывает после закрытия окна, переноса окна на другой стол и
-- переключения стола. Переносы «тихие» (follow = false), чтобы вид не прыгал;
-- если при этом опустел текущий стол, фокус переводится на новый номер.

local compact_timer = nil
local compact_busy  = false

local function compact_workspaces()
    -- Пока на полке «свёрнутых» есть окна, текущий стол выглядит пустым
    -- только потому, что мы сами его опустошили — не трогаем нумерацию.
    local shelf = hl.get_workspace(MINIMIZED_FULL)
    if shelf and #hl.get_workspace_windows(shelf) > 0 then return end
    -- Открытый спец-стол (scratchpad) тоже не повод что-то переставлять.
    if hl.get_active_special_workspace() then return end

    local occupied = {}
    for _, w in ipairs(hl.get_workspaces()) do
        if not w.special and (w.id or 0) > 0 and (w.windows or 0) > 0 then
            occupied[#occupied + 1] = w
        end
    end
    if #occupied < 2 then return end
    table.sort(occupied, function(a, b) return a.id < b.id end)

    local active  = hl.get_active_workspace()
    local active_id = active and active.id or nil
    local focus_target = nil

    compact_busy = true
    local target = 1
    local ok, err = pcall(function()
        for _, w in ipairs(occupied) do
            if w.id ~= target then
                for _, win in ipairs(hl.get_workspace_windows(w)) do
                    hl.dispatch(hl.dsp.window.move({
                        workspace = target,
                        window    = win,
                        follow    = false,
                    }))
                end
                if w.id == active_id then focus_target = target end
            end
            target = target + 1
        end
    end)
    compact_busy = false
    if not ok then
        -- не оставляем флаг залипшим и не роняем обработчик события
        print("compaction error: " .. tostring(err))
        return
    end

    if focus_target then
        hl.dispatch(hl.dsp.focus({ workspace = focus_target }))
    end
end

local function schedule_compact()
    if compact_busy or compact_timer then return end
    compact_timer = hl.timer(function()
        compact_timer = nil
        compact_workspaces()
    end, { timeout = 200, type = "oneshot" })
end

hl.on("window.destroy",           schedule_compact)
hl.on("window.move_to_workspace", schedule_compact)
hl.on("workspace.active",         schedule_compact)

-- Window mode
bind("M",         hl.dsp.workspace.toggle_special("magic"))
bind("SHIFT + F", hl.dsp.window.fullscreen({ action = "toggle" }))
bind("SHIFT + T", hl.dsp.layout("togglesplit"))
bind("SHIFT + M", hl.dsp.window.move({ workspace = "special:magic" }))
bind("SHIFT + S", hl.dsp.window.float({ action = "toggle" }))
bind("SHIFT + P", hl.dsp.window.pseudo({ action = "toggle" }))

-- System
bind("Q",               hl.dsp.window.close())  -- закрыть окно
bind("D",               toggle_minimize_all)    -- свернуть/развернуть все окна стола
bind("SHIFT + D",       minimize_active_window) -- свернуть только выбранное окно
bind("SHIFT + ALT + E", hl.dsp.exit())
bind("SHIFT + CONTROL + L", hl.dsp.exec_cmd("noctalia msg session lock"))
bind("I",               hl.dsp.exec_cmd("noctalia msg settings-open"))  -- настройки Noctalia
bind("V",               hl.dsp.exec_cmd("noctalia msg panel-toggle clipboard"))  -- история буфера обмена

-- Brightness (DDC/CI через Noctalia: монитор + OSD; brightnessctl тут не подходит —
-- у ПК нет backlight-устройства, он менял яркость LED сетевой карты)
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("noctalia msg brightness-up"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("noctalia msg brightness-down"), { locked = true, repeating = true })

-- На этой клавиатуре нет клавиш яркости (проверено по KEY-битмапу), поэтому дублируем
bind("minus", hl.dsp.exec_cmd("noctalia msg brightness-down"), { repeating = true })
bind("equal", hl.dsp.exec_cmd("noctalia msg brightness-up"),   { repeating = true })

-- Volume & media (WirePlumber + playerctl)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),        { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),       { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),     { locked = true })
hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("playerctl play-pause"),                             { locked = true })
hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("playerctl next"),                                   { locked = true })
hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("playerctl previous"),                               { locked = true })

-- Alt-tab-ish cycling
bind("Tab", hl.dsp.window.cycle_next({ next = false }))
hl.bind("ALT + Tab", hl.dsp.exec_cmd("noctalia msg window-switcher hold"))

-- Screenshots (region to clipboard / region to clipboard + file)
-- Через родной скриншотер Noctalia, а не grim+slurp: slurp — это layer-surface
-- с эксклюзивным вводом, из-за него панели Noctalia (контрол-центр, лаунчер)
-- закрываются потерей фокуса и в кадр не попадают. `--freeze-screen` замораживает
-- кадр до появления оверлея выделения, поэтому панели в снимке остаются.
hl.bind("Print", hl.dsp.exec_cmd(
    [[noctalia msg screenshot-region --freeze-screen --copy-to-clipboard ]] ..
    [[--no-save-to-file --no-annotate]]
))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(
    [[noctalia msg screenshot-region --freeze-screen --save-to-file ]] ..
    [[--copy-to-clipboard --directory ~/Pictures/Screenshots --no-annotate]]
))

-- Screenshots (весь экран — по фокусному монитору)
hl.bind("SUPER + Alt + Print", hl.dsp.exec_cmd(
    [[noctalia msg screenshot-fullscreen --save-to-file --copy-to-clipboard ]] ..
    [[--directory ~/Pictures/Screenshots --no-annotate]]
))

-- Focus / move / resize with HJKL
local directions = { H = "left", L = "right", K = "up", J = "down" }
local resizeStep = { H = { -20, 0 }, L = { 20, 0 }, K = { 0, -20 }, J = { 0, 20 } }

for key, dir in pairs(directions) do
    bind(key, hl.dsp.focus({ direction = dir }))
    bind("SHIFT + " .. key, hl.dsp.window.swap({ direction = dir }))
    bind("ALT + " .. key, hl.dsp.window.move({ direction = dir }))

    local step = resizeStep[key]
    bind("CONTROL + " .. key,
        hl.dsp.window.resize({ x = step[1], y = step[2], relative = true }),
        { repeating = true })
end

-- Cycle only floating / only tiled windows
-- (the old focuswindow tiled|floating selector is gone; cycle_next filters instead)
bind("N",         hl.dsp.window.cycle_next({ floating = true }))
bind("SHIFT + N", hl.dsp.window.cycle_next({ tiled = true }))

-- Workspaces
for i = 1, 10 do
    local key = i % 10 -- workspace 10 sits on key 0
    bind(tostring(key), hl.dsp.focus({ workspace = i }))
    bind("SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

bind("mouse_down", hl.dsp.focus({ workspace = "e+1" }))
bind("mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Move / resize with the mouse
bind("mouse:272", hl.dsp.window.drag(),   { mouse = true })
bind("mouse:273", hl.dsp.window.resize(), { mouse = true })

-- ============ --
-- WINDOW RULES --
-- ============ --

hl.window_rule({
    name  = "waydroid-fullscreen",
    match = { class = "Waydroid" },
    float      = true,
    fullscreen = true,
})

hl.window_rule({
    name    = "xwayland-no-blur",
    match   = { xwayland = true },
    no_blur = true,
})

hl.window_rule({
    name             = "xwayland-float-no-initial-focus",
    match            = { xwayland = true, float = true },
    no_initial_focus = true,
})

hl.window_rule({
    name   = "float-no-dim",
    match  = { float = true },
    no_dim = true,
})

hl.window_rule({
    name   = "dialogs-float-center",
    match  = { title = "^(Open|Save|Choose|Select|Library|File Upload|Choose wallpaper)(.*)$" },
    float  = true,
    center = true,
})

-- =========== --
-- LAYER RULES --
-- =========== --
-- Layer rules are top-level now — they are not part of the decoration block.

hl.layer_rule({
    name  = "noctalia-blur",
    match = { namespace = "^noctalia-(bar|desktop-widget)-.*$" },
    blur         = true,
    ignore_alpha = 0.35,
})

hl.layer_rule({
    name      = "fade-logout-dialog",
    match     = { namespace = "logout_dialog" },
    animation = "fade",
})

hl.layer_rule({
    name      = "fade-selection",
    match     = { namespace = "selection" },
    animation = "fade",
})

-- =============== --
-- WORKSPACE RULES --
-- =============== --

-- Рабочие столы без имён: в баре показываются их номера (арабские цифры).

-- For Noctalia Color templates
-- noctalia.lua генерирует сам Noctalia; на свежей установке файла может ещё не быть,
-- поэтому require под pcall, чтобы Hyprland не падал на старте.
local ok, noctalia = pcall(require, "noctalia")
if ok then noctalia.apply_theme() end
