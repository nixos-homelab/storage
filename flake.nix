{
  description = "NixOS Homelab Storage";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
    kube-generators.url = "github:farcaller/nix-kube-generators";
    setup-secrets = {
      url = "github:andsens/nixos-setup-secrets";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.docs.follows = "docs";
    };
    homelab-shared = {
      url = "github:nixos-homelab/shared";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.import-tree.follows = "import-tree";
      inputs.docs.follows = "docs";
    };
    homelab-monitoring = {
      url = "github:nixos-homelab/monitoring";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-storage.follows = "";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
    };
    docs = {
      url = "github:andsens/nix-docs";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
  };
  outputs =
    {
      systems,
      flake-parts,
      nixpkgs,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } (
      {
        config,
        self,
        inputs,
        lib,
        ...
      }:
      let
        features = lib.attrValues config.homelab.features;
      in
      {
        imports = [
          ./nix/features.nix
          (inputs.import-tree ./nix/modules)
        ];
        systems = import systems;
        perSystem =
          {
            config,
            pkgs,
            lib,
            ...
          }:
          let
            shared = [ inputs.homelab-shared.nixosModules.k3s ];
          in
          {
            # One lock node per homelab repo
            checks.flake-lock = inputs.homelab-shared.lib.checks.flakeLock {
              inherit pkgs;
              lockFile = ./flake.lock;
            };
            # The follows that flake-edit derives from the lock
            checks.flake-follows = inputs.homelab-shared.lib.checks.flakeFollows {
              inherit pkgs;
              flake = ./flake.nix;
              lockFile = ./flake.lock;
            };
            # Dead Nix code. Pattern names stay: modules take { config, lib, pkgs, ... } whether they use them or not
            checks.deadnix = pkgs.runCommand "deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
              deadnix --fail --no-lambda-pattern-names ${self}
              touch $out
            '';
            checks.formatting = pkgs.runCommand "formatting" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
              find ${self} -name '*.nix' -exec nixfmt --check {} +
              touch $out
            '';
            # The PromQL of this flake's alert rules through promtool, with Grafana on to have them
            checks.promql = inputs.homelab-monitoring.lib.alerts.check {
              inherit pkgs;
              inputs = inputs // {
                homelab-storage = self;
              };
              modules = features ++ [
                ./nix/hosts/nfs-provisioner.nix
                ./nix/tests/config.nix
              ];
            };
            # Each workload feature evaluates with k3s and the host module of shared and the host file of its feature, and nothing else
            checks.alone = inputs.homelab-shared.lib.checks.alone {
              inherit pkgs;
              inputs = inputs // {
                homelab-storage = self;
              };
              features = lib.getAttrs [
                "local-path"
                "nfs-provisioner"
                "postgresql"
                "redis"
              ] self.nixosModules;
              hosts.nfs-provisioner = ./nix/hosts/nfs-provisioner.nix;
              readme = ./README.md;
            };
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              inputs = inputs // {
                homelab-storage = self;
              };
              modules = features ++ [
                inputs.homelab-monitoring.nixosModules.alloy
                ./nix/hosts/nfs-provisioner.nix
                ./nix/tests/config.nix
                {
                  # Evaluates the metrics parts of the modules, off with Alloy
                  homelab.alloy.enable = true;
                }
              ];
            };
            # The workloads of this flake with the contracts of homepage, Alloy, Grafana, Loki and Mimir and none of their
            # implementations; PostgreSQL and Redis are this flake's own
            checks.without-providers = inputs.homelab-monitoring.lib.providers.check {
              inherit pkgs;
              inputs = inputs // {
                homelab-storage = self;
              };
              modules = features ++ [
                ./nix/hosts/nfs-provisioner.nix
                ./nix/tests/config.nix
              ];
            };
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
              inputs = inputs // {
                homelab-storage = self;
              };
              modules = features ++ [
                ./nix/hosts/nfs-provisioner.nix
                ./nix/tests/config.nix
              ];
            };
            checks.dashboards = inputs.homelab-monitoring.lib.grafana.check {
              inherit pkgs;
              inputs = inputs // {
                homelab-storage = self;
              };
              modules = features ++ [
                ./nix/hosts/nfs-provisioner.nix
                ./nix/tests/config.nix
              ];
            };
            # The VM tests, under the NixOS test driver (needs KVM): `nix build .#nixosTests.<name>`. They stay out of the
            # checks, so a plain `nix flake check` takes minutes; CI runs both
            # nfs-provisioner and postgresql on one node on k3s' bundled network
            legacyPackages.nixosTests.storage = import ./nix/tests/storage.nix {
              inherit
                features
                inputs
                pkgs
                shared
                ;
            };
            # That the VM tests evaluate, without building or running them
            checks.nixos-tests = pkgs.writeText "nixos-tests" (
              lib.concatMapStringsSep "\n" (test: builtins.unsafeDiscardOutputDependency test.drvPath) (
                lib.attrValues config.legacyPackages.nixosTests
              )
            );
            packages = {
              options-docs = inputs.docs.lib.docs.options {
                inherit pkgs;
                modules = features;
                repoPath = toString self;
                repoLinkPrefix = "https://github.com/nixos-homelab/storage/blob/main";
                prefixGroups = {
                  local-path = [ "homelab.local-path" ];
                  nfs-provisioner = [ "homelab.nfs-provisioner" ];
                  postgresql = [ "homelab.postgresql" ];
                  redis = [ "homelab.redis" ];
                  storage-class = [ "homelab.storage-class" ];
                  smb = [ "homelab.smb" ];
                };
              };
              manual-docs = inputs.docs.lib.mkdocs.manual {
                inherit pkgs;
                rootDoc = ./README.md;
              };
            };
          };
      }
    );
}
