# nixos-homelab-storage

Databases and persistent storage on top of [nixos-homelab](https://github.com/nixos-homelab/shared):
the PostgreSQL and Redis instances that apps in the other repos keep
their data in, PersistentVolumes on an NFS export, and Samba file sharing
on the host.

For the full list of module options, see [the documentation](https://nixos-homelab.github.io/storage/), under Options.

## Setup

```nix
{
  inputs = {
    ...
    homelab-storage = {
      url = "github:nixos-homelab/storage";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ...
  };
}
```

A host sets what [the setup of shared](https://github.com/nixos-homelab/shared#setup)
names. A host that runs `nfs-provisioner` adds the export it creates volumes
in, here with a placeholder value:

```nix
{ inputs, ... }:
{
  imports = [ inputs.homelab-storage.nixosModules.nfs-provisioner ];
  homelab.nfs-provisioner.path = "/srv/nfs";
}
```

- `homelab.nfs-provisioner.path`: the export on the NFS server that volumes
  are created in.

A host that runs `local-path` too sets `defaultClass = false` on one of the
two, since only one provisioner is the default StorageClass.

Then a host imports the modules it runs:

```nix
{ inputs, ... }:
{
  imports = [ inputs.homelab-storage.nixosModules.postgresql ];
  config.homelab.postgresql.databases.myapp.backup.enable = true;
}
```

Importing a module turns its workload on; `homelab.<name>.enable = false` turns it off.

## Modules

- **postgresql**: a shared PostgreSQL instance with declarative database
  creation and backups. It imports `postgresql-contract`, creates the
  enabled databases, and lets the workload named after one wait for its
  databases and connect to PostgreSQL.
- **postgresql-contract**: the options other modules write and read
  without the module that runs PostgreSQL: `homelab.postgresql.databases`
  (each entry with `enable`, true by default), `extraSettings`,
  `image.package`, `image.extensions`, and the read-only
  `homelab.postgresql.present`.
- **redis**: a shared Redis instance with a database-index registry, to
  keep workloads from colliding on the same DB number. It imports
  `redis-contract` and lets the workload named after an entry connect to
  Redis.
- **redis-contract**: `homelab.redis.databases` (entries with `enable` and `index`) and the read-only
  `homelab.redis.present`, without the module that runs Redis.
- **local-path**: a PersistentVolume provisioner that makes volumes as
  directories on the node. It imports `storage-class-contract`.
- **nfs-provisioner**: a dynamic PersistentVolume provisioner backed by
  an NFS export. It imports `storage-class-contract`.
- **storage-class-contract**: which provisioner is the default
  StorageClass, without the modules that run them. Each provisioner that
  is on and has `defaultClass` set adds its name, `homelab.storage-class.default`
  reads it (null where there is none), and the evaluation fails where
  more than one does: set `defaultClass = false` on all but one.
- **smb**: Samba file sharing, with per-user passwords set up through
  `setup-secrets`.

## VM tests

`nix build -L --no-link .#nixosTests.storage` runs all three cases on one node.
For a focused run, build `.#testCases.storage.postgresql`,
`.#testCases.storage.nfs-provisioner` or `.#testCases.storage.local-path`.
Each boots the same fixture and runs only the selected module's `test.py`.
