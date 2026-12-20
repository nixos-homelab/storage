{ inputs, ... }:
{
  imports = [ inputs.homelab-storage.nixosModules.nfs-provisioner ];
  homelab.nfs-provisioner = {
    path = "/srv/nfs";
    defaultClass = false;
  };
}
