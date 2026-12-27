{ config, pkgs, ...} : {
  imports = [
# Paths to other modules.
# Compose this module out of smaller ones.
  ];

  options = {
# Option declarations.
# Declare what settings a user of this module module can set.
# Usually this includes a global "enable" option which defaults to false.

  };

  config = {
    boot.consoleLogLevel = 0;
    boot.initrd.verbose = false;
    boot.kernelParams = [
      "quiet"
      "loglevel=3"
      "systemd.show_status=auto"
      "rd.udev.log_level=3"
      "vt.global_cursor_default=0"
    ];

    boot.loader = {
      timeout = 2;
      grub2-theme = {
        enable = true;
        theme = "whitesur";
        footer = true;
      };

      systemd-boot.enable = false;
      efi = {
        canTouchEfiVariables = false;
      };
      grub = {
        enable = true;
        configurationLimit = 3;
        efiSupport = true;
        efiInstallAsRemovable = true;
        devices = ["nodev"];
        useOSProber = true;
      };
    };
  };
}
