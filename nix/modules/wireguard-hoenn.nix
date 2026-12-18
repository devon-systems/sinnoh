{
  inputs,
  lib,
  ...
}: {
  flake.nixosModules.wireguardHoenn = {
    config,
    self,
    ...
  }: {
    imports = [inputs.wg-hoenn.nixosModules.hub];
    sops.secrets.wireguard-hoenn-private = {
      sopsFile = self.lib.repoFile "secrets/wireguard-hoenn.yaml";
      key = "sunnyshore";
      mode = "0400";
      restartUnits = ["wireguard-hoenn.service"];
    };
    wg-hoenn.privateKeyFile = config.sops.secrets.wireguard-hoenn-private.path;
    networking.firewall = {
      allowedUDPPorts = [config.networking.wireguard.interfaces.hoenn.listenPort];
      trustedInterfaces = lib.mkBefore ["hoenn"];
    };
  };
}
