# PostgreSQL's alert rules: the server down, and a database dump older than 26 hours (from kube-state-metrics, which
# knows when each backup CronJob last succeeded)
{ inputs, ... }:
{
  homelab.features.postgresql =
    {
      config,
      lib,
      ...
    }:
    let
      g = inputs.homelab-monitoring.lib.grafana;
      cfg = config.homelab.postgresql;
    in
    {
      config = {
        homelab.grafana.alerting.groups.postgresql.rules = lib.mkIf (cfg.enable && cfg.metrics.enable) (
          {
            down = g.alert {
              title = "PostgreSQL down";
              query = ''min(pg_up{namespace="postgresql"})'';
              below = 1;
              for = "5m";
              severity = "critical";
              summary = "postgres_exporter can't reach PostgreSQL: every service with a database is down with it";
              dashboardUid = "workload";
            };
          }
          // lib.optionalAttrs (lib.any (spec: spec.backup.enable) (lib.attrValues cfg.databases)) {
            # The dumps run daily by default; a CronJob that never succeeded has no series yet
            backup-old = g.alert {
              title = "PostgreSQL backup old";
              query = ''max by (cronjob) (time() - kube_cronjob_status_last_successful_time{namespace="postgresql", cronjob=~"backup-.+-db"})'';
              above = 26 * 3600;
              for = "15m";
              severity = "warning";
              summary = "{{ $labels.cronjob }} last succeeded {{ humanizeDuration $values.B.Value }} ago";
              dashboardUid = "workload";
            };
          }
        );
      };
    };
}
