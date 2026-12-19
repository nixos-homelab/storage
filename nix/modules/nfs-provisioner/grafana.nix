# The nfs-provisioner module's namespace in the `storage` area of the Home dashboard, whose CPU, memory and traffic
# graphs sum the containers by area
{
  homelab.features.nfs-provisioner =
    { config, lib, ... }:
    {
      config.homelab.grafana.home.areas.storage = {
        color = "#a0522d";
        namespaces = lib.mkIf config.homelab.nfs-provisioner.enable [ "nfs-provisioner" ];
      };
    };
}
