{ lib, config, pkgs, inputs, ...}: with lib; let
  cfg = config.modules.hyprland;

  # refreshRateUdevScript = pkgs.writeShellScript "hypr-refresh-rate-udev" ''
  #   ... (disabled: monitor kept at 120Hz)
  # '';
in {
  imports = [
# Paths to other modules.
# Compose this module out of smaller ones.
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

    # services.udev.extraRules = ''
    #   # Hyprland adaptive refresh rate switching on power supply state changes
    #   SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ACTION=="change", RUN+="${refreshRateUdevScript}"
    #   SUBSYSTEM=="power_supply", ATTR{type}=="USB", ACTION=="change", RUN+="${refreshRateUdevScript}"
    # '';

    services.greetd = {
      enable = true;
      restart = true;
      useTextGreeter = true;
      settings = rec {
        terminal.vt = lib.mkForce 2;
        initial_session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --asterisks --user-menu --time --r --cmd start-hyprland";
          user = "ss-pro";
        };
        default_session = initial_session;
      };
    };

    systemd.services.greetd.serviceConfig.TTYPath = lib.mkForce "/dev/tty2";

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
