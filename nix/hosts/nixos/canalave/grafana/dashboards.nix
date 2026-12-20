_: {
  flake.nixosModules.canalave = {
    config,
    lib,
    pkgs,
    ...
  }: let
    helpers = import ./_lib.nix {
      inherit lib;
      datasources = config.services.grafana.provision.datasources.settings.datasources;
    };
    inherit (helpers) target;
    prometheus = helpers.source "Sinnoh Prometheus";
    loki = helpers.source "Sinnoh Loki";
    ingressDirectory = ../../../../../k8s/ingress;
    ingressLines = lib.concatMap (name: lib.splitString "\n" (builtins.readFile (ingressDirectory + "/${name}"))) (builtins.attrNames (builtins.readDir ingressDirectory));
    hostMatches = lib.filter (match: match != null) (map (line: builtins.match ''[ ]*- host: "?([^" ]+)"?'' line) ingressLines);
    hosts = lib.unique (map builtins.head hostMatches);
    hostPattern = host: lib.replaceStrings ["." "*"] ["[.]" "[^.]+"] host;
    site = {
      name = "site";
      label = "Site";
      type = "custom";
      query = lib.concatMapStringsSep "," (host: "${host} : ${hostPattern host}") hosts;
      multi = true;
      includeAll = true;
      allValue = lib.concatMapStringsSep "|" hostPattern hosts;
      current = {
        text = "All";
        value = "$__all";
      };
    };
    # Parse fields at query time so pre-existing log history remains usable.
    logs = ''{job="kube-system/traefik"} | json host="RequestHost", status="DownstreamStatus", path="RequestPath", bytes="DownstreamContentSize", duration="Duration" | __error__="" | host=~`'' + "\${site:pipe}" + ''` | status!=""'';
    trafficRate = "sum(rate(${logs}[$__interval]))";
    traffic = helpers.dashboard prometheus {
      uid = "sinnoh-site-traffic";
      title = "Site traffic";
      description = "Sinnoh Traefik traffic telemetry. Unknown means telemetry is absent, not healthy.";
      tags = ["sinnoh"];
      links = [
        {
          type = "dashboards";
          tags = ["sinnoh"];
          asDropdown = false;
          includeVars = true;
          keepTime = true;
          title = "Sinnoh";
        }
      ];
      variables = [site];
      panels = [
        {
          title = "Requests reaching Sinnoh per second";
          datasource = loki;
          unit = "reqps";
          targets = [(target trafficRate "Requests")];
          description = "Requests recorded by Sinnoh Traefik. Cloudflare cache hits and requests blocked upstream are excluded. No matching logs show no data.";
        }
        {
          title = "Total requests reaching Sinnoh";
          datasource = loki;
          type = "stat";
          targets = [(target "sum(count_over_time(${logs}[$__range]))" "Requests")];
        }
        {
          title = "Response bandwidth";
          datasource = loki;
          unit = "Bps";
          targets = [
            (target "sum(sum_over_time(${logs} | unwrap bytes | __error__=`` [$__interval])) / ($__interval_ms / 1000)" "Response bytes/s")
          ];
          description = "Traefik DownstreamContentSize, excluding HTTP and transport overhead.";
        }
        {
          title = "HTTP status breakdown";
          datasource = loki;
          unit = "reqps";
          targets = [(target "sum by (status) (rate(${logs}[$__interval]))" "{{status}}")];
        }
        {
          title = "5xx responses";
          datasource = loki;
          unit = "percentunit";
          targets = [
            (target "(sum(rate(${logs} | status=~`5..` [$__interval])) or (${trafficRate} * 0)) / (${trafficRate})" "5xx share")
          ];
          description = "Zero only when matching requests exist without server errors. Empty traffic has no percentage.";
        }
        {
          title = "Request duration p50 / p95 / p99";
          datasource = loki;
          unit = "s";
          targets = map (quantile: target "quantile_over_time(${quantile}, ${logs} | unwrap duration | __error__=`` [$__interval]) by () / 1e9" "q${quantile}") ["0.50" "0.95" "0.99"];
          description = "Traefik Duration converted from nanoseconds. Percentiles include all selected sites and Traefik pods.";
        }
        {
          title = "Top 20 paths by requests";
          sortBy = [
            {
              displayName = "Requests";
              desc = true;
            }
          ];
          datasource = loki;
          type = "table";
          transformations = [
            {
              id = "organize";
              options = {
                excludeByName.Time = true;
                renameByName."Value #query-0" = "Requests";
              };
            }
          ];
          targets = [
            (target "topk(20, sum by (host, path) (count_over_time(${logs} | keep host, path [$__range])))" "{{host}}{{path}}")
          ];
        }
      ];
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "sinnoh-infrastructure";
        folder = "Sinnoh";
        options.path = pkgs.linkFarm "sinnoh-dashboards" [
          {
            name = "${traffic.uid}.json";
            path = pkgs.writeText "${traffic.uid}.json" (builtins.toJSON traffic);
          }
        ];
      }
    ];
  };
}
