{inputs, ...}: {
  flake.nixosModules.comin = {pkgs, ...}: {
    imports = [inputs.comin.nixosModules.comin];

    services.comin = {
      enable = true;
      package = pkgs.comin or inputs.comin.packages.${pkgs.stdenv.hostPlatform.system}.comin;
      exporter = {
        listen_address = "127.0.0.1";
        port = 4243;
      };

      remotes = [
        {
          name = "origin";
          url = "https://github.com/devon-systems/sinnoh.git";
          branches.main.name = "master";
          poller.period = 600;
        }
      ];
    };

    # Keep Comin single-threaded on 1-core, 7.8 GiB VMs.
    systemd.services.comin.environment.NIX_CONFIG = "eval-cores = 1";
  };
}
