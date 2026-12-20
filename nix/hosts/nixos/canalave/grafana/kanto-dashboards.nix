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
    prometheus = helpers.source "Kanto Prometheus";
    loki = helpers.source "Kanto Loki";
    variable = helpers.variable prometheus;
    node = ''job="node",instance=~"$host"'';
    lemonade = ''job="lemonade",instance=~"$host"'';
    openWebui = ''job="open-webui"'';
    hostVariable = variable "host" ''label_values(up{job="node"}, instance)'';
    chipName = ''* on (instance, chip) group_left(chip_name) node_hwmon_chip_names{${node}}'';
    inferenceUnits = ''name=~"lemond.service|ollama.service|comfyui.service"'';
    inference = helpers.dashboard prometheus {
      uid = "kanto-inference";
      title = "Kanto inference";
      description = "Lemonade model serving, Open WebUI traffic, AMD GPU usage, and the inference services on Vermilion. Ollama and ComfyUI expose no metrics, so only their service state and logs appear.";
      tags = ["kanto"];
      links = [
        {
          type = "dashboards";
          tags = ["kanto"];
          asDropdown = false;
          includeVars = true;
          keepTime = true;
          title = "Kanto";
        }
      ];
      variables = [hostVariable];
      panels = [
        {
          title = "Lemonade server up";
          type = "stat";
          expr = ''lemonade_server_up{${lemonade}}'';
          description = "Lemonade's own health flag, scraped by Alloy.";
          unit = "bool";
        }
        {
          title = "Inference services active";
          expr = ''node_systemd_unit_state{${node},${inferenceUnits},state="active"}'';
          legend = "{{instance}} {{name}}";
          unit = "bool";
        }
        {
          title = "Loaded models";
          type = "table";
          expr = ''lemonade_model_loaded{${lemonade}} == 1'';
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = ["model_name" "type" "recipe" "device"];
            }
          ];
          description = "Models Lemonade currently holds in memory.";
        }
        {
          title = "Lemonade requests per second";
          expr = ''sum by (model_name) (rate(lemonade_model_requests_total{${lemonade}}[$__rate_interval]))'';
          legend = "{{model_name}}";
          unit = "reqps";
        }
        {
          title = "Lemonade tokens per second";
          targets = [
            (target ''rate(lemonade_input_tokens_total{${lemonade}}[$__rate_interval])'' "{{instance}} input")
            (target ''rate(lemonade_output_tokens_total{${lemonade}}[$__rate_interval])'' "{{instance}} output")
          ];
          description = "Token throughput across all models.";
        }
        {
          title = "Generation speed of last request";
          expr = ''lemonade_model_tokens_per_second{${lemonade}}'';
          legend = "{{model_name}}";
          description = "Output tokens per second for the most recent completed request. The value holds between requests.";
        }
        {
          title = "Time to first token of last request";
          expr = ''lemonade_model_time_to_first_token_seconds{${lemonade}}'';
          legend = "{{model_name}}";
          description = "Prompt processing time for the most recent completed request. The value holds between requests.";
          unit = "s";
        }
        {
          title = "Lemonade memory";
          targets = [
            (target ''lemonade_memory_used_gb{${lemonade}}'' "{{instance}} system memory used")
            (target ''lemonade_vram_used_gb{${lemonade}}'' "{{instance}} GPU memory used")
          ];
          description = "Host-wide usage as Lemonade reports it, in GiB. GPU memory includes GTT.";
          unit = "gbytes";
        }
        {
          title = "GPU busy";
          expr = ''node_drm_gpu_busy_percent{${node}}'';
          legend = "{{instance}} {{card}}";
          unit = "percent";
        }
        {
          title = "GPU memory used";
          targets = [
            (target ''node_drm_memory_gtt_used_bytes{${node}}'' "{{instance}} {{card}} GTT used")
            (target ''node_drm_memory_gtt_size_bytes{${node}}'' "{{instance}} {{card}} GTT size")
            (target ''node_drm_memory_vram_used_bytes{${node}}'' "{{instance}} {{card}} VRAM used")
            (target ''node_drm_memory_vram_size_bytes{${node}}'' "{{instance}} {{card}} VRAM size")
          ];
          description = "The integrated GPU has a small VRAM carve-out and holds models in GTT, which is system memory mapped for the GPU.";
          unit = "bytes";
        }
        {
          title = "GPU power";
          expr = ''node_hwmon_power_average_watt{${node}} ${chipName}'';
          legend = "{{instance}} {{chip_name}} {{sensor}}";
          description = "Average power reported by the amdgpu driver (PPT).";
          unit = "watt";
        }
        {
          title = "Open WebUI users";
          targets = [
            (target ''webui_users_active{${openWebui}}'' "active now")
            (target ''webui_users_active_today{${openWebui}}'' "active today")
            (target ''webui_users_total{${openWebui}}'' "registered")
          ];
          description = "Open WebUI pushes these over OTLP, so they are not filtered by host.";
        }
        {
          title = "Open WebUI requests by status";
          expr = ''sum by (http_status_code) (rate(http_server_requests_total{${openWebui}}[$__rate_interval]))'';
          legend = "{{http_status_code}}";
          unit = "reqps";
        }
        {
          title = "Open WebUI request duration p95";
          expr = ''histogram_quantile(0.95, sum by (le) (rate(http_server_duration_milliseconds_bucket{${openWebui}}[$__rate_interval])))'';
          legend = "p95";
          description = "Server-side HTTP duration across all routes. Streaming chat responses count until the stream ends.";
          unit = "ms";
        }
        {
          title = "Inference service logs";
          type = "logs";
          datasource = loki;
          description = "Journals of lemond, ollama, and comfyui on the host.";
          expr = ''{host=~"$host",job="systemd-journal",unit=~"lemond.service|ollama.service|comfyui.service"}'';
        }
      ];
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "kanto-infrastructure";
        folder = "Kanto";
        options.path = pkgs.linkFarm "kanto-dashboards" [
          {
            name = "${inference.uid}.json";
            path = pkgs.writeText "${inference.uid}.json" (builtins.toJSON inference);
          }
        ];
      }
    ];
  };
}
