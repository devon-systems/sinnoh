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
    servarrQueue = servarr: ''sum by(job) (${servarr}_queue_total{job=~"$application"}) or on(job) (0 * (${servarr}_system_status{job=~"$application"} == 1) and on(job) (up{job="${servarr}"} == 1) unless on(job) (increase(${servarr}_scrape_requests_total{code!~"2.."}[2m]) > 0))'';
    libraryTotals = ''{__name__=~"sonarr_series_total|sonarr_episode_total|radarr_movie_total|lidarr_artists_total|lidarr_albums_total|lidarr_songs_total",job=~"$application"}'';
    missingContentAndSubtitles = ''{__name__=~"sonarr_episode_missing_total|radarr_movie_missing_total|lidarr_albums_missing_total|bazarr_(movie_)?subtitles_missing_total",job=~"$application"}'';
    applicationRequestFailures = ''sum by(job,code) (rate({__name__=~"(sonarr|radarr|lidarr|prowlarr|bazarr)_scrape_requests_total",job=~"$application",code!~"2.."}[$__rate_interval]))'';
    media = helpers.dashboard prometheus {
      uid = "johto-media-services";
      title = "Media services";
      description = "Johto Servarr/Prowlarr/Bazarr exporter telemetry. Unknown means telemetry is absent, not healthy.";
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
      variables = [(variable "application" ''label_values(exportarr_app_info, job)'')];
      panels = [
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
          targets = [(target (servarrQueue "sonarr") "{{job}}")];
          description = "An absent queue is zero only with current successful application telemetry and no recent failed requests.";
        }
        {
          title = "Radarr queue";
          type = "stat";
          unit = "short";
          targets = [(target (servarrQueue "radarr") "{{job}}")];
          description = "An absent queue is zero only with current successful application telemetry and no recent failed requests.";
        }
        {
          title = "Lidarr queue";
          type = "stat";
          unit = "short";
          targets = [(target (servarrQueue "lidarr") "{{job}}")];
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
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "johto-infrastructure";
        folder = "Johto";
        options.path = pkgs.linkFarm "johto-dashboards" [
          {
            name = "${media.uid}.json";
            path = pkgs.writeText "${media.uid}.json" (builtins.toJSON media);
          }
        ];
      }
    ];
  };
}
