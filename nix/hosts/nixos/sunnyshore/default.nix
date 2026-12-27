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
      inputs.disko.nixosModules.disko
      sops
      alloy
      auditLogs
      observabilityCanary
      aly
      shellTools
      backupCredentials
      k3sStorageBackup
      backupMetrics
      comin
      authorizedKeys
      httpIngress
      locale
      minimal
      nixpkgs
      htop
      nix
      sudo
      audit
      fstrim
      journald
      networkmanager
      resolved
      sshd
      sshguard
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
