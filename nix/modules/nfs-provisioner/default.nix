{ config, inputs, ... }:
let
  inherit (config.homelab.features) storage-class-contract;
in
{
  homelab.features.nfs-provisioner =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.homelab.nfs-provisioner;
      hllib = inputs.homelab-shared.lib;
      kubelib = inputs.kube-generators.lib { inherit pkgs; };
      # The chart and the provisioner from the same commit of main: 4.0.18 has a broken helm chart, and the only published
      # image, v4.0.2, ignores the chart's NFS_DEFAULT_MODE, _UID and _GID (it creates every volume 0777)
      src = pkgs.fetchFromGitHub {
        repo = "nfs-subdir-external-provisioner";
        owner = "kubernetes-sigs";
        rev = "f4d56f8285ebab2a8f245a3983271e418c9f84e4";
        hash = "sha256-ATu6cw+Bckn585OMbE7HM6KoZah2MNU2J0g4xDxlbRw=";
      };
      provisioner = pkgs.buildGo126Module {
        pname = "nfs-subdir-external-provisioner";
        version = "4.0.18-unstable-${builtins.substring 0 7 src.rev}";
        inherit src;
        # Its vendor/ is stale against go.mod (upstream builds with -mod=mod)
        deleteVendor = true;
        vendorHash = "sha256-REoG9isT4P8RoPLcg59Z0t56m6PbOrb6cdo15SRgBCg=";
        subPackages = [ "cmd/nfs-subdir-external-provisioner" ];
        doCheck = false;
        env.CGO_ENABLED = 0;
        meta.mainProgram = "nfs-subdir-external-provisioner";
      };
      image = pkgs.dockerTools.buildImage {
        name = "cluster.local/nfs-subdir-external-provisioner";
        copyToRoot = [ provisioner ];
        config.Entrypoint = [ (lib.getExe provisioner) ];
      };
    in
    {
      imports = [
        inputs.homelab-shared.nixosModules.cluster
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        storage-class-contract
      ];
      options.homelab.nfs-provisioner = {
        enable = lib.mkEnableOption "the NFS volume provisioner" // {
          default = true;
        };
        server = lib.mkOption {
          description = "NFS server to use as persistent data store";
          type = lib.types.str;
          defaultText = "\${config.networking.hostName}.\${config.homelab.workloads.domain}";
          default = "${config.networking.hostName}.${config.homelab.workloads.domain}";
        };
        path = lib.mkOption {
          description = "Export on the NFS server to use as the root";
          type = lib.types.str;
        };
        pathPattern = lib.mkOption {
          description = "Naming scheme for volumes on the NFS server";
          type = lib.types.str;
          default = "\${.PVC.namespace}-\${.PVC.name}";
        };
        mountpointOwnership = {
          mode = lib.mkOption {
            description = "Filesystem mode to create the mountpoint with";
            type = lib.types.str;
            default = "750";
          };
          uid = lib.mkOption {
            description = "UID ownership of the mountpoint";
            type = lib.types.int;
            default = 0;
          };
          gid = lib.mkOption {
            description = "GID ownership of the mountpoint";
            type = lib.types.int;
            default = 0;
          };
        };
        defaultClass = lib.mkOption {
          description = ''
            Whether `nfs-client` is the default StorageClass, which the workloads' volume claims get, as they name none.
            Only one provisioner can be the default.
          '';
          type = lib.types.bool;
          default = true;
        };
        backupPaths = lib.mkOption {
          description = ''
            List of paths that should be backed up according to `config.homelab.cluster.backup.volumes`.
            The paths are constructed using `cfg.path` and `cfg.pathPattern`.
            Only `.PVC.namespace` and `.PVC.name` placeholders are replaced in the pattern.
          '';
          type = lib.types.listOf lib.types.path;
          default = lib.flatten (
            lib.mapAttrsToList (
              namespace: spec:
              lib.flatten (
                lib.mapAttrsToList (
                  pvName: paths:
                  map (
                    path:
                    lib.removeSuffix "/" "${cfg.path}/${
                      builtins.replaceStrings [ "\${.PVC.namespace}" "\${.PVC.name}" ] [ namespace pvName ]
                        cfg.pathPattern
                    }/${lib.removePrefix "/" path}"
                  ) paths
                ) spec
              )
            ) (config.homelab.cluster.backup.volumes)
          );
          defaultText = "";
        };
      };
      config = lib.mkIf cfg.enable {
        homelab.storage-class.defaultProvidedBy = lib.optional cfg.defaultClass "nfs-provisioner";
        homelab.cluster.images = [ image ];
        homelab.cluster.manifests = {
          # The namespace in the same manifest as the chart: k3s applies manifests in the order of their names and the next
          # pass only after 15 s, and `nfs-provisioner-helm` came before the `nfs-provisioner` with the namespace, which kept
          # every PVC waiting for the second pass
          nfs-provisioner.source =
            hllib.k8s.patchManifest { inherit pkgs; }
              (pkgs.runCommand "nfs-provisioner.yaml" {
                namespace = kubelib.toYAMLStreamFile [
                  {
                    apiVersion = "v1";
                    kind = "Namespace";
                    metadata.name = "nfs-provisioner";
                  }
                ];
                chart = kubelib.buildHelmChart {
                  name = "nfs-subdir-external-provisioner";
                  namespace = "nfs-provisioner";
                  chart = "${src}/charts/nfs-subdir-external-provisioner";
                  values = {
                    image = {
                      repository = image.buildArgs.name;
                      tag = image.imageTag;
                    };
                    # Main's go.mod has a client-go without the endpoints lock its provisioner library elects a leader with
                    # ("endpoints lock is removed, migrate to leases"). One replica, recreated, needs no leader
                    leaderElection.enabled = false;
                    nfs = {
                      server = cfg.server;
                      path = cfg.path;
                      defaultMode = ''"${cfg.mountpointOwnership.mode}"'';
                      defaultUid = ''"${builtins.toString cfg.mountpointOwnership.uid}"'';
                      defaultGid = ''"${builtins.toString cfg.mountpointOwnership.gid}"'';
                    };
                    storageClass = {
                      inherit (cfg) defaultClass;
                      reclaimPolicy = "Retain";
                      pathPattern = cfg.pathPattern;
                    };
                  };
                };
              } ''cat "$namespace" - "$chart" <<<--- >"$out"'')
              (
                kubelib.toYAMLStreamFile [
                  {
                    apiVersion = "apps/v1";
                    kind = "Deployment";
                    metadata.namespace = "nfs-provisioner";
                    metadata.name = "nfs-subdir-external-provisioner";
                    spec.template.metadata.labels."cluster.local/apiserver-egress" = "allow";
                  }
                ]
              );
        };
      };
    };
}
