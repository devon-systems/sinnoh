{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.sunnyshore = {
    networking.hostName = "sunnyshore";
    system.stateVersion = "26.05";
  };

  flake.nixosConfigurations.sunnyshore = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = with self.nixosModules; [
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
      k3s
      sunnyshore
      tailscale
      wireguardSinnoh
    ];
  };

  blzrd.nodes.sunnyshore = {
    output = self.nixosConfigurations.sunnyshore.config.system.build.toplevel;
    type = "nixos";
    user = "root";
  };
}
