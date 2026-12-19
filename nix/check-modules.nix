{
  inputs,
  self,
  sharedPackageSets,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: {
    checks = inputs.dvnpkgs.lib.hygiene.mkModuleChecks {
      repoPrefix = "sinnoh";
      inherit self inputs lib pkgs system sharedPackageSets;
      flakeNixPath = ../flake.nix;
      secretsDir = ../secrets;
      keysDir = ../keys;
      stubHostName = "sunnyshore";
      metricsDir = "/var/lib/sinnoh-backup-metrics";
      metricsScraper = "prometheus-node";
      clusterDnsSuffix = ".sinnoh:";
      clusterWgInterface = "sinnoh";
      manualSecrets = [
        # Decrypted by .envrc for OpenTofu's Cloudflare provider.
        "cloudflare.yaml"
        # Passed to `just flux-bootstrap` when provisioning the cluster.
        "flux-age.yaml"
      ];
      extraNixosStubModules = name:
        lib.optional (name == "b2media") {
          sinnoh.b2media.cacheDir = lib.mkDefault "/tmp/b2media-cache";
        };
    };
  };
}
