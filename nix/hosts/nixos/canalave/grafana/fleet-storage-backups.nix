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
    prometheusVar = helpers.datasourceVariable {
      name = "prometheus";
      query = "prometheus";
      default = "Sinnoh Prometheus";
    };
    postgresPrometheusVar = helpers.datasourceVariable {
      name = "prometheus";
      query = "prometheus";
      default = "Sinnoh Prometheus";
      regex = "/(Sinnoh|Johto) Prometheus/";
    };
    variable = helpers.variable prometheus;
    nodeVariable = variable "node" ''label_values(up{job="node"}, instance)'';
    node = ''job="node",instance=~"$node"'';
    smartctl = ''job="smartctl",instance=~"$node",device=~"$drive"'';
    backupSelector = ''job="node",instance=~"$node",backup=~"$backup"'';
    btrfs = ''job="node",instance=~"$node",filesystem=~"$filesystem"'';
    btrfsAvailable = ''and on (instance) (btrfs_collector_success{${node}} == 1 and (time() - btrfs_collector_last_run_timestamp_seconds{${node}} < 900))'';
    pg = ''job="pg-shared"'';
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
    filesystemAvailableBytes = ''max by (instance,mountpoint) (node_filesystem_avail_bytes{${node},mountpoint=~"$mountpoint",fstype=~"btrfs|ext4|xfs|vfat|zfs",mountpoint!~"/var/lib/kubelet/.*|/nix/store"})'';
    filesystemCapacity = ''max by (instance,mountpoint) (node_filesystem_size_bytes{${node},mountpoint=~"$mountpoint",fstype=~"btrfs|ext4|xfs|vfat|zfs",mountpoint!~"/var/lib/kubelet/.*|/nix/store"})'';
    filesystemUsedRatio = ''1 - ${filesystemAvailableBytes} / ${filesystemCapacity}'';
    sataSsdLifeRemaining = ''smartctl_device_attribute{${smartctl},attribute_name="Percent_Lifetime_Remain",attribute_value_type="value"}'';
    storage = dashboard {
      uid = "fleet-storage";
      title = "Storage and drive health";
      description = "Filesystem capacity, disk I/O, SMART/NVMe drive health, Btrfs scrub/device errors, and NFS telemetry. Select the target cluster's Prometheus datasource.";
      tags = ["fleet" "storage"];
      time = {
        from = "now-7d";
        to = "now";
      };
      variables = [
        prometheusVar
        nodeVariable
        (variable "disk" ''label_values(node_disk_info{${node}}, device)'')
        (variable "drive" ''label_values(smartctl_device{job="smartctl",instance=~"$node"}, device)'')
        (variable "mountpoint" ''label_values(node_filesystem_size_bytes{${node},mountpoint!~"/var/lib/kubelet/.*|/nix/store"}, mountpoint)'')
        (variable "filesystem" ''label_values(btrfs_device_info{instance=~"$node"}, filesystem)'')
      ];
      panels = [
        {
          title = "Filesystem used capacity";
          type = "stat";
          unit = "percentunit";
          thresholds = [
            {
              color = "green";
              value = null;
            }
            {
              color = "orange";
              value = 0.8;
            }
            {
              color = "red";
              value = 0.9;
            }
          ];
          targets = [(target filesystemUsedRatio "{{instance}} {{mountpoint}}")];
          description = "Filesystem capacity is counted once per mountpoint, never summed across physical disks.";
        }
        {
          title = "Filesystem available bytes";
          unit = "bytes";
          targets = [(target filesystemAvailableBytes "{{instance}} {{mountpoint}}")];
        }
        {
          title = "Filesystem capacity";
          unit = "bytes";
          targets = [(target filesystemCapacity "{{instance}} {{mountpoint}}")];
        }
        {
          title = "Disk read and write bytes";
          unit = "Bps";
          targets = [
            (target ''rate(node_disk_read_bytes_total{${node},device=~"$disk"}[$__rate_interval])'' "{{instance}} {{device}} read")
            (target ''rate(node_disk_written_bytes_total{${node},device=~"$disk"}[$__rate_interval])'' "{{instance}} {{device}} write")
          ];
        }
        {
          title = "Disk busy";
          unit = "percentunit";
          targets = [
            (target ''rate(node_disk_io_time_seconds_total{${node},device=~"$disk"}[$__rate_interval])'' "{{instance}} {{device}}")
          ];
        }
        {
          title = "SMART exporter reachable";
          type = "stat";
          unit = "bool";
          expr = ''up{job="smartctl",instance=~"$node"}'';
          description = "Whether Alloy could scrape the local SMART exporter.";
        }
        {
          title = "Drives discovered";
          type = "stat";
          expr = ''smartctl_devices{job="smartctl",instance=~"$node"}'';
          description = "Number of automatically discovered drives.";
        }
        {
          title = "SMART health";
          type = "stat";
          expr = ''smartctl_device_smart_status{${smartctl}}'';
          legend = "{{instance}} {{device}}";
          description = "Drive-reported overall SMART status. Passing does not rule out failures in individual counters.";
          mappings = [
            {
              type = "value";
              options = {
                "0" = {
                  text = "Failing";
                  color = "red";
                };
                "1" = {
                  text = "Passing";
                  color = "green";
                };
              };
            }
          ];
        }
        {
          title = "Drive temperatures";
          unit = "celsius";
          expr = ''smartctl_device_temperature{${smartctl}}'';
          legend = "{{instance}} {{device}} {{temperature_type}}";
        }
        {
          title = "NVMe endurance used";
          type = "stat";
          unit = "percent";
          expr = ''smartctl_device_percentage_used{${smartctl}}'';
          legend = "{{instance}} {{device}}";
        }
        {
          title = "NVMe available spare";
          type = "stat";
          unit = "percent";
          expr = ''smartctl_device_available_spare{${smartctl}}'';
          legend = "{{instance}} {{device}}";
        }
        {
          title = "NVMe critical warning flags";
          expr = ''smartctl_device_critical_warning{${smartctl}}'';
          legend = "{{instance}} {{device}}";
          description = "Controller warning bitmask. Zero means no critical warning flags are set.";
        }
        {
          title = "NVMe media and data integrity errors";
          expr = ''smartctl_device_media_errors{${smartctl}}'';
          legend = "{{instance}} {{device}}";
        }
        {
          title = "ATA reallocated, pending, and uncorrectable sectors";
          expr = ''smartctl_device_attribute{${smartctl},attribute_id=~"5|197|198",attribute_value_type="raw"}'';
          legend = "{{instance}} {{device}} {{attribute_name}}";
        }
        {
          title = "SATA SSD life remaining";
          type = "stat";
          unit = "percent";
          targets = [(target sataSsdLifeRemaining "{{instance}} {{device}}")];
        }
        {
          title = "ATA SSD wear indicators";
          expr = ''smartctl_device_attribute{${smartctl},attribute_name=~".*(Wear|Life).*",attribute_value_type="value"}'';
          legend = "{{instance}} {{device}} {{attribute_name}}";
        }
        {
          title = "Drive power-on time";
          unit = "s";
          expr = ''smartctl_device_power_on_seconds{${smartctl}}'';
          legend = "{{instance}} {{device}}";
        }
        {
          title = "SMART command exit status";
          expr = ''smartctl_device_smartctl_exit_status{${smartctl}}'';
          legend = "{{instance}} {{device}}";
        }
        {
          title = "Btrfs collector health";
          type = "stat";
          unit = "bool";
          targets = [(target ''btrfs_collector_success{${node}}'' "{{instance}}")];
          description = "Whether the last textfile collection read Btrfs device counters and scrub records. Result panels omit stale (>15m) or failed collection.";
        }
        {
          title = "Time since Btrfs collection";
          unit = "s";
          expr = ''time() - btrfs_collector_last_run_timestamp_seconds{${node}}'';
        }
        {
          title = "Btrfs device error counters (collector)";
          expr = ''btrfs_device_errors_total{${btrfs}} ${btrfsAvailable}'';
          legend = "{{instance}} {{filesystem}} device {{device}} {{operation}}";
        }
        {
          title = "Btrfs device error counters (node exporter)";
          expr = ''node_btrfs_device_errors_total{${node}}'';
          legend = "{{instance}} {{device}} {{type}}";
        }
        {
          title = "Scrub age";
          type = "table";
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = ["instance" "filesystem" "device" "Value"];
            }
          ];
          unit = "s";
          targets = [
            (target ''(time() - btrfs_scrub_last_completion_timestamp_seconds{${btrfs}}) ${btrfsAvailable}'' "{{instance}} {{filesystem}} device {{device}}")
          ];
          thresholds = [
            {
              color = "green";
              value = null;
            }
            {
              color = "orange";
              value = 3024000;
            }
            {
              color = "red";
              value = 3888000;
            }
          ];
        }
        {
          title = "Scrub outcome";
          type = "table";
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = ["instance" "filesystem" "device" "Value"];
            }
          ];
          unit = "bool";
          targets = [
            (target ''btrfs_scrub_last_run_success{${btrfs}} ${btrfsAvailable}'' "{{instance}} {{filesystem}} device {{device}}")
          ];
        }
        {
          title = "Scrub errors";
          type = "table";
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = ["instance" "filesystem" "device" "kind" "Value"];
            }
          ];
          targets = [
            (target ''btrfs_scrub_errors{${btrfs}} ${btrfsAvailable}'' "{{instance}} {{filesystem}} device {{device}} {{kind}}")
          ];
        }
        {
          title = "Last scrub duration";
          unit = "s";
          expr = ''btrfs_scrub_duration_seconds{${btrfs}} ${btrfsAvailable}'';
          legend = "{{instance}} {{filesystem}} device {{device}}";
        }
        {
          title = "Latest scrub record completed";
          unit = "bool";
          expr = ''btrfs_scrub_finished{${btrfs}} ${btrfsAvailable}'';
          legend = "{{instance}} {{filesystem}} device {{device}}";
        }
        {
          title = "NFS server activity";
          unit = "ops";
          targets = [
            (target ''sum by(instance,method) (rate(node_nfsd_requests_total{${node}}[$__rate_interval]))'' "{{instance}} {{method}}")
          ];
        }
        {
          title = "NFS errors and retransmissions";
          unit = "ops";
          targets = [
            (target ''rate({__name__=~"node_nfsd_rpc_errors_total|node_nfs_rpc_retransmissions_total",${node}}[$__rate_interval])'' "{{instance}} {{__name__}}")
          ];
        }
      ];
    };
    backups = dashboard {
      uid = "fleet-backups";
      title = "Backups";
      description = "Restic backup inventory, outcomes, and freshness across clusters. Select the target cluster's Prometheus datasource.";
      tags = ["fleet" "backups"];
      time = {
        from = "now-7d";
        to = "now";
      };
      variables = [
        prometheusVar
        nodeVariable
        (variable "backup" ''label_values(restic_backup_job_info{instance=~"$node"}, backup)'')
      ];
      panels = [
        {
          title = "Host backup reporting health";
          type = "stat";
          unit = "bool";
          targets = [
            (target ''up{${node}}'' "{{instance}} exporter reachable")
            (target ''1 - node_textfile_scrape_error{${node}}'' "{{instance}} textfile healthy")
          ];
          description = "Exporter reachable and textfile healthy should both be true.";
        }
        {
          title = "Configured backup jobs";
          type = "stat";
          expr = ''sum by (instance) (restic_backup_job_info{${backupSelector}})'';
          description = "Scheduled system and user Restic jobs registered for reporting.";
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
          targets = [(target ''restic_backup_job_info{${backupSelector}}'' "{{instance}} / {{backup}}")];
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
            (target ''time() - restic_backup_last_success_timestamp_seconds{${backupSelector}}'' "{{instance}} / {{backup}}")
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
          targets = [(target ''restic_backup_last_run_success{${backupSelector}}'' "{{instance}} / {{backup}}")];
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
            (target ''restic_backup_last_completion_timestamp_seconds{${backupSelector}} * 1000'' "{{instance}} / {{backup}}")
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
            (target ''restic_backup_last_success_timestamp_seconds{${backupSelector}} * 1000'' "{{instance}} / {{backup}}")
          ];
        }
        {
          title = "Textfile collection errors";
          type = "stat";
          expr = ''node_textfile_scrape_error{${node}}'';
          description = "Nonzero means Alloy could not read or parse a metrics file.";
        }
      ];
    };
    postgres = dashboard {
      uid = "fleet-postgres";
      title = "Postgres";
      description = "CloudNativePG (pg-shared), Barman Cloud WAL/backup health, and Johto Immich Postgres telemetry. Select Sinnoh or Johto Prometheus.";
      tags = ["fleet" "postgres"];
      time = {
        from = "now-7d";
        to = "now";
      };
      variables = [postgresPrometheusVar];
      panels = [
        {
          title = "Postgres scrape and database health";
          type = "stat";
          unit = "bool";
          targets = [
            (target ''up{${pg}}'' "{{pod}} scrape")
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
          title = "pg-shared transactions";
          unit = "ops";
          targets = [
            (target ''rate(cnpg_pg_stat_database_xact_commit{${pg}}[$__rate_interval])'' "{{pod}} / {{datname}}")
          ];
        }
        {
          title = "pg-shared waiting backends";
          targets = [(target ''cnpg_backends_waiting_total{${pg}}'' "{{pod}} / {{datname}}")];
        }
        {
          title = "pg-shared deadlocks";
          unit = "ops";
          targets = [
            (target ''rate(cnpg_pg_stat_database_deadlocks{${pg}}[$__rate_interval])'' "{{pod}} / {{datname}}")
          ];
        }
        {
          title = "Immich Postgres health";
          type = "stat";
          unit = "bool";
          targets = [(target ''pg_up{job="immich-postgres"}'' "{{datname}}")];
          description = "Johto Immich uses database-dump recovery with no WAL recovery window.";
        }
        {
          title = "Immich connections";
          targets = [(target ''pg_stat_database_numbackends{job="immich-postgres"}'' "{{datname}}")];
        }
        {
          title = "Immich database sizes";
          unit = "bytes";
          targets = [(target ''pg_database_size_bytes{job="immich-postgres"}'' "{{datname}}")];
        }
        {
          title = "Immich transactions";
          unit = "ops";
          targets = [
            (target ''rate(pg_stat_database_xact_commit{job="immich-postgres"}[$__rate_interval])'' "{{datname}}")
          ];
        }
        {
          title = "Immich locks";
          targets = [(target ''pg_locks_count{job="immich-postgres"}'' "{{datname}} {{mode}}")];
        }
        {
          title = "Immich validated database dump age";
          type = "stat";
          unit = "s";
          targets = [
            (target ''time() - johto_immich_dump_timestamp_seconds{job="node",instance="goldenrod"}'' "goldenrod")
          ];
          thresholds = backupAge;
        }
        {
          title = "Immich offsite backup age";
          type = "stat";
          unit = "s";
          targets = [
            (target ''time() - restic_backup_last_success_timestamp_seconds{job="node",instance="goldenrod",backup="immich"}'' "goldenrod")
          ];
          thresholds = backupAge;
        }
      ];
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "fleet-storage-backups";
        folder = "Fleet";
        options.path = pkgs.linkFarm "fleet-storage-backups-dashboards" (map (item: {
          name = "${item.uid}.json";
          path = pkgs.writeText "${item.uid}.json" (builtins.toJSON item);
        }) [storage backups postgres]);
      }
    ];
  };
}
