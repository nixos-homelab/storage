# What modules write into PostgreSQL and read of it without running it: their databases, the settings and extensions
# they need, the package it runs, and whether it runs on the host
{
  homelab.features.postgresql-contract =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.homelab.postgresql;
    in
    {
      options.homelab.postgresql = {
        providedBy = lib.mkOption {
          description = "Modules that run PostgreSQL on this host, each adding its name where it is on";
          type = lib.types.listOf lib.types.str;
          default = [ ];
          internal = true;
        };
        present = lib.mkOption {
          description = "Whether PostgreSQL runs on this host";
          type = lib.types.bool;
          default = cfg.providedBy != [ ];
          defaultText = lib.literalExpression "config.homelab.postgresql.providedBy != [ ]";
          readOnly = true;
        };
        databases = lib.mkOption {
          description = "Databases to create and backup, indexed by serviceName. Where PostgreSQL runs, the workload named after an enabled entry waits for its databases and may connect to PostgreSQL";
          type = lib.types.attrsOf (
            lib.types.submodule (
              { name, ... }@module:
              {
                options = {
                  enable = lib.mkOption {
                    description = "Whether PostgreSQL creates the database";
                    type = lib.types.bool;
                    default = true;
                  };
                  dbName = lib.mkOption {
                    description = "Name of the database";
                    type = lib.types.nullOr lib.types.str;
                    defaultText = "`<serviceName>`";
                    default = name;
                  };
                  username = lib.mkOption {
                    description = "Database username";
                    type = lib.types.nullOr lib.types.str;
                    defaultText = "`<dbName>`";
                    default = module.config.dbName;
                  };
                  namespace = lib.mkOption {
                    description = "Namespace of the consumer, which gets the password of `username` as the Secret `postgresql-password`. Databases in one namespace share their username";
                    type = lib.types.str;
                    defaultText = "`<serviceName>`";
                    default = name;
                  };
                  backup = {
                    enable = lib.mkEnableOption "backup of the database";
                  };
                  setupCommands = lib.mkOption {
                    description = "Commands to run as a superuser in the database right after it has been created";
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                  };
                };
              }
            )
          );
          default = { };
        };
        extraSettings = lib.mkOption {
          description = "Additional postgresql.conf settings";
          type = lib.types.lines;
          default = "";
        };
        image.package = lib.mkPackageOption pkgs "postgresql_18" { };
        image.extensions = lib.mkOption {
          description = "List of postgresql extensions to include in the image";
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
      };
    };
}
