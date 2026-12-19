{self, ...}: {
  flake.nixosModules.tailscale = {config, ...}: {
    imports = [self.nixosModules.sops];

    networking.firewall = {
      allowedUDPPorts = [config.services.tailscale.port];
      trustedInterfaces = [config.services.tailscale.interfaceName];
    };

    sops.secrets.tailscale-auth-key.sopsFile = self.lib.repoFile "secrets/tailscale.yaml";

    services.tailscale = {
      authKeyFile = config.sops.secrets.tailscale-auth-key.path;
      enable = true;
      extraUpFlags = ["--ssh" "--accept-routes"];
      openFirewall = true;
      useRoutingFeatures = "both";
    };
  };
}
