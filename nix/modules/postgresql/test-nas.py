pg_secret = "k3s kubectl -n {} get secret {} -o jsonpath='{{.data.password}}' | base64 -d"


def postgres_password():
    return nas.succeed(pg_secret.format("postgresql", "postgres-password"))


def check_postgres_users(users, extra_databases, original):
    pg = "k3s kubectl -n postgresql"
    assert postgres_password() == original, "setup-secrets replaced a password"
    for user in users:
        # The consumer's copy in its own namespace
        theirs = pg_secret.format(user, "postgresql-password")
        nas.succeed(f"cmp <({pg_secret.format('postgresql', user + '-password')}) <({theirs})")
    # Available, not `rollout status`: the pods waited for the Secrets setup-secrets makes above, which on a slow host
    # comes after the Deployments' 10 minutes of progress deadline, and past that `rollout status` only fails
    available = "wait deploy/{} --for=condition=Available --timeout=10s"
    nas.wait_until_succeeds(f"{pg} {available.format('postgresql')}", timeout=600)
    for db in users + extra_databases:
        nas.wait_until_succeeds(f"{pg} wait job/create-{db}-db --for=condition=Complete --timeout=10s", timeout=600)

    # The apps log in with their copy of the password
    for user in users:
        try:
            nas.wait_until_succeeds(f"k3s kubectl -n {user} {available.format(user)}", timeout=900)
        except Exception:
            nas.execute(
                f"k3s kubectl -n {user} describe pods | tail -40 >&2;"
                f" k3s kubectl -n {user} logs deploy/{user} --all-containers --previous --tail=60 >&2;"
                f" k3s kubectl -n {user} logs deploy/{user} --all-containers --tail=60 >&2"
            )
            raise
