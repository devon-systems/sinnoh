_: {
  flake.nixosModules.firewall = {
    networking.firewall.allowedTCPPorts = [80 443];
  };
}
