{
  inputs,
  self,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: {
    checks = inputs.dvnpkgs.lib.hygiene.mkMonitoringChecks {
      inherit lib pkgs system self;
      alloyK8sConfig = self.lib.repoFile "k8s/alloy/config.alloy";
      prometheusQueryConfig = self.nixosConfigurations.canalave.config.services.prometheus;
      queryTestFiles = [
        {
          name = "slingshot-rules.yaml";
          path = self.lib.repoFile "tests/slingshot-rules.yaml";
        }
        {
          name = "alert-rules.yaml";
          path = self.lib.repoFile "tests/alert-rules.yaml";
        }
      ];
    };
  };
}
