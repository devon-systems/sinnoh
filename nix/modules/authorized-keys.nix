{
  lib,
  self,
  ...
}: let
  alyKeyFiles = lib.pipe (builtins.readDir ../../keys) [
    builtins.attrNames
    (lib.filter (file: lib.hasPrefix "aly_" file && lib.hasSuffix ".pub" file))
    (map (file: self.lib.repoFile "keys/${file}"))
  ];
in {
  flake.nixosModules.authorizedKeys = {
    imports = [self.nixosModules.sshd];

    users.users = {
      aly.openssh.authorizedKeys.keyFiles = alyKeyFiles;
      root.openssh.authorizedKeys.keyFiles = alyKeyFiles;
    };
  };
}
