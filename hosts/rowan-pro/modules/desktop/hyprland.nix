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

    exec-once = ${quickbarGreeter}/bin/quickbar-greeter; hyprctl dispatch exit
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

    services.greetd = {
      enable = true;
      restart = true;
      useTextGreeter = false;
      settings = {
        default_session = {
          command = "${config.programs.hyprland.package}/bin/Hyprland --config ${greeterHyprConf}";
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
