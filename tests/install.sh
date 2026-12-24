#!/usr/bin/env bash
set -euo pipefail

image=${1:?usage: tests/install.sh <image>}
tests=$(cd "$(dirname "$0")" && pwd)
tag="odoo-role-test-${image//[^a-z0-9]/-}"
name="$tag-$$"
log=$(mktemp "${TMPDIR:-/tmp}/$name.XXXXXX")

cleanup() {
  docker rm --force "$name" > /dev/null 2>&1 || true
  rm -f "$log"
}
trap cleanup EXIT

docker build --quiet --build-arg "IMAGE=$image" --tag "$tag" "$tests"
docker run --detach --privileged --name "$name" "$tag"
for _ in $(seq 60); do
  state=$(docker exec "$name" systemctl is-system-running 2> /dev/null || true)
  [[ $state == running || $state == degraded ]] && break
  sleep 1
done

run_playbook() {
  ansible-playbook -i "$name," -c community.docker.docker -u ansible "$tests/test.yml" "$@" 2>&1 | tee "$log"
  if grep -Eiq 'deprecation ?warning' "$log"; then
    echo "$image: the run printed a deprecation warning" >&2
    exit 1
  fi
}

run_playbook
run_playbook
if ! grep -Eq "^$name .* changed=0 " "$log"; then
  echo "$image: the second run changed something" >&2
  exit 1
fi

docker exec "$name" mkdir -m 755 /opt/linked
docker exec -u odoo "$name" ln -sfn /opt/linked /etc/odoo/odoo-server.conf
run_playbook --tags configuration || true
if [[ -n $(docker exec "$name" ls -A /opt/linked) ]]; then
  echo "$image: root wrote the configuration where a link of odoo points" >&2
  exit 1
fi
echo "$image: passed"
