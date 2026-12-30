#!/usr/bin/env bash
# Runs one Terraform stack for one environment.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: scripts/tf.sh <environment> <stack> <command> [terraform arguments]

  environment   a directory of envs/ (dev, staging, prod...), or "global"
  stack         00-bootstrap | 10-account   (global)
                20-platform  | 30-workspace (an environment)
  command       init      initialise the providers and the remote state
                plan      save a plan and check it for destructive changes
                apply     apply the saved plan, and only that plan
                drift     exit code 2 when Azure/Databricks no longer match the code
                output    print the outputs
                destroy   delete everything (refused in production)
                <other>   passed to terraform (state, import, force-unlock...)

ALLOW_DESTRUCTIVE=true lets a plan delete or replace a protected resource.
USAGE
  exit "${1:-1}"
}

[[ "${1:-}" =~ ^(-h|--help)$ ]] && usage 0
[[ $# -ge 3 ]] || usage
environment="$1" stack="$2" command="$3"
shift 3

need terraform
env_dir="$ROOT/envs/$environment"
stack_dir="$ROOT/stacks/$stack"
[[ -d "$env_dir" && "$environment" != _* ]] || die "unknown environment: $environment"
[[ -d "$stack_dir" ]] || die "unknown stack: $stack"

case "$stack" in
  00-bootstrap) scope="global"; var_files=("$env_dir/bootstrap.tfvars") ;;
  10-account) scope="global"; var_files=("$env_dir/account.tfvars") ;;
  20-platform) scope="env"; var_files=("$env_dir/common.tfvars" "$env_dir/platform.tfvars") ;;
  30-workspace) scope="env"; var_files=("$env_dir/common.tfvars" "$env_dir/workspace.tfvars") ;;
  *) die "unknown stack: $stack" ;;
esac
if [[ $scope == global && $environment != global ]]; then die "$stack belongs to the \"global\" environment"; fi
if [[ $scope == env && $environment == global ]]; then die "$stack needs an environment, not \"global\""; fi

backend=$(backend_file "$env_dir")
check_placeholders "$backend" "${var_files[@]}"

# One working directory per environment and stack: dev can never reuse prod's backend.
export TF_DATA_DIR="$WORK_DIR/$environment/$stack"
plan_file="$TF_DATA_DIR/plan.tfplan"
mkdir -p "$TF_DATA_DIR"

var_args=()
for file in "${var_files[@]}"; do
  var_args+=("-var-file=$file")
  # Private values, read last: they replace the committed ones.
  private=$(local_file "$file")
  if [[ -f "$private" ]]; then
    check_placeholders "$private"
    var_args+=("-var-file=$private")
  fi
done

if [[ $stack == 30-workspace ]]; then
  TF_VAR_state_backend=$(printf '{"subscription_id":"%s","resource_group_name":"%s","storage_account_name":"%s","container_name":"%s"}' \
    "$(hcl_value "$backend" subscription_id)" "$(hcl_value "$backend" resource_group_name)" \
    "$(hcl_value "$backend" storage_account_name)" "$(hcl_value "$backend" container_name)")
  export TF_VAR_state_backend
fi

tf() { terraform -chdir="$stack_dir" "$@"; }

# Under CI the lock file is read-only: providers are exactly the reviewed ones.
init() {
  local args=(-input=false -backend-config="$backend" -backend-config="key=$stack.tfstate")
  [[ -z "${CI:-}${TF_BUILD:-}" ]] || args+=(-lockfile=readonly)
  tf init "${args[@]}" "$@"
}

ensure_init() { [[ -f "$TF_DATA_DIR/terraform.tfstate" ]] || init >&2; }

case "$command" in
  init) init "$@" ;;
  plan)
    ensure_init
    rm -f "$plan_file"
    tf plan -input=false "${var_args[@]}" -out="$plan_file" "$@"
    need jq
    tf show -json "$plan_file" | "$ROOT/scripts/check-plan.sh"
    ;;
  apply)
    [[ -f "$plan_file" ]] || die "no saved plan: run \"scripts/tf.sh $environment $stack plan\" first"
    ensure_init
    need jq
    tf show -json "$plan_file" | "$ROOT/scripts/check-plan.sh"
    tf apply -input=false "$@" "$plan_file"
    rm -f "$plan_file"
    ;;
  drift)
    ensure_init
    tf plan -input=false -lock=false -detailed-exitcode "${var_args[@]}" "$@"
    ;;
  destroy)
    [[ $scope == env ]] || die "global stacks are not destroyed by this script"
    [[ "$(hcl_value "$env_dir/common.tfvars" is_production)" == false ]] || die "$environment is a production environment: destroy refused"
    private="$env_dir/common.local.tfvars"
    if [[ -f "$private" && "$(hcl_value "$private" is_production)" == true ]]; then die "$environment is a production environment: destroy refused"; fi
    ensure_init
    tf destroy "${var_args[@]}" "$@"
    ;;
  output)
    ensure_init
    tf output "$@"
    ;;
  *)
    ensure_init
    if [[ $command == import ]]; then tf import "${var_args[@]}" "$@"; else tf "$command" "$@"; fi
    ;;
esac
