#!/usr/bin/env bash
# Offline checks: no Azure or Databricks access. Used locally and by the CI.
#   scripts/test.sh             format, validate and test everything
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need terraform

terraform -chdir="$ROOT" fmt -check -recursive

export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$WORK_DIR/plugin-cache}"
mkdir -p "$TF_PLUGIN_CACHE_DIR" "$WORK_DIR/test"

# Every command ends with `|| return 1`: `set -e` is inactive inside an `if`.
run_checks() {
  local dir="$1" env layer=platform tf=(terraform -chdir="$ROOT/$1")

  # Modules borrow the lock file of a stack using the same provider: same versions as in
  # production, and the shared plugin cache is only read when checks run in parallel.
  if [[ $dir == modules/* ]]; then
    local source=20-platform
    if grep -q databricks/databricks "$ROOT/$dir/versions.tf"; then source=30-workspace; fi
    cp "$ROOT/stacks/$source/.terraform.lock.hcl" "$ROOT/$dir/" || return 1
  fi

  "${tf[@]}" init -backend=false -input=false -no-color -lockfile=readonly || return 1
  "${tf[@]}" validate -no-color || return 1
  "${tf[@]}" test -no-color || return 1
  [[ -d "$ROOT/$dir/tests/environments" ]] || return 0

  [[ $dir != *30-workspace ]] || layer=workspace
  for env in "$ROOT"/envs/*/common.tfvars; do
    env=$(basename "$(dirname "$env")")
    [[ $env != _template ]] || continue
    echo "--- envs/$env"
    "${tf[@]}" test -no-color -test-directory=tests/environments \
      -var-file="$ROOT/envs/$env/common.tfvars" -var-file="$ROOT/envs/$env/$layer.tfvars" || return 1
  done
}

check() {
  local dir="$1" name="${1//\//-}"
  local log="$WORK_DIR/test/$name.log"
  export TF_DATA_DIR="$WORK_DIR/test/$name"
  if run_checks "$dir" >"$log" 2>&1; then
    echo "ok    $dir"
  else
    echo "FAIL  $dir"
    grep -v '^$' "$log" | tail -n 40
    return 1
  fi
}

# Filling the plugin cache in parallel is not safe: warm it with the two stacks
# that cover both providers, then run the rest side by side.
status=0
check stacks/20-platform || status=1
check stacks/30-workspace || status=1
pids=()
for dir in "$ROOT"/stacks/{00-bootstrap,10-account} "$ROOT"/modules/*; do
  [[ -d "$dir/tests" ]] || continue
  (check "${dir#"$ROOT"/}") &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
exit $status
