# Redis's alert rule: the server down
{ inputs, ... }:
{
  homelab.features.redis =
    { config, lib, ... }:
    let
      g = inputs.homelab-monitoring.lib.grafana;
      cfg = config.homelab.redis;
    in
    {
      config = lib.mkIf (cfg.enable && cfg.metrics.enable) {
        homelab.grafana.alerting.groups.redis.rules.down = g.alert {
          title = "Redis down";
          query = ''min(redis_up{namespace="redis"})'';
          below = 1;
          for = "5m";
          severity = "warning";
          summary = "redis_exporter can't reach Redis";
          dashboardUid = "workload";
        };
      };
    };
}
