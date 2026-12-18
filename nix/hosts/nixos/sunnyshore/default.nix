{
  features,
  inputs,
  self,
  ...
}: {
  flake.nixosModules.sunnyshore = {
    hardware.facter.reportPath = ./facter.json;
    networking.hostName = "sunnyshore";
    system.stateVersion = "26.05";

    services.k3s = {
      role = "server";
      clusterInit = true;

      extraFlags = [
        "--node-ip=10.254.0.2"
        "--advertise-address=10.254.0.2"
        "--kube-controller-manager-arg=terminated-pod-gc-threshold=10"
      ];
    };
  };

  flake.nixosConfigurations.sunnyshore = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = {inherit self;};
    modules =
      features.nixos
      ++ [
        self.nixosModules.k3s
        self.nixosModules.k3sServerBackup
        self.nixosModules.sunnyshore
        self.nixosModules.atbbs
        self.nixosModules.wireguardHoenn
        self.nixosModules.privateDns
      ]
      ++ features.networking;
  };

  blzrd.nodes.sunnyshore = {
    output = self.nixosConfigurations.sunnyshore.config.system.build.toplevel;
    type = "nixos";
    user = "root";
  };
}
