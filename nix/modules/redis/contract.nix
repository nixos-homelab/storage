# What modules write into Redis and read of it without running it: their database indices, and whether it runs on the
# host
{ ... }:
{ lib, config, ... }:
{
  # https://github.com/hercules-ci/flake-parts/pull/251
  key = "${toString __curPos.file}#modules.nixos.redis-contract";
  options.homelab.redis = {
    providedBy = lib.mkOption {
      description = "Modules that run Redis on this host, each adding its name where it is on";
      type = lib.types.listOf lib.types.str;
      default = [ ];
      internal = true;
    };
    present = lib.mkOption {
      description = "Whether Redis runs on this host";
      type = lib.types.bool;
      default = config.homelab.redis.providedBy != [ ];
      defaultText = lib.literalExpression "config.homelab.redis.providedBy != [ ]";
      readOnly = true;
    };
    databases = lib.mkOption {
      description = "A map of symbolic names to redis db indices. Overlaps will cause an assertion failure. Where Redis runs, the workload named after an entry may connect to it";
      type = lib.types.attrsOf lib.types.str;
      default = { };
    };
  };
}
