{self, ...}: {
  flake.nixosModules.k3sStorageBackup = {
    config,
    pkgs,
    ...
  }: {
    imports = [
      self.nixosModules.backupCredentials
      self.nixosModules.k3s
    ];

    services.restic.backups.k3s-local-path = {
      package = self.lib.resticWithoutRclone pkgs;
      paths = ["/var/lib/rancher/k3s/storage"];
      repository = self.lib.b2BackupRepository "sinnoh/${config.networking.hostName}/k3s-local-path";
      extraBackupArgs = [
        "--cleanup-cache"
        # CloudNativePG volumes are backed up by Barman.
        "--exclude=/var/lib/rancher/k3s/storage/*_cnpg-system_*"
      ];
      initialize = true;
      passwordFile = config.sops.secrets.restic-password.path;
      checkOpts = ["--with-cache" "--read-data-subset=1/30"];
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 4"
        "--keep-monthly 12"
      ];
      environmentFile = config.sops.templates.restic-b2-env.path;
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "3h";
      };
    };
  };
}
