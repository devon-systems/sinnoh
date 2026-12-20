_: {
  flake.nixosModules.canalave = {
    services.loki = {
      enable = true;
      configuration = {
        auth_enabled = false;

        server = {
          http_listen_port = 3030;
          grpc_listen_port = 0;
        };

        common = {
          path_prefix = "/var/lib/loki";
          replication_factor = 1;
          ring.kvstore.store = "inmemory";
          storage.filesystem = {
            chunks_directory = "/var/lib/loki/chunks";
            rules_directory = "/var/lib/loki/rules";
          };
        };

        compactor = {
          working_directory = "/var/lib/loki/compactor";
          retention_enabled = true;
          delete_request_store = "filesystem";
        };

        limits_config = {
          retention_period = "30d";
          # Exact top-path queries aggregate more than the default 500 paths.
          max_query_series = 10000;
          ingestion_rate_mb = 2;
          ingestion_burst_size_mb = 4;
          per_stream_rate_limit = "1MB";
          per_stream_rate_limit_burst = "2MB";
          max_line_size = "256KB";
        };

        schema_config.configs = [
          {
            from = "2024-01-01";
            store = "tsdb";
            object_store = "filesystem";
            schema = "v13";
            index = {
              prefix = "index_";
              period = "24h";
            };
          }
        ];

        analytics.reporting_enabled = false;
      };
    };
  };
}
