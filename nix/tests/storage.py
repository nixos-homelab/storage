kubectl = "k3s kubectl"

node.start()
node.wait_for_unit("k3s.service")
node.wait_until_succeeds(f"{kubectl} wait node node --for=condition=Ready --timeout=10s", timeout=600)
