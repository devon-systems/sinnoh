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
    selectedPods = ''pod_workload_info{node=~"$node",namespace=~"$namespace",workload=~"$workload",pod=~"$pod"}'';
    container = ''job="cadvisor",container!="",container!="POD",image!="",namespace=~"$namespace",pod=~"$pod",node=~"$node"'';
    joinPods = expression: "(${expression}) * on (namespace, pod) group_left(workload, workload_kind) ${selectedPods}";
    cpuThrottledRatio = ''sum by (namespace, pod, container) (rate(container_cpu_cfs_throttled_periods_total{${container}}[$__rate_interval])) / sum by (namespace, pod, container) (rate(container_cpu_cfs_periods_total{${container}}[$__rate_interval]))'';
    kubeContainer = ''job="kube-state-metrics",namespace=~"$namespace",pod=~"$pod"'';
    activeContainerReadiness = ''kube_pod_container_status_ready{${kubeContainer}} and on (namespace, pod) (kube_pod_status_phase{${kubeContainer},phase=~"Pending|Running|Unknown"} == 1)'';
    containerResourceLimits = resource: ''kube_pod_container_resource_limits{${kubeContainer},resource="${resource}"} or on (namespace, pod, container) (0 * kube_pod_container_info{${kubeContainer}} - 1)'';
    nodeContainerRequests = resource: ''sum by (node) (kube_pod_container_resource_requests{job="kube-state-metrics",node=~"$node",resource="${resource}"} and on(namespace,pod) (kube_pod_status_phase{job="kube-state-metrics",phase=~"Running|Pending"} == 1))'';
    workloads = helpers.dashboard prometheus {
      uid = "fleet-kubernetes-workloads";
      title = "Kubernetes workloads";
      description = "Kubernetes container, controller, Flux, and pod log telemetry across clusters. Select Prometheus and Loki datasources for the target cluster.";
      tags = ["fleet" "kubernetes"];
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
      variables = [
        prometheusVar
        lokiVar
        (variable "node" ''label_values(kube_node_info{job="kube-state-metrics"}, node)'')
        (variable "namespace" ''label_values(pod_workload_info{node=~"$node"}, namespace)'')
        (variable "workload" ''label_values(pod_workload_info{node=~"$node",namespace=~"$namespace"}, workload)'')
        (variable "pod" ''label_values(pod_workload_info{node=~"$node",namespace=~"$namespace",workload=~"$workload"}, pod)'')
      ];
      panels =
        [
          {
            title = "Collector scrape health";
            type = "stat";
            targets = [
              (target ''up{job=~"cadvisor|kube-state-metrics|flux"}'' "{{job}} {{instance}}")
              (target ''kube_node_status_condition{job="kube-state-metrics",node=~"$node",condition="Ready",status="true"}'' "{{node}} Ready")
            ];
            unit = "bool";
          }
          {
            title = "Pod placement";
            type = "table";
            transformations = [
              {
                id = "filterFieldsByName";
                options.include.names = ["namespace" "workload" "pod" "node"];
              }
            ];
            targets = [
              (target selectedPods "{{namespace}} / {{workload_kind}} {{workload}} / {{pod}} on {{node}}")
            ];
            description = "One series per pod. ReplicaSet ownership resolves to its Deployment; Jobs remain individually selectable.";
          }
          {
            title = "Container CPU consumption";
            unit = "cores";
            targets = [
              (target (joinPods ''sum by (namespace, pod, container) (rate(container_cpu_usage_seconds_total{${container}}[$__rate_interval]))'') "{{namespace}} / {{pod}} / {{container}}")
            ];
          }
          {
            title = "CPU throttled periods";
            unit = "percentunit";
            targets = [
              (target (joinPods cpuThrottledRatio) "{{pod}} / {{container}}")
            ];
            description = "Fraction of CFS periods throttled. An unset CPU limit may have no CFS series.";
          }
          {
            title = "Memory working set";
            unit = "bytes";
            targets = [
              (target (joinPods ''sum by (namespace, pod, container) (container_memory_working_set_bytes{${container}})'') "{{pod}} / {{container}}")
            ];
            description = "cAdvisor working set excludes inactive file cache. It is distinct from RSS.";
          }
          {
            title = "Memory RSS";
            unit = "bytes";
            targets = [
              (target (joinPods ''sum by (namespace, pod, container) (container_memory_rss{${container}})'') "{{pod}} / {{container}}")
            ];
            description = "Resident anonymous and swap-cache memory as reported by cAdvisor, separate from working set.";
          }
        ]
        ++ lib.concatMap (resource: [
          {
            title = "Container ${resource} requests";
            unit =
              if resource == "cpu"
              then "cores"
              else "bytes";
            targets = [
              (target (joinPods ''kube_pod_container_resource_requests{${kubeContainer},resource="${resource}"}'') "{{pod}} / {{container}}")
            ];
          }
          {
            title = "Container ${resource} limits";
            type = "table";
            transformations = [
              {
                id = "filterFieldsByName";
                options.include.names = ["namespace" "pod" "container" "Value"];
              }
            ];
            unit =
              if resource == "cpu"
              then "cores"
              else "bytes";
            targets = [
              (target (joinPods (containerResourceLimits resource)) "{{pod}} / {{container}}")
            ];
            mappings = [
              {
                type = "value";
                options."-1" = {
                  text = "Unset";
                  color = "text";
                };
              }
            ];
            description = "Unset means kube-state-metrics reports the container without this resource limit. Missing telemetry remains Unknown.";
          }
          {
            title = "Node allocatable ${resource} and all container requests";
            unit =
              if resource == "cpu"
              then "cores"
              else "bytes";
            targets = [
              (target ''kube_node_status_allocatable{job="kube-state-metrics",node=~"$node",resource="${resource}"}'' "{{node}} allocatable")
              (target (nodeContainerRequests resource) "{{node}} requested")
            ];
            description = "Node-wide totals ignore namespace, workload and pod filters. Container requests exclude pod overhead and init-container scheduling rules.";
          }
        ]) ["cpu" "memory"]
        ++ [
          {
            title = "Container restarts in selected range";
            targets = [
              (target (joinPods ''increase(kube_pod_container_status_restarts_total{${kubeContainer}}[$__range])'') "{{pod}} / {{container}}")
            ];
          }
          {
            title = "OOM events in selected range";
            targets = [
              (target (joinPods ''sum by (namespace, pod, container) (increase(container_oom_events_total{${container}}[$__range]))'') "{{pod}} / {{container}}")
            ];
          }
          {
            title = "Last termination was OOMKilled";
            type = "table";
            transformations = [
              {
                id = "filterFieldsByName";
                options.include.names = ["namespace" "pod" "container" "Value"];
              }
            ];
            targets = [
              (target (joinPods ''kube_pod_container_status_last_terminated_reason{${kubeContainer},reason="OOMKilled"}'') "{{pod}} / {{container}}")
            ];
            description = "Last known termination reason, not an event count. No termination history shows Unknown.";
          }
          {
            title = "Active container readiness";
            type = "table";
            transformations = [
              {
                id = "filterFieldsByName";
                options.include.names = ["namespace" "pod" "container" "Value"];
              }
            ];
            unit = "bool";
            targets = [
              (target (joinPods activeContainerReadiness) "{{pod}} / {{container}}")
            ];
            description = "Readiness of running, pending, and unknown pods. Retained succeeded and failed pods, including evicted pods, are excluded from current readiness.";
          }
          {
            title = "Desired and available deployment replicas";
            targets = [
              (target ''kube_deployment_spec_replicas{job="kube-state-metrics",namespace=~"$namespace",deployment=~"$workload"}'' "{{namespace}} / {{deployment}} desired")
              (target ''kube_deployment_status_replicas_available{job="kube-state-metrics",namespace=~"$namespace",deployment=~"$workload"}'' "{{namespace}} / {{deployment}} available")
            ];
            description = "Controller totals follow namespace and workload filters, including controllers with zero pods. Node and pod filters do not restrict these totals.";
          }
          {
            title = "StatefulSet and DaemonSet replicas";
            targets = [
              (target ''kube_statefulset_replicas{job="kube-state-metrics",namespace=~"$namespace",statefulset=~"$workload"}'' "{{statefulset}} desired")
              (target ''kube_statefulset_status_replicas_ready{job="kube-state-metrics",namespace=~"$namespace",statefulset=~"$workload"}'' "{{statefulset}} ready")
              (target ''kube_daemonset_status_desired_number_scheduled{job="kube-state-metrics",namespace=~"$namespace",daemonset=~"$workload"}'' "{{daemonset}} desired")
              (target ''kube_daemonset_status_number_available{job="kube-state-metrics",namespace=~"$namespace",daemonset=~"$workload"}'' "{{daemonset}} available")
            ];
            description = "Controller totals follow namespace and workload filters; node and pod filters do not apply.";
          }
          {
            title = "Job outcomes";
            targets = [
              (target ''kube_job_status_succeeded{job="kube-state-metrics",namespace=~"$namespace",job_name=~"$workload"}'' "{{job_name}} succeeded")
              (target ''kube_job_status_failed{job="kube-state-metrics",namespace=~"$namespace",job_name=~"$workload"}'' "{{job_name}} failed")
            ];
          }
          {
            title = "CronJob last successful completion";
            type = "table";
            transformations = [
              {
                id = "filterFieldsByName";
                options.include.names = ["namespace" "cronjob" "Value"];
              }
            ];
            unit = "dateTimeAsIso";
            targets = [
              (target ''kube_cronjob_status_last_successful_time{job="kube-state-metrics",namespace=~"$namespace"} * 1000'' "{{namespace}} / {{cronjob}}")
            ];
            description = "Namespace-wide CronJobs, including those with no current pods. Missing completion remains Unknown.";
          }
        ]
        ++ (import ./_flux-panels.nix {inherit target;})
        ++ [
          {
            title = "Pod logs";
            type = "logs";
            datasource = loki;
            expr = ''{cluster=~".+",job!="kubernetes-events",namespace=~"$namespace",pod=~"$pod",node=~"$node"}'';
          }
          {
            title = "Kubernetes warning events";
            type = "logs";
            datasource = loki;
            expr = ''{cluster=~".+",job="kubernetes-events",namespace=~"$namespace"} | json | type="Warning"'';
          }
        ];
    };
  in {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "fleet-workloads";
        folder = "Fleet";
        options.path = pkgs.linkFarm "fleet-workloads-dashboards" [
          {
            name = "${workloads.uid}.json";
            path = pkgs.writeText "${workloads.uid}.json" (builtins.toJSON workloads);
          }
        ];
      }
    ];
  };
}
