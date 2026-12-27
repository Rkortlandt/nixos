{ pkgs, ... }:
let
  displayUrl = "http://127.0.0.1:8090/display/";
  kioskStart = pkgs.writeShellScript "nye-kiosk" ''
    PROFILE_DIR="$HOME/.config/nye-kiosk-profile"
    mkdir -p "$PROFILE_DIR"
    rm -rf "$PROFILE_DIR/sessionstore-backups" "$PROFILE_DIR/sessionstore.jsonlz4" "$PROFILE_DIR/sessionCheckpoints.json"
    cat > "$PROFILE_DIR/user.js" <<USERJS
user_pref("layout.css.devPixelsPerPx", "2.75");
user_pref("browser.sessionstore.resume_from_crash", false);
user_pref("browser.sessionstore.max_resumed_crashes", 0);
user_pref("browser.startup.page", 1);
user_pref("browser.shell.checkDefaultBrowser", false);
USERJS
    exec ${pkgs.firefox}/bin/firefox \
      --kiosk \
      --no-remote \
      --profile "$PROFILE_DIR" \
      "${displayUrl}"
  '';
in
{
  # NYE Euchre Party backend (PocketBase + Go + static Svelte bundles)
  systemd.services.nye-euchre = {
    description = "NYE Euchre Party Server";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      User = "ss-server";
      WorkingDirectory = "/home/ss-server/nye-euchre/apps/server";
      ExecStart = "/home/ss-server/nye-euchre/apps/server/server serve --http=127.0.0.1:8090";
      Restart = "always";
      RestartSec = 2;

      # Hardening
      NoNewPrivileges = true;
      CapabilityBoundingSet = "";
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      ReadWritePaths = [ "/home/ss-server/nye-euchre/apps/server/pb_data" ];
    };
  };

  # Ultra-lightweight Wayland kiosk compositor (no DE/WM/panel, no keyboard or mouse needed)
  services.cage = {
    enable = true;
    user = "ss-server";
    program = "${kioskStart}";
    environment = {
      MOZ_ENABLE_WAYLAND = "1";
      WLR_NO_HARDWARE_CURSORS = "1";
    };
  };

  systemd.services."cage-tty1" = {
    after = [ "nye-euchre.service" ];
    wants = [ "nye-euchre.service" ];
  };
}
