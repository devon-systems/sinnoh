{
  features,
  inputs,
  self,
  ...
}: {
  flake.nixosModules.canalave = {
    hardware.facter.reportPath = ./facter.json;
    networking = {
      hostName = "canalave";
      # Resolve locally so Canalave's own telemetry doesn't depend on Sunnyshore's DNS.
      hosts."10.254.0.3" = ["canalave.sinnoh"];
    };
    system.stateVersion = "26.05";

    services.k3s = {
      role = "agent";
      serverAddr = "https://10.254.0.2:6443";

      extraFlags = [
        "--node-ip=10.254.0.3"
      ];
    };
  };

  flake.nixosConfigurations.canalave = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = {inherit self;};
    modules =
      features.nixos
      ++ [
        self.nixosModules.canalave
        self.nixosModules.grafana
        self.nixosModules.alertmanager
        self.nixosModules.telemetryBackups
        self.nixosModules.loki
        self.nixosModules.prometheus
        self.nixosModules.k3s
      ]
      ++ features.networking;
  };

  blzrd.nodes.canalave = {
    output = self.nixosConfigurations.canalave.config.system.build.toplevel;
    type = "nixos";
    user = "root";
  };
}
