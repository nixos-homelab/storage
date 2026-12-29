with subtest("storage: nfs-provisioner creates a volume with the configured mode and owner"):
    # The only published image, v4.0.2, ignored NFS_DEFAULT_MODE and made every volume 0777
    try:
        node.wait_until_succeeds(
            f"{kubectl} -n nfs-provisioner rollout status deploy/nfs-subdir-external-provisioner --timeout=10s",
            timeout=600,
        )
    except Exception:
        node.execute(
            f"{kubectl} -n nfs-provisioner describe pods >&2; "
            f"{kubectl} -n nfs-provisioner logs deploy/nfs-subdir-external-provisioner --all-containers >&2"
        )
        raise
    node.succeed(
        f"{kubectl} apply -f - <<'EOF'\n"
        "apiVersion: v1\nkind: PersistentVolumeClaim\n"
        "metadata: {name: mode-test, namespace: default}\n"
        "spec: {accessModes: [ReadWriteOnce], resources: {requests: {storage: 1Mi}}}\n"
        "EOF"
    )
    node.wait_until_succeeds(
        f"test \"$({kubectl} -n default get pvc mode-test -o jsonpath='{{.status.phase}}')\" = Bound", timeout=300
    )
    got = node.succeed("stat -c '%a %u:%g' /srv/nfs/default-mode-test").strip()
    assert got == "750 900:900", got
