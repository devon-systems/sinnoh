{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.canalave = {
    networking = {
      hostName = "canalave";
      # Resolve locally so Canalave's own telemetry doesn't depend on Sunnyshore's DNS.
      hosts."10.254.0.3" = ["canalave.sinnoh"];
    };
    system.stateVersion = "26.05";
  };

  flake.nixosConfigurations.canalave = inputs.nixpkgs.lib.nixosSystem {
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
      canalave
      k3s
      tailscale
      wireguardSinnoh
    ];
  };

  blzrd.nodes.canalave = {
    output = self.nixosConfigurations.canalave.config.system.build.toplevel;
    type = "nixos";
    user = "root";
  };
}
