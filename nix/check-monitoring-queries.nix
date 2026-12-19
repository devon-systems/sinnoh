{self, ...}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: let
    isLinux = lib.hasSuffix "-linux" system;
    prometheus = self.nixosConfigurations.canalave.config.services.prometheus;
    ruleFiles = prometheus.ruleFiles ++ map (pkgs.writeText "prometheus-rules.yaml") prometheus.rules;
  in {
    checks = lib.optionalAttrs isLinux {
      monitoring-queries =
        pkgs.runCommand "monitoring-query-tests" {
          nativeBuildInputs = [pkgs.prometheus.cli pkgs.yq-go];
        } ''
          yq eval-all '. as $item ireduce ({}; .groups += $item.groups)' \
            ${lib.escapeShellArgs (map toString ruleFiles)} > workload-rules.json
          cp ${self.lib.repoFile "tests/workload-rules.yaml"} tests.yaml
          cp ${self.lib.repoFile "tests/alert-rules.yaml"} alert-tests.yaml
          promtool check rules workload-rules.json
          promtool test rules tests.yaml alert-tests.yaml
          touch "$out"
        '';
    };
  };
}
