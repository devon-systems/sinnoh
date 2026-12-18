{
  inputs,
  self,
  ...
}: {
  # Module order affects merged lists such as K3s flags and trusted interfaces.
  _module.args.features = {
    nixos = with self.nixosModules; [
      inputs.determinate.nixosModules.default
      openstackDisk
      sops
      alloy
      auditLogs
      observabilityCanary
      fish
      aly
      shellTools
      backups
      k3sStorageBackup
      backupMetrics
      comin
      authorizedKeys
      firewall
      locale
      nixpkgs
      direnv
      htop
      nh
      nix
      sudo
      audit
      fail2ban
      fstrim
      fwupd
      journald
      networkmanager
      btrfsScrub
      sshd
      swap
      systemd
      oomd
      timezone
      zram
      prometheusNode
    ];

    networking = with self.nixosModules; [
      tailscale
      wireguardSinnoh
    ];
  };
}
