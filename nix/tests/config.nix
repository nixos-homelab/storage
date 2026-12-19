# The storage modules as the checks set them up: nfs-provisioner on /srv/nfs, local-path beside it, postgresql with two
# databases of one consumer (the second with a hyphen in its name, the first backed up), redis
{
  homelab = {
    nfs-provisioner.path = "/srv/nfs";
    # Beside it, not the default
    local-path.defaultClass = false;
    postgresql = {
      # Two databases of one consumer, the second with a hyphen in its name
      databases = {
        myapp.backup.enable = true;
        myapp-log = {
          namespace = "myapp";
          username = "myapp";
        };
      };
    };
  };
}
