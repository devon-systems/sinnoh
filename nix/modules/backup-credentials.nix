{self, ...}: {
  flake.nixosModules.backupCredentials = {config, ...}: {
    key = "sinnoh.nixosModules.backupCredentials";
    imports = [self.nixosModules.sops];

    sops.secrets = {
      restic-password = {
        sopsFile = self.lib.repoFile "secrets/restic.yaml";
        key = "PASSWORD";
      };

      b2-key-id = {
        sopsFile = self.lib.repoFile "secrets/b2.yaml";
        key = "B2_KEY_ID";
      };

      b2-app-key = {
        sopsFile = self.lib.repoFile "secrets/b2.yaml";
        key = "B2_APP_KEY";
      };
    };

    sops.templates.restic-b2-env = {
      mode = "0400";
      content = ''
        AWS_ACCESS_KEY_ID=${config.sops.placeholder.b2-key-id}
        AWS_SECRET_ACCESS_KEY=${config.sops.placeholder.b2-app-key}
        AWS_DEFAULT_REGION=us-east-005
      '';
    };
  };
}
