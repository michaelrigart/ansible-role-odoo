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
  ansible-playbook -i "$name," -c community.docker.docker -u ansible "$tests/test.yml" "$@" 2>&1 | tee "$log" || return
  if grep -Eiq 'deprecation ?warning' "$log"; then
    echo "$image: the run printed a deprecation warning" >&2
    exit 1
  fi
}

expect_refusal() {
  local task=$1 last_task linked
  shift
  if run_playbook "$@"; then
    echo "$image: '$task' followed a link of odoo" >&2
    exit 1
  fi
  last_task=$(grep 'TASK \[' "$log" | tail -n 1)
  if [[ $last_task != *" : $task]"* ]]; then
    echo "$image: the run did not stop at '$task'" >&2
    exit 1
  fi
  linked=$(docker exec "$name" find /opt/linked -printf '%u %m %p\n')
  if [[ $linked != 'root 755 /opt/linked' ]]; then
    echo "$image: '$task' changed what a link of odoo points to" >&2
    exit 1
  fi
}

run_playbook
run_playbook
if ! grep -Eq "^$name .* changed=0 " "$log"; then
  echo "$image: the second run changed something" >&2
  exit 1
fi

docker exec "$name" mkdir /opt/linked
docker exec -u odoo "$name" mkdir /srv/odoo/config
run_playbook --tags configuration -e odoo_config=/srv/odoo/config/odoo.conf
docker exec "$name" test -s /srv/odoo/config/odoo.conf

docker exec -u odoo "$name" rm -r /srv/odoo/config
docker exec -u odoo "$name" ln -s /opt/linked /srv/odoo/config
docker exec -u odoo "$name" ln -sfn /opt/linked /etc/odoo/odoo-server.conf
expect_refusal 'Copy the odoo-server config' --tags configuration
expect_refusal 'Copy the odoo-server config' --tags configuration -e odoo_config=/srv/odoo/config/odoo.conf
expect_refusal 'Create odoo directories' --tags package -e '{"odoo_directories": ["/srv/odoo/config/log"]}'
echo "$image: passed"
