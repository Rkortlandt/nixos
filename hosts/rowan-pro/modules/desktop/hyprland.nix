{ lib, config, pkgs, inputs, ...}: with lib; let
  cfg = config.modules.hyprland;
  qsPackage = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;

  quickbarGreeter = pkgs.stdenv.mkDerivation {
    name = "quickbar-greeter";
    dontUnpack = true;

    nativeBuildInputs = [
      pkgs.qt6.wrapQtAppsHook
    ];

    buildInputs = [
      qsPackage
      pkgs.qt6.qtsvg
      pkgs.qt6.qtimageformats
    ];

    installPhase = ''
      mkdir -p $out/bin $out/share/quickbar-greeter/core $out/share/quickbar-greeter/assets/icons
      cp ${../../../../home-manager/quickbar/greeter/greeter.qml} $out/share/quickbar-greeter/shell.qml
      cp ${../../../../home-manager/quickbar/core/Theme.qml} $out/share/quickbar-greeter/core/Theme.qml
      cp ${../../../../home-manager/quickbar/core/FaceIdIndicator.qml} $out/share/quickbar-greeter/core/FaceIdIndicator.qml
      cat > $out/share/quickbar-greeter/core/qmldir <<'QMLDIR'
      singleton Theme 1.0 Theme.qml
      FaceIdIndicator 1.0 FaceIdIndicator.qml
      QMLDIR
      cp ${../../../../home-manager/quickbar/assets/icons/Locked.svg} $out/share/quickbar-greeter/assets/icons/Locked.svg
      cp ${../../../../home-manager/quickbar/assets/icons/Reboot.svg} $out/share/quickbar-greeter/assets/icons/Reboot.svg
      cp ${../../../../home-manager/quickbar/assets/icons/Shutdown.svg} $out/share/quickbar-greeter/assets/icons/Shutdown.svg
      cp ${../../../../home-manager/hyprland/hypr/Wallpapers/Wallpaper.jpg} $out/share/quickbar-greeter/assets/Wallpaper.jpg

      cat > $out/bin/quickbar-greeter <<EOF
      #!/bin/sh
      exec ${qsPackage}/bin/quickshell -p $out/share/quickbar-greeter
      EOF
      chmod +x $out/bin/quickbar-greeter
    '';
  };

  greeterHyprConf = pkgs.writeText "greeter-hyprland.conf" ''
    monitor=eDP-1,2880x1800@120,0x0,2
    monitor=,preferred,auto,1

    misc {
      disable_hyprland_logo = true
      disable_splash_rendering = true
      force_default_wallpaper = 0
    }

    animations {
      enabled = false
    }

    exec-once = ${quickbarGreeter}/bin/quickbar-greeter > /tmp/greeter-quickshell.log 2>&1; ${config.programs.hyprland.package}/bin/hyprctl dispatch exit
  '';

  greeterSession = pkgs.writeShellScript "quickbar-greeter-session" ''
    export HOME=/tmp/greeter-home
    export XDG_CACHE_HOME="$HOME/.cache"
    export XDG_CONFIG_HOME="$HOME/.config"
    export XDG_STATE_HOME="$HOME/.local/state"
    export XDG_SESSION_TYPE=wayland
    export QT_QPA_PLATFORM=wayland
    mkdir -p "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME"
    chmod 700 "$HOME"
    exec ${config.programs.hyprland.package}/bin/Hyprland --config ${greeterHyprConf} > /tmp/greeter-hyprland.log 2>&1
  '';
in {
  imports = [
    ./common.nix
  ];

  options.modules.hyprland.enable = mkEnableOption "Enable Hyprland"; 

  config = mkIf cfg.enable {
    programs = {
      hyprland = {
        enable = true;
        package = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
      };
    };

    users.users.greeter = {
      extraGroups = [ "video" "render" "input" ];
    };

    services.greetd = {
      enable = true;
      restart = true;
      useTextGreeter = false;
      settings = {
        default_session = {
          command = "${greeterSession}";
          user = "greeter";
        };
      };
    };

    environment.systemPackages = with pkgs; [
      kitty
      dunst
      brightnessctl
    ] ++ (with pkgs.unstable; [
      hypridle
      hyprlock
    ]);
  };
}
