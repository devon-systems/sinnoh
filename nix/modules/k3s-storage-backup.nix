{self, ...}: {
  flake.nixosModules.k3sStorageBackup = {config, ...}: {
    imports = [
      self.nixosModules.backupCredentials
      self.nixosModules.k3s
    ];

    services.restic.backups.k3s-local-path = {
      paths = ["/var/lib/rancher/k3s/storage"];
      repository = "rclone:b2:aly-backups/sinnoh/${config.networking.hostName}/k3s-local-path";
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
      rcloneConfigFile = config.sops.secrets.rclone-b2.path;
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "3h";
      };
    };
  };
}
