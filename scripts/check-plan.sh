#!/usr/bin/env bash
# Reads `terraform show -json <plan>` on stdin. Fails if the plan deletes or
# replaces a resource that holds data or that everything else depends on.
set -euo pipefail

protected='[
  "azurerm_databricks_access_connector",
  "azurerm_databricks_workspace",
  "azurerm_key_vault",
  "azurerm_resource_group",
  "azurerm_storage_account",
  "azurerm_storage_container",
  "azurerm_subnet",
  "azurerm_user_assigned_identity",
  "azurerm_virtual_network",
  "databricks_catalog",
  "databricks_external_location",
  "databricks_group",
  "databricks_metastore",
  "databricks_metastore_assignment",
  "databricks_schema",
  "databricks_storage_credential",
  "databricks_volume"
]'

hits=$(jq -r --argjson protected "$protected" '
  .resource_changes[]?
  | select(.change.actions | index("delete"))
  | select(.type as $type | $protected | index($type))
  | "  \(.change.actions | join("+"))  \(.address)"')

[[ -n "$hits" ]] || exit 0

echo "Protected resources would be deleted or replaced:" >&2
echo "$hits" >&2
if [[ "${ALLOW_DESTRUCTIVE:-false}" == true ]]; then
  echo "Continuing: ALLOW_DESTRUCTIVE=true." >&2
  exit 0
fi
echo "Refused. If this is intended, run again with ALLOW_DESTRUCTIVE=true." >&2
exit 1
