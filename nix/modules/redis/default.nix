{ inputs, self, ... }:
{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.homelab.redis;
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
    assertions = with builtins; [
      (
        let
          overlaps = lib.filterAttrs (_idx: names: length names > 1) (
            lib.zipAttrs (lib.mapAttrsToList (name: value: { ${value} = name; }) cfg.databases)
          );
        in
        {
          assertion = length (attrNames overlaps) == 0;
          message = ''
            homelab.redis.databases has overlaps in db indices.
            ${lib.join "\n" (
              lib.mapAttrsToList (idx: names: "The index ${idx} is used by: ${lib.join ", " names}") overlaps
            )}
          '';
        }
      )
      (
        let
          nonInts = lib.filterAttrs (_name: idx: toString (lib.toIntBase10 idx) != idx) cfg.databases;
        in
        {
          assertion = length (attrNames nonInts) == 0;
          message = ''
            homelab.redis.databases contains non-integer strings as db indices.
            ${lib.join "\n" (
              lib.mapAttrsToList (name: idx: ''The index "${idx}" used by "${name}" is not valid.'') nonInts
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
          lib.mkIf (cfg.databases ? ${name}) {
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
