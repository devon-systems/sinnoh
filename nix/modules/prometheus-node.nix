_: {
  flake.nixosModules.prometheusNode = {
    key = "sinnoh.nixosModules.prometheusNode";
    services.prometheus.exporters.node = {
      enable = true;
      enabledCollectors = ["systemd" "textfile"];
      extraFlags = ["--collector.textfile.directory=/var/lib/sinnoh-metrics"];
      port = 3021;
    };

    systemd.tmpfiles.rules = ["d /var/lib/sinnoh-metrics 0755 root root -"];
  };
}
