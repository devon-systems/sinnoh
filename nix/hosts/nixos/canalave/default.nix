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
