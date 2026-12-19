_: {
  flake.nixosModules.httpIngress = {
    networking.firewall.allowedTCPPorts = [80 443];
  };
}
