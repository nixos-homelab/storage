# The storage modules on one node with k3s' bundled network (no networking modules), as the manifests check configures
# them, under the NixOS test driver. The node serves the NFS export nfs-provisioner mounts, as the NAS does
{
  features,
  inputs,
  pkgs,
  shared,
}:
inputs.homelab-shared.lib.vm.suite {
  inherit pkgs;
  cases = [
    {
      name = "nfs-provisioner";
      files = [ ../modules/nfs-provisioner/test.py ];
    }
    {
      name = "local-path";
      files = [ ../modules/local-path/test.py ];
    }
    {
      name = "postgresql";
      files = [ ../modules/postgresql/test.py ];
    }
  ];
  name = "storage";
  nodes.node =
    { config, ... }:
    {
      imports =
        shared
        ++ features
        ++ [
          inputs.homelab-shared.lib.vm.bundled
          ./config.nix
        ];
      systemd.tmpfiles.rules = [ "d /srv/nfs 0750 900 900 -" ];
      # Samba is none of what the test checks
      homelab.smb.enable = false;
      # The pods run as the owner of the volumes nfs-provisioner makes, as on the NAS
      homelab.nfs-provisioner.mountpointOwnership = {
        uid = 900;
        gid = 900;
      };
      homelab.workloads.securityContext = {
        runAsUser = 900;
        runAsGroup = 900;
      };
      environment.systemPackages = [ config.setup-secrets.script ];
      # The consumer's namespace, which its own module would make
      homelab.cluster.manifests.myapp.content = inputs.homelab-shared.lib.k8s.createNamespace {
        namespace = "myapp";
      };
      # The node mounts its own export through the FQDN nfs-provisioner defaults to, which points at loopback
      networking.hosts."127.0.0.2" = [ "node.${config.homelab.workloads.domain}" ];
      services.nfs.server = {
        enable = true;
        exports = "/srv/nfs 127.0.0.0/8(rw,root_squash,anonuid=900,anongid=900)\n";
      };
    };
}
