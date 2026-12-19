{self, ...}: {
  flake.nixosModules.k3s = {config, ...}: {
    key = "sinnoh.nixosModules.k3s";
    imports = [
      self.nixosModules.sops
      self.nixosModules.wireguardSinnoh
    ];

    sops.secrets.k3s-token = {
      sopsFile = self.lib.repoFile "secrets/k3s.yaml";
      key = "TOKEN";
      mode = "0400";
    };

    services.k3s = {
      enable = true;
      tokenFile = config.sops.secrets.k3s-token.path;
      extraFlags = ["--flannel-iface=sinnoh"];

      # Leave ordinary pods their usual 30-second termination budget.
      gracefulNodeShutdown = {
        enable = true;
        shutdownGracePeriod = "45s";
        shutdownGracePeriodCriticalPods = "10s";
      };
    };

    systemd.services.k3s = {
      after = ["wireguard-sinnoh.target"];
      wants = ["wireguard-sinnoh.target"];
    };
  };
}
