_: {
  flake.nixosModules.canalave = {config, ...}: let
    telemetryBackup = {
      name,
      paths,
    }: {
      inherit paths;
      repository = "rclone:b2:aly-backups/sinnoh/canalave/${name}";
      extraBackupArgs = ["--cleanup-cache"];
      initialize = true;
      passwordFile = config.sops.secrets.restic-password.path;
      rcloneConfigFile = config.sops.secrets.rclone-b2.path;
      checkOpts = ["--with-cache" "--read-data-subset=1/30"];
      pruneOpts = ["--keep-daily 7" "--keep-weekly 4" "--keep-monthly 12"];
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "3h";
      };
    };
  in {
    services.restic.backups = {
      alertmanager = telemetryBackup {
        name = "alertmanager";
        paths = ["/var/lib/alertmanager"];
      };
      grafana = telemetryBackup {
        name = "grafana";
        paths = ["/var/lib/grafana"];
      };
      loki = telemetryBackup {
        name = "loki";
        paths = ["/var/lib/loki"];
      };
      prometheus = telemetryBackup {
        name = "prometheus";
        paths = ["/var/lib/prometheus2"];
      };
    };
  };
}
