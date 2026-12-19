{self, ...}: {
  flake.nixosModules.auditLogs = {
    imports = [
      self.nixosModules.alloy
      self.nixosModules.audit
    ];

    systemd.services.alloy.serviceConfig.SupplementaryGroups = ["audit"];
    environment.etc."alloy/linux-audit.alloy".text = ''
      local.file_match "linux_audit" {
        path_targets = [{
          __path__ = "/var/log/audit/audit.log",
          job = "linux-audit",
          cluster = "sinnoh",
          host = constants.hostname,
          node = constants.hostname,
        }]
      }
      loki.source.file "linux_audit" {
        targets = local.file_match.linux_audit.targets
        forward_to = [loki.process.redact.receiver]
        tail_from_end = false
      }
    '';
  };
}
