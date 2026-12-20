# Which provisioner is the default StorageClass, which the volume claims of the workloads get as they name none: one
# provisioner at most, each adding its name where it is on and its `defaultClass` is true
{
  homelab.features.storage-class-contract =
    { lib, config, ... }:
    let
      cfg = config.homelab.storage-class;
    in
    {
      options.homelab.storage-class = {
        defaultProvidedBy = lib.mkOption {
          description = "Modules whose StorageClass is the default on this host, each adding its name where it is on and its `defaultClass` is true";
          type = lib.types.listOf lib.types.str;
          default = [ ];
          internal = true;
        };
        default = lib.mkOption {
          description = "The module whose StorageClass is the default on this host, null where none is";
          type = lib.types.nullOr lib.types.str;
          default = lib.head (cfg.defaultProvidedBy ++ [ null ]);
          defaultText = lib.literalExpression "builtins.head (config.homelab.storage-class.defaultProvidedBy ++ [ null ])";
          readOnly = true;
        };
      };
      config.assertions = [
        {
          assertion = lib.length cfg.defaultProvidedBy <= 1;
          message = "${
            lib.concatMapStringsSep ", " (name: "homelab.${name}") cfg.defaultProvidedBy
          } are all the default StorageClass; set defaultClass = false on all but one.";
        }
      ];
    };
}
