#!/usr/bin/env bash
# Creates the Terraform state storage and the deployment identities, then moves
# its own state there. Run it again after editing envs/global/bootstrap.tfvars.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

need terraform
need az
need jq

vars="$ROOT/envs/global/bootstrap.tfvars"
backend=$(backend_file "$ROOT/envs/global")
var_args=("-var-file=$vars")
stack_dir="$ROOT/stacks/00-bootstrap"
override="$stack_dir/bootstrap_override.tf"
local_state="$WORK_DIR/bootstrap.tfstate"
check_placeholders "$vars"
private_vars=$(local_file "$vars")
if [[ -f "$private_vars" ]]; then
  check_placeholders "$private_vars"
  var_args+=("-var-file=$private_vars")
fi
# With private settings, the location of the state is private too.
backend_name=backend.hcl
if [[ -f "$private_vars" || -f "$ROOT/envs/global/backend.local.hcl" ]]; then backend_name=backend.local.hcl; fi

write_backend() { # <outputs json> <file> <container>
  jq -r --arg container "$3" '.state_backend.value |
    "# Written by scripts/bootstrap.sh. Not secret: access is controlled by Entra ID.",
    "subscription_id      = \"\(.subscription_id)\"",
    "resource_group_name  = \"\(.resource_group_name)\"",
    "storage_account_name = \"\(.storage_account_name)\"",
    "container_name       = \"\($container)\"",
    "use_azuread_auth     = true"' <<<"$1" >"$2"
}

finish() { # <outputs json>
  local environment
  echo "==> Writing envs/*/$backend_name"
  write_backend "$1" "$ROOT/envs/global/$backend_name" global
  while read -r environment; do
    mkdir -p "$ROOT/envs/$environment"
    write_backend "$1" "$ROOT/envs/$environment/$backend_name" "$environment"
  done < <(jq -r '.environments.value[]' <<<"$1")
  echo
  echo "Client IDs of the deployment identities:"
  jq '.identities.value' <<<"$1"
  if [[ $backend_name == backend.hcl ]]; then echo "Commit envs/*/backend.hcl."; fi
}

# Already bootstrapped: ordinary plan and apply on the remote state
if [[ "$(hcl_value "$backend" storage_account_name)" != CHANGE_ME ]]; then
  "$ROOT/scripts/tf.sh" global 00-bootstrap plan
  read -r -p "Apply this plan? [yes/no] " answer
  [[ "$answer" == yes ]] || die "cancelled"
  "$ROOT/scripts/tf.sh" global 00-bootstrap apply
  finish "$("$ROOT/scripts/tf.sh" global 00-bootstrap output -json)"
  exit 0
fi

export TF_DATA_DIR="$WORK_DIR/global/00-bootstrap"
mkdir -p "$TF_DATA_DIR"
trap 'rm -f "$override"' EXIT
tf() { terraform -chdir="$stack_dir" "$@"; }

echo "==> Creating the state storage and identities (local state)"
cat >"$override" <<EOF
terraform {
  backend "local" {
    path = "$local_state"
  }
}
EOF
tf init -input=false -reconfigure
tf apply "${var_args[@]}"
outputs=$(tf output -json)

echo "==> Moving the state to Azure"
migration_backend="$WORK_DIR/backend.hcl"
write_backend "$outputs" "$migration_backend" global
rm -f "$override"

# The role assignment on the new account takes a few minutes to become effective.
migrated=false
for attempt in {1..10}; do
  if tf init -input=false -migrate-state -force-copy \
    -backend-config="$migration_backend" -backend-config="key=00-bootstrap.tfstate"; then
    migrated=true
    break
  fi
  echo "    waiting for the role assignment ($attempt/10)"
  sleep 30
done
[[ $migrated == true ]] || die "state not migrated. Nothing is lost: it is in $local_state. Run this script again."
rm -f "$migration_backend"

finish "$outputs"
echo "Once \"scripts/tf.sh global 00-bootstrap plan\" shows no change, delete $local_state."
