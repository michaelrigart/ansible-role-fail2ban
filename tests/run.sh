#!/usr/bin/env bash
# Apply the role for real in a systemd container: tests/run.sh <image>
set -euo pipefail

image=${1:?usage: tests/run.sh <image>}
tests=$(cd "$(dirname "$0")" && pwd)
tag="fail2ban-test-${image//[^a-z0-9]/-}"
container=
log=$(mktemp)

cleanup() {
  if [[ -n $container ]]; then docker rm --force "$container" >/dev/null || true; fi
  rm -f "$log"
}
trap cleanup EXIT

fail() {
  echo "FAILED on $image: $*" >&2
  exit 1
}

play() {
  local status=0
  ansible-playbook --inventory "$container," --user root \
    --extra-vars ansible_connection=community.docker.docker "$tests/$1" "${@:2}" 2>&1 | tee "$log" || status=$?
  if grep --quiet 'DEPRECATION WARNING' "$log"; then fail "$1 uses deprecated syntax"; fi
  return "$status"
}

converge() {
  play "$1" || fail "$1"
  play "$1" || fail "second run of $1"
  grep --quiet 'changed=0 ' "$log" || fail "second run of $1 changed something"
}

if [[ $image == debian:13 ]]; then
  (cd "$tests/.." && ansible-lint --strict --offline --config-file /dev/null) || fail "the default lint rules found a problem"
fi

docker build --quiet --build-arg "BASE=$image" --tag "$tag" "$tests/container"
container=$(docker create --name "$tag-$$" --privileged --cgroupns=private "$tag")
container=${container:0:12}
docker start "$container"
for _ in {1..60}; do
  state=$(docker exec "$container" systemctl is-system-running 2>/dev/null || true)
  [[ $state == running || $state == degraded ]] && break
  sleep 1
done
[[ $state == running || $state == degraded ]] || fail "systemd did not start (state: ${state:-none})"
docker exec "$container" apt-get update -qq

converge test.yml
converge custom.yml

play custom.yml --tags configuration \
  --extra-vars '{"fail2ban_jails": [], "remove_fail2ban_jails": "postfix-sasl"}' || fail "an empty list of jails"
docker exec "$container" test ! -e /etc/fail2ban/jail.d/postfix-sasl.conf || fail "a single jail name was not removed"

if play custom.yml --tags package --extra-vars 'fail2ban_pkg_version="=0.0-none"'; then
  fail "a version that does not exist was accepted"
fi
grep --quiet '0\.0-none' "$log" || fail "the version was not requested"

play custom.yml --tags package --extra-vars fail2ban_pkg_state=absent || fail "removing the package"
docker exec "$container" test ! -e /usr/bin/fail2ban-client || fail "an empty version overruled the package state"

echo "PASSED on $image"
