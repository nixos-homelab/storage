{ inputs, self, ... }:
{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.homelab.redis;
  databases = lib.filterAttrs (_serviceName: spec: spec.enable) cfg.databases;
  image = (inputs.homelab-shared.lib.images.pinned pkgs ./Dockerfile).redis;
in
{
  key = "${toString __curPos.file}#modules.nixos.redis";
  imports = [
    self.nixosModules.redis-contract
  ]
  ++ self.lib.importsApply [
    ./grafana.nix
    ./alerts.nix
    ./logs.nix
    ./metrics.nix
  ];
  options.homelab.redis = {
    enable = lib.mkEnableOption "Redis";
  };
  config = lib.mkIf cfg.enable {
    assertions = [
      (
        let
          overlaps = lib.filterAttrs (_index: names: lib.length names > 1) (
            lib.zipAttrs (lib.mapAttrsToList (name: spec: { ${toString spec.index} = name; }) databases)
          );
        in
        {
          assertion = overlaps == { };
          message = ''
            homelab.redis.databases has overlaps in db indices.
            ${lib.join "\n" (
              lib.mapAttrsToList (index: names: "The index ${index} is used by: ${lib.join ", " names}") overlaps
            )}
          '';
        }
      )
    ];
    homelab.redis.providedBy = [ "redis" ];
    homelab.cluster.images = [ image ];
    homelab.cluster.backup.volumes.redis.redis = [ "/dump.rdb" ];
    homelab.kubernetes.submodules.defaults = [
      {
        name = "workload";
        default =
          { name, ... }:
          lib.mkIf (databases ? ${name}) {
            submodule.args.allowEgress = [ "redis" ];
          };
      }
    ];
    homelab.kubernetes.submodules.instances.redis = {
      submodule = "workload";
      args = {
        dataPath = "/data";
        ports.redis = 6379;
        container = {
          image = image.ref;
          imagePullPolicy = "Never";
          livenessProbe.tcpSocket.port = "redis";
          readinessProbe.tcpSocket.port = "redis";
        };
      };
    };
  };
}
