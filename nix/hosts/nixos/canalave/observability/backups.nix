{self, ...}: {
  flake.nixosModules.canalave = {
    config,
    pkgs,
    ...
  }: let
    telemetryBackup = {
      name,
      paths,
    }: {
      inherit paths;
      package = self.lib.resticWithoutRclone pkgs;
      repository = self.lib.b2BackupRepository "sinnoh/canalave/${name}";
      extraBackupArgs = ["--cleanup-cache"];
      initialize = true;
      passwordFile = config.sops.secrets.restic-password.path;
      environmentFile = config.sops.templates.restic-b2-env.path;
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
