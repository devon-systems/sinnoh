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
    prometheus = helpers.datasourceRef "prometheus" "prometheus";
    loki = helpers.datasourceRef "loki" "loki";
    prometheusVar = helpers.datasourceVariable {
      name = "prometheus";
      query = "prometheus";
      default = "Sinnoh Prometheus";
    };
    lokiVar = helpers.datasourceVariable {
      name = "loki";
      query = "loki";
      default = "Sinnoh Loki";
    };
    variable = helpers.variable prometheus;
    nodeVariable = variable "node" ''label_values(up{job="node"}, instance)'';
    node = ''job="node",instance=~"$node"'';
    filesystemCapacityUsed = ''1 - node_filesystem_avail_bytes{${node},fstype!~"tmpfs|devtmpfs|ramfs|overlay|squashfs",mountpoint!~"/var/lib/kubelet/.*|/nix/store"} / node_filesystem_size_bytes{${node},fstype!~"tmpfs|devtmpfs|ramfs|overlay|squashfs",mountpoint!~"/var/lib/kubelet/.*|/nix/store"}'';
    macosMemoryUsage = ''(node_memory_active_bytes{${node}} + node_memory_wired_bytes{${node}} + node_memory_compressed_bytes{${node}}) / node_memory_total_bytes{${node}}'';
    cominSelector = ''job="comin",host=~"$host"'';
    failedMetricDeliveries = ''sum by (job,instance) (rate(prometheus_remote_storage_samples_failed_total{job=~"alloy-host|alloy-kubernetes",instance=~"$node|alloy"}[$__rate_interval]))'';
    dashboard = specification:
      helpers.dashboard prometheus ({
          tags = ["fleet"];
          links = [
            {
              type = "dashboards";
              tags = ["fleet"];
              asDropdown = false;
              includeVars = true;
              keepTime = true;
              title = "Fleet";
            }
          ];
        }
        // specification);
    nodes = dashboard {
      uid = "fleet-nodes";
      title = "Nodes";
      description = "Host telemetry and journals across clusters. Select Prometheus and Loki datasources for the target cluster; sleeping desktops leave gaps and missing telemetry is Unknown.";
      variables = [prometheusVar lokiVar nodeVariable];
      panels = [
        {
          title = "Node exporter reachable";
          type = "stat";
          targets = [(target ''up{${node}}'' "{{instance}}")];
          unit = "bool";
        }
        {
          title = "Time since last sample";
          description = "Age of the latest node scrape timestamp in the past 24 hours, including sleeping hosts. Unknown means no sample in that window.";
          expr = ''time() - max by (instance) (max_over_time(timestamp(up{${node}})[24h:1m]))'';
          unit = "s";
        }
        {
          title = "Uptime";
          type = "stat";
          targets = [(target ''time() - node_boot_time_seconds{${node}}'' "{{instance}}")];
          unit = "s";
        }
        {
          title = "CPU busy";
          targets = [
            (target ''1 - avg by (instance) (rate(node_cpu_seconds_total{${node},mode="idle"}[$__rate_interval]))'' "{{instance}}")
          ];
          unit = "percentunit";
        }
        {
          title = "Available memory";
          targets = [
            (target ''node_memory_MemAvailable_bytes{${node}}'' "{{instance}} available")
            (target ''node_memory_MemTotal_bytes{${node}}'' "{{instance}} total")
          ];
          unit = "bytes";
        }
        {
          title = "macOS memory usage";
          expr = macosMemoryUsage;
          unit = "percentunit";
        }
        {
          title = "Memory cache and buffers";
          targets = [
            (target ''node_memory_Cached_bytes{${node}} + node_memory_Buffers_bytes{${node}} + node_memory_SReclaimable_bytes{${node}}'' "{{instance}} cache + buffers + reclaimable slab")
          ];
          unit = "bytes";
        }
        {
          title = "Swap used";
          targets = [
            (target ''node_memory_SwapTotal_bytes{${node}} - node_memory_SwapFree_bytes{${node}}'' "{{instance}}")
          ];
          unit = "bytes";
        }
        {
          title = "Memory pressure";
          targets = [
            (target ''rate(node_pressure_memory_waiting_seconds_total{${node}}[$__rate_interval])'' "{{instance}} some stalled")
            (target ''rate(node_pressure_memory_stalled_seconds_total{${node}}[$__rate_interval])'' "{{instance}} all stalled")
          ];
          unit = "percentunit";
        }
        {
          title = "CPU and IO pressure";
          unit = "percentunit";
          targets = [
            (target ''rate(node_pressure_cpu_waiting_seconds_total{${node}}[$__rate_interval])'' "{{instance}} CPU waiting")
            (target ''rate(node_pressure_io_waiting_seconds_total{${node}}[$__rate_interval])'' "{{instance}} IO waiting")
            (target ''rate(node_pressure_io_stalled_seconds_total{${node}}[$__rate_interval])'' "{{instance}} IO stalled")
          ];
        }
        {
          title = "Filesystem capacity used";
          targets = [(target filesystemCapacityUsed "{{instance}} {{mountpoint}}")];
          unit = "percentunit";
        }
        {
          title = "Disk reads and writes";
          targets = [
            (target ''rate(node_disk_read_bytes_total{${node},device!~"loop.*|ram.*"}[$__rate_interval])'' "{{instance}} {{device}} read")
            (target ''rate(node_disk_written_bytes_total{${node},device!~"loop.*|ram.*"}[$__rate_interval])'' "{{instance}} {{device}} write")
          ];
          unit = "Bps";
        }
        {
          title = "Disk busy";
          targets = [
            (target ''rate(node_disk_io_time_seconds_total{${node},device!~"loop.*|ram.*"}[$__rate_interval])'' "{{instance}} {{device}}")
          ];
          unit = "percentunit";
        }
        {
          title = "Network traffic";
          targets = [
            (target ''rate(node_network_receive_bytes_total{${node},device!~"lo|lo0|veth.*|cali.*|cni0|flannel.*"}[$__rate_interval])'' "{{instance}} {{device}} receive")
            (target ''rate(node_network_transmit_bytes_total{${node},device!~"lo|lo0|veth.*|cali.*|cni0|flannel.*"}[$__rate_interval])'' "{{instance}} {{device}} transmit")
          ];
          unit = "Bps";
        }
        {
          title = "Hardware temperature";
          expr = ''node_hwmon_temp_celsius{${node}}'';
          legend = "{{instance}} {{chip}} {{sensor}}";
          unit = "celsius";
        }
        {
          title = "Battery charge";
          expr = ''node_power_supply_capacity{${node}}'';
          legend = "{{instance}} {{power_supply}}";
          unit = "percent";
        }
        {
          title = "Failed systemd services";
          type = "stat";
          targets = [
            (target ''sum by (instance) (node_systemd_unit_state{${node},state="failed",name=~".+[.]service"})'' "{{instance}}")
          ];
        }
        {
          title = "Collector health";
          type = "table";
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = ["instance" "collector" "Value"];
            }
          ];
          unit = "bool";
          targets = [(target ''node_scrape_collector_success{${node}}'' "{{instance}} {{collector}}")];
        }
        {
          title = "Host logs";
          type = "logs";
          datasource = loki;
          gridPos.w = 24;
          description = "Linux system/user journals and macOS file-based system logs. Filter by unit, user_unit, or level in Explore.";
          expr = ''{cluster=~".+",host=~"$node",job=~"systemd-journal|system-log"}'';
        }
      ];
    };
    comin = dashboard {
      uid = "fleet-comin";
      title = "Comin";
      description = "Comin deployment state and logs. Failure flags reset when Comin restarts. Missing telemetry is unknown; sleeping desktops leave gaps.";
      tags = ["fleet" "comin"];
      variables = [
        prometheusVar
        lokiVar
        (variable "host" ''label_values(up{job="comin"}, host)'')
      ];
      panels = [
        {
          title = "Comin reachable";
          type = "stat";
          description = "Whether Alloy can scrape the local Comin exporter. This does not indicate deployment success.";
          targets = [(target ''up{${cominSelector}}'' "{{host}}")];
          mappings = [
            {
              type = "value";
              options = {
                "0" = {
                  text = "Unreachable";
                  color = "red";
                };
                "1" = {
                  text = "Reachable";
                  color = "green";
                };
              };
            }
          ];
        }
        {
          title = "Last operation failed";
          description = "1 means the latest operation failed. Flags start at 0, so zero alone does not prove the operation has run. Inspect deployment state and logs for context.";
          targets = map (operation: target "comin_last_${operation}_failed{${cominSelector}}" "{{host}} ${operation} {{remote_name}}") ["fetch" "eval" "build" "deployment"];
        }
        {
          title = "Deployment suspended";
          type = "stat";
          description = "Whether Comin has suspended deployments on this host.";
          targets = [(target ''comin_is_suspended{${cominSelector}}'' "{{host}}")];
          mappings = [
            {
              type = "value";
              options = {
                "0" = {
                  text = "Not suspended";
                  color = "green";
                };
                "1" = {
                  text = "Suspended";
                  color = "orange";
                };
              };
            }
          ];
        }
        {
          title = "Reboot required";
          type = "stat";
          description = "Comin's reboot-required flag for Linux hosts. macOS is excluded because it does not expose the same booted-system comparison.";
          targets = [(target ''comin_need_to_reboot{${cominSelector},os!="darwin"}'' "{{host}}")];
          mappings = [
            {
              type = "value";
              options = {
                "0" = {
                  text = "No reboot reported";
                  color = "green";
                };
                "1" = {
                  text = "Reboot required";
                  color = "orange";
                };
              };
            }
          ];
        }
        {
          title = "Latest reported deployment";
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = ["host" "commit_id" "status"];
            }
          ];
          type = "table";
          description = "Commit and outcome of Comin's latest reported deployment. A failed row is an attempted deployment, not the active system revision.";
          targets = [(target ''comin_deployment_info{${cominSelector}} == 1'' "{{host}}")];
        }
        {
          title = "Repository fetches per second";
          unit = "ops";
          description = "Fetch activity by repository and result. Counter resets are handled by rate().";
          targets = [
            (target ''rate(comin_fetch_count{${cominSelector}}[$__rate_interval])'' "{{host}} {{remote_name}} {{status}}")
          ];
        }
        {
          title = "Comin logs";
          gridPos.w = 24;
          type = "logs";
          datasource = loki;
          description = "Linux comin.service journals and macOS Comin file logs.";
          targets = [(target ''{cluster=~".+",host=~"$host",service="comin"}'' "")];
        }
      ];
    };
    reporting = dashboard {
      uid = "fleet-reporting-health";
      title = "Reporting health";
      description = "Monitoring backend, collector, and log pipeline health. Select Prometheus and Loki datasources for the target cluster.";
      variables = [
        prometheusVar
        lokiVar
        nodeVariable
        (variable "namespace" ''label_values(kube_pod_info, namespace)'')
      ];
      panels = [
        {
          title = "Monitoring scrape availability";
          type = "table";
          unit = "bool";
          targets = [
            (target ''up{job=~"prometheus|loki|alloy-host|alloy-kubernetes"}'' "{{job}} / {{instance}}")
          ];
          description = "Scrape results for backends and collectors. Missing data is Unknown; it does not prove that every expected source exists.";
        }
        {
          title = "Metric delivery backlog";
          targets = [
            (target ''prometheus_remote_storage_samples_pending{job=~"alloy-host|alloy-kubernetes",instance=~"$node|alloy"}'' "{{job}} / {{instance}}")
          ];
          description = "Samples waiting in Alloy's persistent metric queue. Increasing backlog means reporting is delayed.";
        }
        {
          title = "Failed metric deliveries";
          expr = failedMetricDeliveries;
          legend = "{{job}} / {{instance}}";
          unit = "ops";
        }
        {
          title = "Loki log ingestion";
          unit = "ops";
          targets = [(target ''sum(rate(loki_distributor_lines_received_total[$__rate_interval]))'' "lines/s")];
        }
        {
          title = "Dropped log entries";
          unit = "ops";
          targets = [
            (target ''sum by (job,instance) (rate(loki_write_dropped_entries_total{job=~"alloy-host|alloy-kubernetes",instance=~"$node|alloy"}[$__rate_interval]))'' "{{job}} / {{instance}}")
          ];
          description = "Entries abandoned after delivery retries. Missing counters are Unknown, not proof that no logs were lost.";
        }
        {
          title = "Monitoring memory";
          unit = "bytes";
          targets = [
            (target ''process_resident_memory_bytes{job=~"prometheus|loki|alloy-host|alloy-kubernetes"}'' "{{job}} / {{instance}}")
          ];
        }
        {
          title = "Host log heartbeats in the last five minutes";
          type = "stat";
          datasource = loki;
          targets = [
            (target ''sum by (host) (count_over_time({cluster=~".+",service="observability-canary",host=~"$node"} |= "observability_canary" [5m]))'' "{{host}}")
          ];
          description = "Each awake host emits one heartbeat per minute. Missing heartbeats can mean the host is asleep or log delivery has stopped.";
        }
        {
          title = "Log coverage by source";
          datasource = loki;
          unit = "ops";
          targets = [(target ''sum by (job) (rate({cluster=~".+"}[$__auto]))'' "{{job}}")];
        }
        {
          title = "Node textfile collection errors";
          type = "stat";
          targets = [(target ''node_textfile_scrape_error{${node}}'' "{{instance}}")];
        }
        {
          title = "Application and host logs";
          type = "logs";
          datasource = loki;
          targets = [
            (target ''{cluster=~".+",job!="kubernetes-events",node=~"$node",namespace=~"$namespace"}'' "")
          ];
          description = "Select a node or namespace to narrow the investigation. Host journals have no namespace.";
        }
        {
          title = "Kubernetes warning events";
          type = "logs";
          datasource = loki;
          targets = [
            (target ''{cluster=~".+",job="kubernetes-events",namespace=~"$namespace"} | json | type="Warning"'' "")
          ];
        }
      ];
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "fleet-nodes";
        folder = "Fleet";
        options.path = pkgs.linkFarm "fleet-nodes-dashboards" (map (item: {
          name = "${item.uid}.json";
          path = pkgs.writeText "${item.uid}.json" (builtins.toJSON item);
        }) [nodes comin reporting]);
      }
    ];
  };
}
