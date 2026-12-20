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
    prometheus = helpers.source "Johto Prometheus";
    variable = helpers.variable prometheus;
    dashboard = uid: title: variables: panels:
      helpers.dashboard prometheus {
        inherit uid title variables panels;
        description = "Johto telemetry collected every 30 seconds. Unknown means telemetry is absent, not healthy.";
        tags = ["johto"];
        links = [
          {
            type = "dashboards";
            tags = ["johto"];
            asDropdown = false;
            includeVars = true;
            keepTime = true;
            title = "Johto";
          }
        ];
        time = {
          from =
            if uid == "johto-postgres-backups"
            then "now-7d"
            else "now-6h";
          to = "now";
        };
      };
    node = ''job="node",instance=~"$node"'';
    btrfsAvailable = ''and on (instance) (btrfs_collector_success{${node}} == 1 and (time() - btrfs_collector_last_run_timestamp_seconds{${node}} < 900))'';
    nodeVariable = variable "node" ''label_values(up{job="node"}, instance)'';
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
    backups = dashboard "johto-postgres-backups" "Postgres and backups" [nodeVariable] [
      {
        title = "Postgres scrape and database health";
        type = "stat";
        unit = "bool";
        targets = [
          (target ''up{${pg}}'' "{{pod}} scrape")
          (target ''sum(up{${pg}}) == bool 1'' "Postgres instance reachable")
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
        title = "Replication";
        type = "stat";
        targets = [
          (target ''0 * cnpg_collector_up{${pg}}'' "pg-shared")
          (target ''0 * pg_up{job="immich-postgres"}'' "Immich")
        ];
        mappings = [
          {
            type = "value";
            options."0".text = "Not configured";
          }
        ];
        description = "Both Johto databases have one instance. Replication is not configured.";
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
        description = "Derived from every configured restic job. Includes all 16 configured Goldenrod and Olivine jobs.";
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

      {
        title = "Immich Postgres health";
        type = "stat";
        unit = "bool";
        targets = [(target ''pg_up{job="immich-postgres"}'' "{{datname}} {{mode}}")];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
      }

      {
        title = "Immich connections";
        type = "timeseries";
        unit = "short";
        targets = [(target ''pg_stat_database_numbackends{job="immich-postgres"}'' "{{datname}} {{mode}}")];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
      }

      {
        title = "Immich database sizes";
        type = "timeseries";
        unit = "bytes";
        targets = [(target ''pg_database_size_bytes{job="immich-postgres"}'' "{{datname}} {{mode}}")];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
      }

      {
        title = "Immich transactions";
        type = "timeseries";
        unit = "ops";
        targets = [
          (target ''rate(pg_stat_database_xact_commit{job="immich-postgres"}[$__rate_interval])'' "{{datname}} {{mode}}")
        ];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
      }

      {
        title = "Immich locks";
        type = "timeseries";
        unit = "short";
        targets = [(target ''pg_locks_count{job="immich-postgres"}'' "{{datname}} {{mode}}")];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
      }

      {
        title = "pg-shared transactions";
        type = "timeseries";
        unit = "ops";
        targets = [
          (target ''rate(cnpg_pg_stat_database_xact_commit{${pg}}[$__rate_interval])'' "{{datname}} {{mode}}")
        ];
      }

      {
        title = "pg-shared waiting backends";
        type = "timeseries";
        unit = "short";
        targets = [(target ''cnpg_backends_waiting_total{${pg}}'' "{{datname}} {{mode}}")];
      }

      {
        title = "pg-shared deadlocks";
        type = "timeseries";
        unit = "ops";
        targets = [
          (target ''rate(cnpg_pg_stat_database_deadlocks{${pg}}[$__rate_interval])'' "{{datname}} {{mode}}")
        ];
      }

      {
        title = "Immich validated database dump age";
        type = "stat";
        unit = "s";
        targets = [
          (target ''time() - johto_immich_dump_timestamp_seconds{job="node",instance="goldenrod"}'' "{{datname}} {{mode}}")
        ];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
        thresholds = backupAge;
      }

      {
        title = "Immich offsite backup age";
        type = "stat";
        unit = "s";
        targets = [
          (target ''time() - restic_backup_last_success_timestamp_seconds{job="node",instance="goldenrod",backup="immich"}'' "{{datname}} {{mode}}")
        ];
        description = "Immich uses database-dump recovery. Files are backed up after the database dump while applications remain online; there is no WAL recovery window.";
        thresholds = backupAge;
      }
    ];
    dataAndMediaUsedCapacity = ''1 - max by (instance,mountpoint) (node_filesystem_avail_bytes{${node},mountpoint=~"/mnt/(Data|Media)"}) / max by (instance,mountpoint) (node_filesystem_size_bytes{${node},mountpoint=~"/mnt/(Data|Media)"})'';
    filesystemAvailableBytes = ''max by (instance,mountpoint) (node_filesystem_avail_bytes{${node},mountpoint=~"$mountpoint",fstype=~"btrfs|ext4|xfs|vfat|zfs",mountpoint!~"/var/lib/kubelet/.*|/nix/store"})'';
    filesystemCapacity = ''max by (instance,mountpoint) (node_filesystem_size_bytes{${node},mountpoint=~"$mountpoint",fstype=~"btrfs|ext4|xfs|vfat|zfs",mountpoint!~"/var/lib/kubelet/.*|/nix/store"})'';
    sataSsdLifeRemaining = ''smartctl_device_attribute{job="smartctl",instance=~"$node",device=~"$disk",attribute_name="Percent_Lifetime_Remain",attribute_value_type="value"}'';
    storage = dashboard "johto-storage" "Storage and disks" [nodeVariable (variable "disk" ''label_values(node_disk_info{${node}}, device)'') (variable "mountpoint" ''label_values(node_filesystem_size_bytes{${node},mountpoint!~"/var/lib/kubelet/.*|/nix/store"}, mountpoint)'')] [
      {
        title = "Data and Media used capacity";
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
        type = "stat";
        unit = "percentunit";
        targets = [
          (target dataAndMediaUsedCapacity "{{instance}} {{mountpoint}}")
        ];
        description = "Filesystem capacity is counted once per mountpoint, never summed across physical disks. Disk filters apply to physical disk panels only.";
      }

      {
        title = "Filesystem available bytes";
        type = "timeseries";
        unit = "bytes";
        targets = [
          (target filesystemAvailableBytes "{{instance}} {{mountpoint}}")
        ];
      }

      {
        title = "Filesystem capacity";
        type = "timeseries";
        unit = "bytes";
        targets = [
          (target filesystemCapacity "{{instance}} {{mountpoint}}")
        ];
        description = "Filesystem capacity is counted once per mountpoint, never summed across physical disks. Disk filters apply to physical disk panels only.";
      }

      {
        title = "Disk read bytes";
        type = "timeseries";
        unit = "Bps";
        targets = [
          (target ''rate(node_disk_read_bytes_total{${node},device=~"$disk"}[$__rate_interval])'' "{{instance}} {{device}}")
        ];
      }

      {
        title = "Disk write bytes";
        type = "timeseries";
        unit = "Bps";
        targets = [
          (target ''rate(node_disk_written_bytes_total{${node},device=~"$disk"}[$__rate_interval])'' "{{instance}} {{device}}")
        ];
      }

      {
        title = "Disk busy";
        type = "timeseries";
        unit = "percentunit";
        targets = [
          (target ''rate(node_disk_io_time_seconds_total{${node},device=~"$disk"}[$__rate_interval])'' "{{instance}} {{device}}")
        ];
      }

      {
        title = "SMART health";
        type = "stat";
        unit = "bool";
        targets = [
          (target ''smartctl_device_smart_status{job="smartctl",instance=~"$node",device=~"$disk"}'' "{{device}}")
        ];
      }

      {
        title = "Disk temperatures";
        type = "timeseries";
        unit = "celsius";
        targets = [
          (target ''smartctl_device_temperature{job="smartctl",instance=~"$node",device=~"$disk"}'' "{{device}} {{temperature_type}}")
        ];
      }

      {
        title = "NVMe percentage used";
        type = "stat";
        unit = "percent";
        targets = [
          (target ''smartctl_device_percentage_used{job="smartctl",instance=~"$node",device=~"$disk"}'' "{{device}}")
        ];
      }

      {
        title = "SATA SSD life remaining";
        type = "stat";
        unit = "percent";
        targets = [
          (target sataSsdLifeRemaining "{{device}}")
        ];
      }

      {
        title = "Btrfs collector health";
        type = "stat";
        unit = "bool";
        targets = [(target ''btrfs_collector_success{${node}}'' "{{instance}}")];
        description = "Whether the last collection could read device counters and scrub records. Result panels omit failed or stale collection.";
      }

      {
        title = "Btrfs device errors";
        type = "timeseries";
        unit = "short";
        targets = [
          (target ''btrfs_device_errors_total{${node}} ${btrfsAvailable}'' "{{instance}} {{filesystem}} device {{device}} {{operation}}")
        ];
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
          (target ''(time() - btrfs_scrub_last_completion_timestamp_seconds{${node}}) ${btrfsAvailable}'' "{{filesystem}} device {{device}}")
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
          (target ''btrfs_scrub_last_run_success{${node}} ${btrfsAvailable}'' "{{filesystem}} device {{device}}")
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
        unit = "short";
        targets = [
          (target ''btrfs_scrub_errors{${node}} ${btrfsAvailable}'' "{{filesystem}} device {{device}} {{kind}}")
        ];
      }

      {
        title = "NFS server activity";
        type = "timeseries";
        unit = "ops";
        targets = [
          (target ''sum by(instance,method) (rate(node_nfsd_requests_total{${node}}[$__rate_interval]))'' "{{instance}} {{method}}")
        ];
      }

      {
        title = "NFS errors and retransmissions";
        type = "timeseries";
        unit = "ops";
        targets = [
          (target ''rate({__name__=~"node_nfsd_rpc_errors_total|node_nfs_rpc_retransmissions_total",${node}}[$__rate_interval])'' "{{instance}} {{__name__}}")
        ];
      }
    ];
    servarrQueue = servarr: ''sum by(job) (${servarr}_queue_total{job=~"$application"}) or on(job) (0 * (${servarr}_system_status{job=~"$application"} == 1) and on(job) (up{job="${servarr}"} == 1) unless on(job) (increase(${servarr}_scrape_requests_total{code!~"2.."}[2m]) > 0))'';
    libraryTotals = ''{__name__=~"sonarr_series_total|sonarr_episode_total|radarr_movie_total|lidarr_artists_total|lidarr_albums_total|lidarr_songs_total",job=~"$application"}'';
    missingContentAndSubtitles = ''{__name__=~"sonarr_episode_missing_total|radarr_movie_missing_total|lidarr_albums_missing_total|bazarr_(movie_)?subtitles_missing_total",job=~"$application"}'';
    applicationRequestFailures = ''sum by(job,code) (rate({__name__=~"(sonarr|radarr|lidarr|prowlarr|bazarr)_scrape_requests_total",job=~"$application",code!~"2.."}[$__rate_interval]))'';
    media = dashboard "johto-media-services" "Media services" [(variable "application" ''label_values(exportarr_app_info, job)'')] [
      {
        title = "Exporter health";
        type = "stat";
        unit = "bool";
        targets = [
          (target ''up{job=~"$application",job=~"sonarr|radarr|lidarr|prowlarr|bazarr"}'' "{{job}}")
        ];
      }

      {
        title = "Application health";
        type = "stat";
        unit = "bool";
        targets = [
          (target ''{__name__=~"(sonarr|radarr|lidarr|prowlarr|bazarr)_system_status",job=~"$application"}'' "{{job}}")
        ];
      }

      {
        title = "Health issues";
        type = "table";
        transformations = [
          {
            id = "filterFieldsByName";
            options.include.names = ["job" "message" "Value"];
          }
        ];
        unit = "short";
        targets = [
          (target ''{__name__=~"(sonarr|radarr|lidarr|prowlarr|bazarr)_system_health_issues",job=~"$application"}'' "{{job}} {{message}}")
        ];
      }

      {
        title = "Sonarr queue";
        type = "stat";
        unit = "short";
        targets = [
          (target (servarrQueue "sonarr") "{{job}}")
        ];
        description = "An absent queue is zero only with current successful application telemetry and no recent failed requests.";
      }

      {
        title = "Radarr queue";
        type = "stat";
        unit = "short";
        targets = [
          (target (servarrQueue "radarr") "{{job}}")
        ];
        description = "An absent queue is zero only with current successful application telemetry and no recent failed requests.";
      }

      {
        title = "Lidarr queue";
        type = "stat";
        unit = "short";
        targets = [
          (target (servarrQueue "lidarr") "{{job}}")
        ];
        description = "An absent queue is zero only with current successful application telemetry and no recent failed requests.";
      }

      {
        title = "Library totals";
        type = "timeseries";
        unit = "short";
        targets = [
          (target libraryTotals "{{job}} {{__name__}} {{indexer}} {{language}}")
        ];
      }

      {
        title = "Missing content and subtitles";
        type = "timeseries";
        unit = "short";
        targets = [
          (target missingContentAndSubtitles "{{job}} {{__name__}} {{indexer}} {{language}}")
        ];
      }

      {
        title = "Indexer availability";
        type = "timeseries";
        unit = "short";
        targets = [
          (target ''{__name__=~"prowlarr_indexer_enabled_total|prowlarr_indexer_unavailable",job=~"$application"}'' "{{job}} {{__name__}} {{indexer}} {{language}}")
        ];
      }

      {
        title = "Indexer response times";
        type = "timeseries";
        unit = "ms";
        targets = [
          (target ''{__name__=~"prowlarr_indexer_average_response_time_ms",job=~"$application"}'' "{{indexer}}")
        ];
      }

      {
        title = "Indexer failures in application history";
        type = "timeseries";
        unit = "short";
        targets = [
          (target ''{__name__=~"prowlarr_indexer_failed_(queries|auth_queries|grabs|rss_queries)_total",job=~"$application"}'' "{{job}} {{__name__}} {{indexer}} {{language}}")
        ];
      }

      {
        title = "Collection duration";
        type = "timeseries";
        unit = "s";
        targets = [
          (target ''{__name__=~"(sonarr|radarr|lidarr|prowlarr|bazarr)_scrape_duration_seconds",job=~"$application"}'' "{{job}} {{__name__}} {{indexer}} {{language}}")
        ];
      }

      {
        title = "Application request failures";
        type = "timeseries";
        unit = "ops";
        targets = [
          (target applicationRequestFailures "{{job}} {{code}}")
        ];
      }
    ];
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "johto-infrastructure";
        folder = "Johto";
        options.path = pkgs.linkFarm "johto-dashboards" (map (item: {
          name = "${item.uid}.json";
          path = pkgs.writeText "${item.uid}.json" (builtins.toJSON item);
        }) [storage backups media]);
      }
    ];
  };
}
