#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export ANSIBLE_DEPRECATION_WARNINGS=true

log=$(mktemp "${TMPDIR:-/tmp}/lint.XXXXXX")
trap 'rm -f "$log"' EXIT

shopt -s nullglob
playbooks=(tests/*.yml tests/*.yaml)

ansible-playbook -i tests/inventory --syntax-check "${playbooks[@]}" 2>&1 | tee "$log"
ansible-lint 2>&1 | tee -a "$log"

if grep -Ei 'deprecat(ion ?warning|ed\])' "$log"; then
  echo 'FAILED: a deprecation warning' >&2
  exit 1
fi
