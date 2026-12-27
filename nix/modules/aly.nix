{self, ...}: {
  flake.nixosModules.aly = {
    config,
    lib,
    ...
  }: {
    imports = [
      self.nixosModules.sops
    ];

    nix.settings.trusted-users = lib.mkAfter ["aly"];

    sops.secrets.aly-password = {
      neededForUsers = true;
      sopsFile = self.lib.repoFile "secrets/aly-password.yaml";
    };

    users = {
      groups.aly = {};

      users.aly = {
        description = "Aly Raffauf";
        extraGroups = ["wheel"] ++ lib.optional config.networking.networkmanager.enable "networkmanager";
        group = "aly";
        hashedPasswordFile = config.sops.secrets.aly-password.path;
        home = "/home/aly";
        isNormalUser = true;
        uid = 1000;
      };
    };
  };
}
