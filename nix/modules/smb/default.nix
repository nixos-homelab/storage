{ inputs, ... }:
{
  homelab.features.smb =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.homelab.smb;
      users = lib.filterAttrs (_user: spec: spec.enable && spec.isNormalUser) config.users.users;
    in
    {
      options.homelab.smb = {
        enable = lib.mkEnableOption "default Samba filesharing configuration" // {
          default = true;
        };
      };
      imports = [ inputs.setup-secrets.nixosModules.default ];
      config = lib.mkIf cfg.enable {
        services.samba = {
          openFirewall = true;
          nmbd.enable = false;
          settings = {
            global = {
              "passwd program" = "";
              "passdb backend" = "tdbsam";

              "printing" = "bsd";
              "printcap name" = "/dev/null";
              "load printers" = "no";
              "disable spoolss" = "yes";

              "server min protocol" = "SMB3_11";
              "server smb encrypt" = "required";
              "client smb encrypt" = "required";
            };
          };
        };
        services.samba-wsdd = {
          enable = config.services.samba.enable;
          openFirewall = true;
        };
        setup-secrets = {
          sources = lib.mapAttrs' (user: _spec: {
            name = "SMB_PW_${user}";
            value = {
              description = "SMB Password for ${user}";
            };
          }) users;
          destinations = lib.mapAttrsToList (user: _spec: {
            logPrefix = "SMB Password for ${user}";
            requires = [ "SMB_PW_${user}" ];
            cmd = lib.getExe (
              pkgs.writeShellScriptBin "set-smbpw.sh" ''
                printf "%s\n%s\n" "$SMB_PW_${user}" "$SMB_PW_${user}" | smbpasswd -Las "${user}"
              ''
            );
          }) users;
        };
      };
    };
}
