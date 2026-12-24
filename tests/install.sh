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
  ansible-playbook -i "$name," -c community.docker.docker -u ansible "$tests/$1" "${@:2}" 2>&1 | tee "$log"
  if grep -Eiq 'deprecation ?warning' "$log"; then
    echo "$image: the run printed a deprecation warning" >&2
    exit 1
  fi
}

run_twice() {
  run_playbook test.yml "$@"
  run_playbook test.yml "$@"
  if ! grep -Eq "^$name .* changed=0 " "$log"; then
    echo "$image: the second run changed something" >&2
    exit 1
  fi
}

run_twice

run_playbook test.yml --tags configuration -e odoo_config=/etc/odoo.conf
docker exec "$name" grep -q '^admin_passwd' /etc/odoo.conf

run_twice --tags package -e '{"odoo_directories": ["/srv/odoo/custom/log", "/opt/odoo/"]}'
directories=$(docker exec "$name" stat -c '%U:%G %a' /srv/odoo/custom/log /opt/odoo)
if [[ $directories != $'odoo:odoo 750\nodoo:odoo 750' ]]; then
  echo "$image: the custom directories have the wrong owner or mode" >&2
  exit 1
fi

run_playbook refuse.yml -e odoo_part=configuration -e odoo_config=/srv/odoo/linked/odoo.conf
run_playbook refuse.yml -e odoo_part=configuration -e odoo_config=/etc/odoo/linked.conf
run_playbook refuse.yml \
  -e '{"odoo_part": "installation", "odoo_paths": 2, "odoo_directories": ["/srv/odoo/linked/log", "/srv/odoo/linked"]}'
echo "$image: passed"
