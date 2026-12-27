-- Hyprland 0.57+ Lua configuration
-- See https://wiki.hypr.land/configuring/

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "eDP-1",
    mode     = "2880x1800@120",
    position = "0x0",
    scale    = 2,
})

hl.monitor({
    output   = "DP-3",
    mode     = "1920x1080",
    position = "auto-right",
    scale    = 1,
})

hl.monitor({
    output   = "HDMI-A-1",
    mode     = "3840x2160@30",
    position = "auto-right",
    scale    = 2,
})

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("NIXOS_OZONE_WL", "1")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("MOZ_WEBRENDER", "1")
hl.env("QT_SCALE_FACTOR", "1")
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("GDK_BACKEND", "wayland")
hl.env("GDK_SCALE", "1.2")
hl.env("XCURSOR_SIZE", "24")

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("hypridle")
    hl.exec_cmd("swaybg -m fill -i ~/nixos/home-manager/hyprland/hypr/Wallpapers/leaf.jpg")
    hl.exec_cmd("wl-paste --watch cliphist store")
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("kwalletd6")
    hl.exec_cmd("pam_kwallet_init")
    hl.exec_cmd("bitwarden")
end)

-----------------------
---- CORE SETTINGS ----
-----------------------

hl.config({
    xwayland = {
        force_zero_scaling = true,
    },

    input = {
        kb_layout    = "us",
        kb_options   = "caps:escape",
        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll       = false,
            disable_while_typing = false,
            scroll_factor        = 0.2,
            tap_to_click         = true,
            tap_and_drag         = true,
            clickfinger_behavior = true,
        },
    },

    general = {
        resize_on_border = true,
        gaps_in          = 5,
        gaps_out         = 5,
        border_size      = 1,
        col = {
            active_border   = { colors = { "rgba(172A7Daa)", "rgba(0FD461aa)" }, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },
        layout = "dwindle",
    },

    decoration = {
        rounding = 7,
        shadow = {
            enabled = true,
            color   = "rgba(1a1a1aee)",
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
    },

    misc = {
        force_default_wallpaper = 0,
    },
})

--------------------
---- ANIMATIONS ----
--------------------

hl.curve("myBezier", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 7,  bezier = "myBezier" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 7,  bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border",           enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle",      enabled = true, speed = 8,  bezier = "default" })
hl.animation({ leaf = "fade",             enabled = true, speed = 7,  bezier = "default" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3,  bezier = "default", style = "slidevert" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 6,  bezier = "default" })

------------------
---- GESTURES ----
------------------

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

-------------------------
---- WORKSPACE RULES ----
-------------------------

hl.workspace_rule({ workspace = "special:music",   on_created_empty = "spotify" })
hl.workspace_rule({ workspace = "special:slack",   on_created_empty = "slack" })
hl.workspace_rule({ workspace = "special:email",   on_created_empty = "thunderbird" })
hl.workspace_rule({ workspace = "special:todo",    on_created_empty = "kitty -e task" })
hl.workspace_rule({ workspace = "special:discord", on_created_empty = "discord --enable-features=UseOzonePlatform --ozone-platform=wayland" })

----------------------
---- WINDOW RULES ----
----------------------

hl.window_rule({
    name  = "bitwarden-vivaldi",
    match = { title = "^(Bitwarden - Vivaldi)$" },
    float = true,
    size  = "622 652",
})

hl.window_rule({
    name  = "save-file",
    match = { title = "^(Save File)$" },
    size  = "800 600",
})

hl.window_rule({
    name  = "save-files",
    match = { title = "^(Save Files)$" },
    size  = "800 600",
})

hl.window_rule({
    name  = "open-file",
    match = { title = "^(Open File)$" },
    size  = "800 600",
})

hl.window_rule({
    name  = "open-files",
    match = { title = "^(Open Files)$" },
    size  = "800 600",
})

hl.window_rule({
    name  = "choose-symbol",
    match = { title = "^(Choose Symbol.*)$" },
    size  = "1000 600",
})

hl.window_rule({
    name  = "clipse",
    match = { class = "^(clipse)$" },
    float = true,
    size  = "622 652",
})

hl.window_rule({
    name  = "xdg-desktop-portal-gtk",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    float = true,
    size  = "800 600",
})

hl.window_rule({
    name  = "nemo",
    match = { class = "^(nemo)$" },
    float = true,
    move  = "25 52",
    size  = "1100 512",
})

hl.window_rule({
    name  = "thunderbird-compose",
    match = { initial_title = "^(Write: \\(no subject\\))$" },
    float = true,
    size  = "1093 608",
    move  = "29 100",
})

hl.window_rule({
    name  = "javafx",
    match = { title = ".*JavaFX.*" },
    float = true,
})

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"

hl.bind(mainMod .. " + B",         hl.dsp.exec_cmd("kitty --class clipse -e clipse"))
hl.bind(mainMod .. " + Q",         hl.dsp.exec_cmd("kitty"))
hl.bind(mainMod .. " + V",         hl.dsp.exec_cmd("vivaldi"))
hl.bind(mainMod .. " + C",         hl.dsp.exec_cmd("ags request toggle-calc"))
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd("firefox"))
hl.bind(mainMod .. " + F",         hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + X",         hl.dsp.window.close())
hl.bind(mainMod .. " + O",         hl.dsp.exec_cmd("obsidian --enable-features=UseOzonePlatform --ozone-platform=wayland"))
hl.bind(mainMod .. " + R",         hl.dsp.exit())
hl.bind(mainMod .. " + L",         hl.dsp.exec_cmd("fuzzel"))
hl.bind(mainMod .. " + F7",        hl.dsp.exec_cmd("~/nixos/home-manager/hyprland/hypr/scripts/refresh-rate.sh toggle"))
hl.bind(mainMod .. " + G",         hl.dsp.exec_cmd([[bash -c 'grim -g "$(slurp)" - | tee ~/Pictures/$(date +"%Y-%m-%d_%H-%M-%S.png") | wl-copy --type image/png']]))
hl.bind(mainMod .. " + SHIFT + G", hl.dsp.exec_cmd([[bash -c 'grim -g "$(slurp)" - | wl-copy --type image/png']]))
hl.bind(mainMod .. " + A",         hl.dsp.window.float({ action = "toggle" }))

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Special workspaces
hl.bind(mainMod .. " + D", hl.dsp.workspace.toggle_special("discord"))
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("slack"))
hl.bind(mainMod .. " + M", hl.dsp.workspace.toggle_special("music"))
hl.bind(mainMod .. " + E", hl.dsp.workspace.toggle_special("email"))
hl.bind(mainMod .. " + T", hl.dsp.workspace.toggle_special("todo"))

-- Switch workspaces and move windows with mainMod + [0-9]
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- Volume control
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"),             { repeating = true })
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%+ --limit 1.0"), { repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("pactl set-source-mute @DEFAULT_SOURCE@ toggle"))

-- Brightness control
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl s 10%-"), { repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl s +10%"), { repeating = true })

-- Keyboard backlight control
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd("brightnessctl --device='*kbd_backlight*' set 1-"), { repeating = true })
hl.bind("XF86KbdBrightnessUp",   hl.dsp.exec_cmd("brightnessctl --device='*kbd_backlight*' set +1"), { repeating = true })
hl.bind("XF86KbdLightOnOff",     hl.dsp.exec_cmd([[brightnessctl --device='*kbd_backlight*' set $(( $(brightnessctl --device='*kbd_backlight*' get) > 0 ? 0 : 3 ))]]))

-- Quickbar IPC (Main Menu, App Launcher, Lock Screen)
hl.bind(mainMod .. " + SHIFT + F23", hl.dsp.exec_cmd("quickshell -p ~/nixos/home-manager/quickbar ipc call menu toggle"))
hl.bind(mainMod .. " + SHIFT + L",   hl.dsp.exec_cmd("quickshell -p ~/nixos/home-manager/quickbar ipc call launcher toggle"))
hl.bind(mainMod .. " + ALT + L",     hl.dsp.exec_cmd("quickshell -p ~/nixos/home-manager/quickbar ipc call lock lock"))

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272",         hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + SHIFT + mouse:273", hl.dsp.window.resize(), { mouse = true })
