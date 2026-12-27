{ config, lib, pkgs, ... }:

let
  cfg = config.services.lasso;
in
{
  options.services.lasso = {
    enable = lib.mkEnableOption "Lasso local backend and frontend user services";

    user = lib.mkOption {
      type = lib.types.str;
      default = "ss-pro";
      description = "User account under which Lasso runs.";
    };

    projectDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/ss-pro/Projects/Lasso";
      description = "Path to the Lasso git repository.";
    };

    stableDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/ss-pro/.local/share/lasso";
      description = "Directory holding the stable built backend binary and frontend dist.";
    };

    backendPort = lib.mkOption {
      type = lib.types.port;
      default = 8090;
      description = "Port for the PocketBase backend.";
    };

    frontendPort = lib.mkOption {
      type = lib.types.port;
      default = 4173;
      description = "Port for the Vite preview frontend.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ensure user services start automatically on boot without requiring login
    users.users.${cfg.user}.linger = true;

    systemd.user.services.lasso-backend = {
      description = "Lasso Backend (PocketBase)";
      after = [ "network.target" ];
      wantedBy = [ "default.target" ];
      serviceConfig = {
        Type = "simple";
        WorkingDirectory = "${cfg.projectDir}/backend";
        ExecStart = "${cfg.stableDir}/pocketbase serve --http=127.0.0.1:${toString cfg.backendPort}";
        Restart = "on-failure";
        RestartSec = 3;
      };
    };

    systemd.user.services.lasso-frontend = {
      description = "Lasso Frontend (Vite Preview)";
      after = [ "network.target" "lasso-backend.service" ];
      requires = [ "lasso-backend.service" ];
      wantedBy = [ "default.target" ];
      serviceConfig = {
        Type = "simple";
        WorkingDirectory = cfg.projectDir;
        ExecStart = "${pkgs.nodejs}/bin/node ${cfg.projectDir}/node_modules/vite/bin/vite.js preview --outDir ${cfg.stableDir}/dist --host 127.0.0.1 --port ${toString cfg.frontendPort} --strictPort";
        Restart = "on-failure";
        RestartSec = 3;
      };
    };
  };
}
