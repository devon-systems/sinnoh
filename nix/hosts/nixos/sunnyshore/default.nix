{
  features,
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
    specialArgs = {inherit self;};
    modules =
      features.nixos
      ++ [
        self.nixosModules.k3s
        self.nixosModules.sunnyshore
      ]
      ++ features.networking;
  };

  blzrd.nodes.sunnyshore = {
    output = self.nixosConfigurations.sunnyshore.config.system.build.toplevel;
    type = "nixos";
    user = "root";
  };
}
