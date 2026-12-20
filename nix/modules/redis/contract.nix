# What modules write into Redis and read of it without running it: their database indices, and whether it runs on the
# host
{
  homelab.features.redis-contract =
    { lib, config, ... }:
    let
      cfg = config.homelab.redis;
    in
    {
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
          default = cfg.providedBy != [ ];
          defaultText = lib.literalExpression "config.homelab.redis.providedBy != [ ]";
          readOnly = true;
        };
        databases = lib.mkOption {
          description = "Redis databases, indexed by serviceName. Where Redis runs, the workload named after an enabled entry may connect to it";
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                enable = lib.mkOption {
                  description = "Whether the database is in use";
                  type = lib.types.bool;
                  default = true;
                };
                index = lib.mkOption {
                  description = "Index of the database. Enabled entries must not share one";
                  type = lib.types.ints.between 0 15;
                };
              };
            }
          );
          default = { };
        };
      };
    };
}
