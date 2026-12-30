# Read by: scripts/tf.sh global 10-account (run by a Databricks account admin)
databricks_account_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME: accounts.azuredatabricks.net > user menu
# azure_tenant_id = "<tenant ID>" # needed if you sign in as a guest or with a personal account
location = "francecentral"

# Recent accounts already have a metastore in each region: keep false in that case.
create_metastore = false

# Names used in the grants => Entra object ID (az ad group show --group <name> --query id -o tsv)
entra_groups = {
  "platform-admins" = "00000000-0000-0000-0000-000000000000" # CHANGE_ME
  "data-engineers"  = "00000000-0000-0000-0000-000000000000" # CHANGE_ME
  "data-analysts"   = "00000000-0000-0000-0000-000000000000" # CHANGE_ME
}

# From: scripts/tf.sh global 00-bootstrap output identities
infra_service_principals = {
  # dev = "<client ID of dev-infra>"
}
data_service_principals = {
  # dev = "<client ID of dev-data>"
}
