_: {
  flake.nixosModules.prometheusNode = {
    key = "sinnoh.nixosModules.prometheusNode";
    services.prometheus.exporters.node = {
      enable = true;
      enabledCollectors = ["systemd"];
      port = 3021;
    };
  };
}
