# Read by: scripts/bootstrap.sh
project                    = "lakehouse"
location                   = "westeurope"
subscription_id            = "00000000-0000-0000-0000-000000000000" # CHANGE_ME: hosts the Terraform state
state_storage_account_name = "CHANGE_ME"                            # globally unique, e.g. stlakehousetfstate42

environments = {
  dev = {
    subscription_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME

    # Second run: paste the values shown by Azure DevOps when creating the service connections.
    # infra_credentials = { azure-devops = { issuer = "https://login.microsoftonline.com/<tenant>/v2.0", subject = "..." } }
    # data_credentials  = { azure-devops = { issuer = "https://login.microsoftonline.com/<tenant>/v2.0", subject = "..." } }
  }
  staging = {
    subscription_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME
  }
  prod = {
    subscription_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME: a dedicated subscription is recommended
  }
}

# People allowed to run Terraform by hand
state_admin_principal_ids = {
  # platform-team = "<Entra group object ID>"
}
