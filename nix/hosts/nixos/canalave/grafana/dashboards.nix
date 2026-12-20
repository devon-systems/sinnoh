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
    variable = helpers.variable prometheus;
    dashboard = uid: title: variables: panels:
      helpers.dashboard prometheus {
        inherit uid title variables panels;
        description = "Sinnoh telemetry collected every 30 seconds. Unknown means telemetry is absent, not healthy.";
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
        time = {
          from =
            if uid == "sinnoh-postgres-backups"
            then "now-7d"
            else "now-6h";
          to = "now";
        };
      };
    nodeVariable = variable "node" ''label_values(up{job="node"}, instance)'';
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
    traffic = dashboard "sinnoh-site-traffic" "Site traffic" [site] [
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
    pg = ''job="pg-shared"'';
    backup = ''job="node",instance=~"$node"'';
    backupAge = [
      {
        color = "green";
        value = null;
      }
      {
        color = "orange";
        value = 100800;
      }
      {
        color = "red";
        value = 172800;
      }
    ];
    backups = dashboard "sinnoh-postgres-backups" "Postgres and backups" [nodeVariable] [
      {
        title = "Postgres scrape and database health";
        type = "stat";
        unit = "bool";
        targets = [
          (target ''up{${pg}}'' "{{pod}} scrape")
          (target ''sum(up{${pg}}) == bool 2'' "Both Postgres instances reachable")
          (target ''cnpg_collector_up{${pg}}'' "{{pod}} database")
          (target ''1 - cnpg_collector_last_collection_error{${pg}}'' "{{pod}} collection healthy")
        ];
        description = "Scrape, database, and collection health should all be true. Missing instances are not healthy.";
      }
      {
        title = "Primary and replica roles";
        type = "stat";
        targets = [(target ''cnpg_pg_replication_in_recovery{${pg}}'' "{{pod}}")];
        mappings = [
          {
            type = "value";
            options = {
              "0".text = "Primary";
              "1".text = "Replica";
            };
          }
        ];
      }
      {
        title = "Connections by database";
        targets = [(target ''sum by (pod, datname) (cnpg_backends_total{${pg}})'' "{{pod}} / {{datname}}")];
      }
      {
        title = "Database sizes";
        unit = "bytes";
        targets = [(target ''cnpg_pg_database_size_bytes{${pg}}'' "{{pod}} / {{datname}}")];
      }
      {
        title = "Replica lag";
        unit = "s";
        targets = [
          (target ''cnpg_pg_replication_lag{${pg}} and on(pod) (cnpg_pg_replication_in_recovery{${pg}} == 1)'' "{{pod}}")
        ];
      }
      {
        title = "Streaming replication";
        targets = [
          (target ''cnpg_pg_replication_streaming_replicas{${pg}} and on(pod) (cnpg_pg_replication_in_recovery{${pg}} == 0)'' "{{pod}} connected replicas")
          (target ''cnpg_pg_replication_is_wal_receiver_up{${pg}} and on(pod) (cnpg_pg_replication_in_recovery{${pg}} == 1)'' "{{pod}} WAL receiver up")
        ];
      }
      {
        title = "WAL archiving outcomes";
        unit = "ops";
        targets = [
          (target ''rate(cnpg_pg_stat_archiver_archived_count{${pg}}[$__rate_interval])'' "{{pod}} archived/s")
          (target ''rate(cnpg_pg_stat_archiver_failed_count{${pg}}[$__rate_interval])'' "{{pod}} failed/s")
        ];
      }
      {
        title = "Last WAL archive age";
        unit = "s";
        targets = [(target ''time() - (cnpg_pg_stat_archiver_last_archived_time{${pg}} > 0)'' "{{pod}}")];
      }
      {
        title = "Latest available database backup";
        type = "stat";
        unit = "dateTimeAsIso";
        targets = [
          (target ''(barman_cloud_cloudnative_pg_io_last_available_backup_timestamp{${pg}} > 0) * 1000'' "{{pod}}")
        ];
      }
      {
        title = "Latest failed database backup";
        type = "stat";
        unit = "dateTimeAsIso";
        targets = [
          (target ''barman_cloud_cloudnative_pg_io_last_failed_backup_timestamp{${pg}} * 1000'' "{{pod}}")
        ];
        mappings = [
          {
            type = "value";
            options."0".text = "No recorded failure";
          }
        ];
      }
      {
        title = "Database backup age";
        type = "stat";
        unit = "s";
        thresholds = backupAge;
        targets = [
          (target ''time() - (barman_cloud_cloudnative_pg_io_last_available_backup_timestamp{${pg}} > 0)'' "{{pod}}")
        ];
      }
      {
        title = "Recovery-window start";
        type = "stat";
        unit = "dateTimeAsIso";
        targets = [
          (target ''(barman_cloud_cloudnative_pg_io_first_recoverability_point{${pg}} > 0) * 1000'' "{{pod}}")
        ];
        description = "Earliest recoverable point reported by the Barman plugin. Backup availability does not prove a successful restore.";
      }
      {
        title = "Host backup inventory";
        type = "table";
        transformations = [
          {
            id = "filterFieldsByName";
            options.include.names = ["instance" "backup" "Value"];
          }
        ];
        sortBy = [
          {
            displayName = "backup";
            desc = false;
          }
        ];
        targets = [(target ''restic_backup_job_info{${backup}}'' "{{instance}} / {{backup}}")];
        description = "Derived from every configured restic job. Includes Sunnyshore k3s and k3s-local-path, and Canalave Grafana, Loki and Prometheus.";
      }
      {
        title = "Host backup reporting health";
        type = "stat";
        unit = "bool";
        targets = [
          (target ''up{${backup}}'' "{{instance}} exporter reachable")
          (target ''1 - node_textfile_scrape_error{${backup}}'' "{{instance}} textfile healthy")
        ];
        description = "Exporter reachable and textfile healthy should both be true. The node selector applies only to host backup panels.";
      }
      {
        title = "Host backup age since last success";
        type = "table";
        transformations = [
          {
            id = "filterFieldsByName";
            options.include.names = ["instance" "backup" "Value"];
          }
        ];
        sortBy = [
          {
            displayName = "backup";
            desc = false;
          }
        ];
        unit = "s";
        thresholds = backupAge;
        targets = [
          (target ''time() - restic_backup_last_success_timestamp_seconds{${backup}}'' "{{instance}} / {{backup}}")
        ];
        description = "Warning after 28 hours, critical after 48 hours. Unknown until a successful completion is observed or seeded from systemd.";
      }
      {
        title = "Host backup latest outcome";
        type = "table";
        transformations = [
          {
            id = "filterFieldsByName";
            options.include.names = ["instance" "backup" "Value"];
          }
        ];
        sortBy = [
          {
            displayName = "backup";
            desc = false;
          }
        ];
        targets = [(target ''restic_backup_last_run_success{${backup}}'' "{{instance}} / {{backup}}")];
        mappings = [
          {
            type = "value";
            options = {
              "0" = {
                text = "Failed";
                color = "red";
              };
              "1" = {
                text = "Succeeded";
                color = "green";
              };
            };
          }
        ];
        description = "Latest completion outcome, separate from backup age. Interrupted runs count as failures; prior success is preserved.";
      }
      {
        title = "Host backup last completion";
        type = "table";
        transformations = [
          {
            id = "filterFieldsByName";
            options.include.names = ["instance" "backup" "Value"];
          }
        ];
        sortBy = [
          {
            displayName = "backup";
            desc = false;
          }
        ];
        unit = "dateTimeAsIso";
        targets = [
          (target ''restic_backup_last_completion_timestamp_seconds{${backup}} * 1000'' "{{instance}} / {{backup}}")
        ];
      }
      {
        title = "Host backup last success";
        type = "table";
        transformations = [
          {
            id = "filterFieldsByName";
            options.include.names = ["instance" "backup" "Value"];
          }
        ];
        sortBy = [
          {
            displayName = "backup";
            desc = false;
          }
        ];
        unit = "dateTimeAsIso";
        targets = [
          (target ''restic_backup_last_success_timestamp_seconds{${backup}} * 1000'' "{{instance}} / {{backup}}")
        ];
      }
    ];
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "sinnoh-infrastructure";
        folder = "Sinnoh";
        options.path = pkgs.linkFarm "sinnoh-dashboards" (map (item: {
          name = "${item.uid}.json";
          path = pkgs.writeText "${item.uid}.json" (builtins.toJSON item);
        }) [traffic backups]);
      }
    ];
  };
}
