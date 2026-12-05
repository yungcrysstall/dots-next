-- Liquid Glass (hyprglass) — optional setup, kept out of hyprland.lua.
--
-- It is loaded only when ~/.config/hypr/liquid-glass.enabled exists.
-- Use ~/.local/bin/liquid-glass on|off (or the file marker directly).
-- Radii and squircle (decoration.rounding / rounding_power) are NOT here:
-- they stay active in hyprland.lua even when glass is off.

if not hl.plugin.hyprglass then
    hl.plugin.load((os.getenv("HOME") or "") .. "/.local/src/hyprglass/hyprglass.so")
end

if hl.plugin.hyprglass then
    local hg = hl.plugin.hyprglass

    hg.config({
        enabled        = true,
        default_theme  = "dark",
        default_preset = "clear",
        tint_color     = 0x00000000,
        layers         = { enabled = true },
    })

    -- Панели. "pomme" — встроенный пресет Apple-liquid-glass. Поверх него
    -- "panel": у панелей маленькая высота, поэтому кромка задаётся в пикселях,
    -- а линза/фаска усиливаются, иначе на ровных обоях эффект не виден.
    hg.preset("panel", {
        inherits             = "pomme",
        edge_thickness_px    = 14,
        edge_height          = 22,
        refraction_strength  = 0.7,
        specular_strength    = 0.9,
        bevel_strength       = 0.5,
        bevel_size           = 1.5,
        fresnel_strength     = 0.7,
        glass_opacity        = 1.0,
    })

    -- У карточек виджетов нет 1px-бордера Noctalia, поэтому фаска уже и ярче.
    hg.preset("widget", {
        inherits          = "panel",
        specular_strength = 1.0,
        bevel_strength    = 1.0,
        bevel_size        = 1.0,
    })

    -- contour: кромка идёт по форме, которую рисует приложение.
    -- popups: тултипы и меню, которые бар/док открывают как xdg-popup.
    hg.layer("noctalia-bar-default", {
        preset = "panel", mask_mode = "contour", mask_threshold = 0.05,
        popups = { enabled = true, mask_mode = "contour", mask_threshold = 0.15 },
    })
    hg.layer("noctalia-dock", {
        preset = "panel", mask_mode = "contour", mask_threshold = 0.05,
        popups = { enabled = true, mask_mode = "contour", mask_threshold = 0.15 },
    })

    -- Панели Noctalia — самостоятельные layer-поверхности, не xdg-popup бара.
    -- После первого hg.layer() стекло получают только перечисленные namespace.
    local extra_layers = {
        { "noctalia-panel",           0.20 }, -- launcher, control center, clipboard, tray
        { "noctalia-attached-panel",  0.20 }, -- панель, привязанная к бару
        { "noctalia-notification",    0.25 }, -- тосты уведомлений
        { "noctalia-osd",             0.20 }, -- OSD громкости/яркости
        { "noctalia-window-switcher", 0.35 }, -- затемнение 0.3 не должно стеклиться
    }
    for _, layer in ipairs(extra_layers) do
        hg.layer(layer[1], {
            preset = "panel", mask_mode = "contour", mask_threshold = layer[2],
            popups = { enabled = true, mask_mode = "contour", mask_threshold = 0.20 },
        })
    end

    -- Виджеты рабочего стола: простые скруглённые прямоугольники, поэтому
    -- вместо contour-трассировки задаём геометрическую форму.
    local widget_glass = {
        preset           = "widget",
        mask_mode        = "alpha",
        mask_threshold   = 0.02,
        shape            = { radius = 22 },
        popups           = { enabled = true, mask_mode = "contour", mask_threshold = 0.20 },
    }
    for _, ns in ipairs({
        "noctalia-desktop-widget-clock-0000000000000001",
        "noctalia-desktop-widget-sysmon-0000000000000003",
        "noctalia-desktop-widget-sysmon-0000000000000004",
        "noctalia-desktop-widget-audio_visualizer-0000000000000005",
    }) do
        hg.layer(ns, widget_glass)
    end

    -- Стеклу нужна прозрачность: плавающие окна просвечивают, тайловые
    -- остаются непрозрачными. Правило живёт здесь, чтобы без стекла его не было.
    hl.window_rule({
        name    = "float-glass",
        match   = { float = true },
        opacity = "0.94 0.88",
    })
end
