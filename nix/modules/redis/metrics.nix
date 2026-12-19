# redis_exporter as a sidecar of Redis
{
  homelab.features.redis =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.homelab.redis;
      port = 9121;
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/redis-exporter";
        config.Entrypoint = [ (lib.getExe pkgs.prometheus-redis-exporter) ];
      };
    in
    {
      options.homelab.redis.metrics.enable = lib.mkOption {
        description = "Whether Alloy scrapes Redis's metrics, and runs its exporter sidecar.";
        type = lib.types.bool;
        default = config.homelab.alloy.present;
        defaultText = lib.literalExpression "config.homelab.alloy.present";
      };
      config = lib.mkIf (cfg.enable && cfg.metrics.enable) (
        lib.mkMerge [
          {
            homelab.alloy.monitors.redis = {
              podPort = port;
            };
          }
          (lib.mkIf config.homelab.alloy.present {
            homelab.cluster.images = [ image ];
            homelab.kubernetes.submodules.instances.redis.config.kubernetes.resources = {
              services.redis.spec.ports.metrics.port = port;
              deployments.redis.spec.template = {
                metadata.annotations."kubectl.kubernetes.io/default-container" = "redis";
                # Redis runs without a password, and the exporter's default address is localhost:6379
                spec.containers.metrics = {
                  image = "${image.buildArgs.name}:${image.imageTag}";
                  imagePullPolicy = "Never";
                  ports.metrics.containerPort = port;
                  livenessProbe.httpGet.port = "metrics";
                  readinessProbe.httpGet.port = "metrics";
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    readOnlyRootFilesystem = true;
                    capabilities.drop = [ "ALL" ];
                  };
                };
              };
            };
          })
        ]
      );
    };
}
