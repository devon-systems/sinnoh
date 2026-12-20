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
      interval = "1m";
    };
    inherit (helpers) target;
    prometheus = helpers.source "Hoenn Prometheus";
    loki = helpers.source "Hoenn Loki";
    thimbleLogs = ''{cluster="hoenn",namespace="thimble",container="thimble"}'';
    thimbleQuantile = q: metric: by: ''histogram_quantile(${q}, sum by (${by}le) (rate(${metric}_bucket{job="thimble"}[$__range])))'';
    thimbleIncrease = by: metric: ''sum by (${by}) (increase(${metric}{job="thimble"}[$__range]))'';
    thimble = helpers.dashboard prometheus {
      uid = "hoenn-thimble";
      title = "Thimble";
      description = "Thimble PR reviews on Mauville: outcomes, agent cost, and how static analysis feeds the reviews. Reviews are infrequent, so panels summarize the selected range.";
      tags = ["hoenn" "thimble"];
      time = {
        from = "now-7d";
        to = "now";
      };
      panels = [
        {
          title = "Reviews by outcome";
          type = "stat";
          expr = thimbleIncrease "outcome" "thimble_reviews_total";
          legend = "{{outcome}}";
        }
        {
          title = "Reviews that used up their turns";
          type = "stat";
          datasource = loki;
          expr = ''sum(count_over_time(${thimbleLogs} |= "review loop finished" | json | wrapped_up="true" [$__range]))'';
          description = "Reviews that spent agent.max_turns without posting and were limited to posting the review. A rising count means the turn budget is too small or the agent explores too much.";
        }
        {
          title = "Turns per review";
          type = "stat";
          targets = [
            (target (thimbleQuantile "0.5" "thimble_review_turns" "") "median")
            (target (thimbleQuantile "0.9" "thimble_review_turns" "") "p90")
          ];
          description = "Interpolated from histogram buckets, so values are approximate.";
        }
        {
          title = "Review duration";
          type = "stat";
          targets = [
            (target (thimbleQuantile "0.5" "thimble_review_duration_seconds" "") "median")
            (target (thimbleQuantile "0.9" "thimble_review_duration_seconds" "") "p90")
          ];
          unit = "s";
          description = "End to end, including workspace preparation and static analysis. Interpolated from histogram buckets.";
        }
        {
          title = "LLM tokens";
          type = "stat";
          expr = thimbleIncrease "type" "thimble_llm_tokens_total";
          legend = "{{type}}";
        }
        {
          title = "Input tokens per review";
          type = "stat";
          expr = ''sum(increase(thimble_llm_tokens_total{job="thimble",type="input"}[$__range])) / sum(increase(thimble_review_turns_count{job="thimble"}[$__range]))'';
          description = "Input tokens divided by agent sessions. Includes cached input.";
        }
        {
          title = "Static analyzer runs";
          type = "stat";
          expr = ''${thimbleIncrease "tool, status" "thimble_static_analyzer_runs_total"} > 0'';
          legend = "{{tool}} {{status}}";
          description = "Analyzers that ran in the selected range. Failed or unavailable runs mean the agent reviewed those files without that tool's input.";
        }
        {
          title = "Static analyzer duration (p90)";
          type = "stat";
          expr = thimbleQuantile "0.9" "thimble_static_analyzer_duration_seconds" "tool, ";
          legend = "{{tool}}";
          unit = "s";
          description = "Includes the Landlock sandbox start. Unknown means the analyzer did not run in the selected range.";
        }
        {
          title = "Static analyzer findings";
          type = "stat";
          expr = ''${thimbleIncrease "tool, lines" "thimble_static_analyzer_findings_total"} > 0'';
          legend = "{{tool}} {{lines}}";
          description = "Only findings on changed lines reach the agent's prompt. Findings on unchanged lines are counted but not shown.";
        }
        {
          title = "Changed-line findings the review cited";
          type = "stat";
          expr = ''${thimbleIncrease "tool" "thimble_static_analyzer_findings_cited_total"} / (sum by (tool) (increase(thimble_static_analyzer_findings_total{job="thimble",lines="changed"}[$__range])) > 0)'';
          legend = "{{tool}}";
          unit = "percentunit";
          description = "Share of analyzer findings that a posted full review finding overlaps (same file, within two lines). Overlap shows the agent used a lead, not that the finding was correct. Findings over the 50-per-tool prompt cap count as not cited.";
        }
        {
          title = "Review findings overlapping static analysis";
          type = "stat";
          expr = thimbleIncrease "overlaps_analyzer" "thimble_review_findings_total";
          legend = "overlaps analyzer: {{overlaps_analyzer}}";
          description = "Line-anchored findings in posted full reviews where analysis ran. False counts are findings the agent found on its own.";
        }
        {
          title = "Static analysis logs";
          type = "logs";
          datasource = loki;
          expr = ''${thimbleLogs} |~ "static analysis (finished|uptake)"'';
          description = "Per-review analyzer results and uptake: which findings were shown and which the review cited.";
        }
        {
          title = "Thimble warnings and errors";
          type = "logs";
          datasource = loki;
          expr = ''${thimbleLogs} | json | level=~"WARN|ERROR"'';
          gridPos.w = 24;
        }
      ];
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "hoenn-desktops";
        folder = "Hoenn";
        options.path = pkgs.linkFarm "hoenn-dashboards" [
          {
            name = "${thimble.uid}.json";
            path = pkgs.writeText "${thimble.uid}.json" (builtins.toJSON thimble);
          }
        ];
      }
    ];
  };
}
