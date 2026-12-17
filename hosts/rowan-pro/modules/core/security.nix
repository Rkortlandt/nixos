{ config, lib, pkgs, ... }:

{
  security.polkit.enable = true;
  security.rtkit.enable = true;
  security.pam.services.login.enableKwallet = true;
  security.pam.services.greetd.enableKwallet = true;
  security.pam.services.greetd.kwallet.forceRun = true;

  #Force Chromium/Chrome/Brave to look for KWallet instead of guessing
  environment.sessionVariables = {
    CHROME_FLAGS = "--password-store=kwallet6"; 
  };

  environment.systemPackages = with pkgs; [
    kdePackages.kwallet
    kdePackages.kwalletmanager # Optional graphical utility to manage it
    bitwarden-desktop # System-wide so polkitd loads com.bitwarden.Bitwarden.policy
  ];

  # IR emitter & Howdy facial authentication (ASUS IR camera at /dev/video2)
  services.linux-enable-ir-emitter = {
    enable = true;
    device = "video2";
  };

  services.howdy = {
    enable = true;
    control = "sufficient";
    settings = {
      core = {
        detection_notice = true;
        timeout_notice = true;
        abort_if_ssh = true;
        abort_if_lid_closed = true;
      };
      video = {
        device_path = "/dev/v4l/by-path/pci-0000:65:00.4-usb-0:1:1.2-video-index0";
        dark_threshold = 60;
        timeout = 4;
      };
    };
  };

  # Keep initial login password-based so pam_kwallet unlocks kdewallet cleanly
  security.pam.services = {
    login.howdy.enable = false;
    greetd.howdy.enable = false;
    sudo.howdy.enable = true;
    polkit-1.howdy.enable = true;
    quicklock = {
      howdy.enable = true;
    };
  };

  # World-readable cache dir so WallpaperService can sync active wallpaper to greetd greeter
  systemd.tmpfiles.rules = [
    "d /var/cache/quickbar-greeter 0755 ss-pro users -"
  ];

  # TPM
  security.tpm2 = {
    enable = true;
    pkcs11.enable = true;
    tctiEnvironment.enable = true;
  };

	networking.firewall.allowedTCPPorts = [ 5173 3000 ];

  # SSH
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };
}
