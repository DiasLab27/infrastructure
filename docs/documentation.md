# Documentation

Reference for the platform: how it is built, every setting, and how to operate it. For a first deployment, follow [Getting started](getting-started.md).

**Contents:** [Architecture](#architecture) · [Security](#security) · [Configuration](#configuration) · [Commands](#commands) · [CI/CD](#cicd) · [Working with the data team](#working-with-the-data-team) · [Operations](#operations) · [Changing the code](#changing-the-code) · [Not included](#not-included)

## Architecture

### Four layers

| Stack | Creates | Run by | How often |
|---|---|---|---|
| `00-bootstrap` | Terraform state storage, deployment identities | Subscription Owner | Once |
| `10-account` | Groups and service principals in the Databricks account, metastore if the region has none | Databricks account admin | Once per region |
| `20-platform` | Resource group, network, data lake, Key Vault, workspace, logs, budget, locks | CI | Per environment |
| `30-workspace` | Unity Catalog, access rights, cluster policies, SQL warehouses, serverless access | CI | Per environment |

```mermaid
flowchart LR
  A[00-bootstrap] --> B[10-account] --> C[20-platform] --> D[30-workspace]
  D -. outputs .-> E[Databricks bundles<br/>jobs, pipelines, notebooks]
```

Layers 3 and 4 are separate because Terraform can only configure a workspace that already exists. Each layer has its own state, so a change to access rights never risks touching the network.

### Modules

| Module | Role |
|---|---|
| `network` | Virtual network, two subnets for clusters, one for private endpoints, outbound access |
| `private_dns` | Makes storage, Key Vault and workspace names resolve to private addresses |
| `data_lake` | Storage account, containers, retention rules, access for Unity Catalog |
| `key_vault` | Vault for secrets |
| `databricks_workspace` | Premium workspace placed in the network |
| `monitoring` | Logs, deletion alerts, budget |
| `unity_catalog` | Catalogs, schemas, volumes and access rights |
| `workspace_config` | Workspace members, security settings, cluster policies, SQL warehouses |
| `serverless_connectivity` | Private access from serverless compute to the data lake |

### Names

Names come from `project` and `environment`. For `lakehouse` and `dev`:

| Resource | Name |
|---|---|
| Resource group | `rg-lakehouse-dev` |
| Resource group managed by Databricks (never edit it) | `rg-lakehouse-dev-dbx-managed` |
| Workspace | `dbw-lakehouse-dev` |
| Storage account | `stlakehousedev` + 4 characters |
| Key Vault | `kvlakehousedev` + 4 characters |

The 4 characters make the name unique worldwide. They never change, unless you set `unique_suffix`.

### Default network layout

For a range of `10.10.0.0/20`:

| Subnet | Range | Use |
|---|---|---|
| `snet-dbx-host` | `10.10.0.0/22` | Cluster nodes |
| `snet-dbx-container` | `10.10.4.0/22` | Spark containers on those nodes |
| `snet-private-endpoints` | `10.10.8.0/24` | Private endpoints |

A node uses one address in each cluster subnet, so this allows about 1,000 nodes. Azure does not let you change these ranges once the workspace exists.

## Security

| Topic | Choice |
|---|---|
| Storage | Internet traffic rejected, account keys disabled, encrypted twice |
| Key Vault | Internet traffic rejected, purge protection on |
| Clusters | No public IP. Outbound traffic through one fixed address or your firewall |
| Workspace | Public address with Microsoft Entra sign-in by default. Can be made fully private |
| Environments | Catalogs, credentials and storage locations are usable only from their own workspace |
| Legacy features | DBFS root, mounts and the Hive metastore are disabled |

### Identities

| Identity | Can do |
|---|---|
| `<env>-infra` | Runs Terraform. Contributor on the subscription. Can assign six specific roles and no others, so it cannot promote itself |
| `<env>-data` | Deploys jobs and pipelines. No Azure rights, only build rights in its catalogs |
| Access Connector `ac-…-lake` | Lets Unity Catalog read and write the data lake |
| Access Connector `ac-…-kv` | Lets Unity Catalog read secrets. No access to data |
| Entra groups | The only way people get access |

None of them has a password. The CI signs in through workload identity federation.

## Configuration

Everything is in `envs/<environment>/`:

| File | Content | Used by |
|---|---|---|
| `common.tfvars` | Project, environment, region, tags | `20-platform`, `30-workspace` |
| `platform.tfvars` | Azure settings | `20-platform` |
| `workspace.tfvars` | Databricks settings | `30-workspace` |
| `backend.hcl` | Location of the state, written by `bootstrap.sh` | All |

`envs/global/` holds the settings of the two shared stacks. `envs/_template/` is the model used by `new-env.sh`.

### Private values

If the repository is public, keep your IDs and email addresses out of it. Put them in a second file with `.local` in its name:

| Committed file | Private file, ignored by Git |
|---|---|
| `platform.tfvars` | `platform.local.tfvars` |
| `backend.hcl` | `backend.local.hcl` |

It works for every file of `envs/`. The scripts read the private file last, so its values win. A setting is replaced as a whole: to change `alert_emails`, copy the full `monitoring = { ... }` block.

- As soon as `envs/global/bootstrap.local.tfvars` exists, `bootstrap.sh` writes the location of the state in `backend.local.hcl`
- Git does not save these files, and `git clean -x` deletes them. Keep a copy in a safe place
- The CI does not see them. Provide them as secure files, or use a private repository

### common.tfvars

| Setting | Default | Meaning |
|---|---|---|
| `project` | required | 2 to 10 lowercase letters or digits. The same everywhere |
| `environment` | required | 2 to 8 lowercase letters or digits |
| `is_production` | required | `true` adds delete locks, forbids `destroy` and requires an alert address |
| `location` | required | Azure region, for example `westeurope` |
| `owner`, `cost_center` | required | Tags used to follow costs |
| `data_classification` | `internal` | `public`, `internal`, `confidential` or `restricted` |
| `extra_tags` | none | Your own tags |

### platform.tfvars

| Setting | Default | Meaning |
|---|---|---|
| `subscription_id` | required | Subscription of this environment |
| `unique_suffix` | calculated | 2 to 4 characters ending the storage and vault names |
| `network.address_space` | `10.10.0.0/20` | From `/16` to `/24`. Must not overlap with a connected network |
| `network.egress_mode` | `nat_gateway` | `firewall` sends outbound traffic to your firewall. Also set `firewall_private_ip` and `hub_virtual_network_id` |
| `existing_network` | none | Use a network supplied by another team |
| `existing_private_dns_zone_ids` | none | Use central DNS zones |
| `workspace.private_link_enabled` | `false` (`true` in prod) | Clusters reach Databricks privately |
| `workspace.public_network_access_enabled` | `true` | `false` makes the workspace reachable only from the private network. The CI agent must be there too |
| `workspace.browser_authentication_endpoint_enabled` | `false` | Private sign-in page. Only one per region |
| `workspace.compliance_security_profile_standards` | none | For example `["PCI_DSS"]`. Extra cost, and removing one recreates the workspace |
| `data_lake.containers` | bronze, silver, gold | `unity-catalog` is always added |
| `data_lake.replication_type` | `ZRS` | `LRS` is cheapest, `GZRS` survives the loss of a region |
| `data_lake.soft_delete_retention_days` | `14` | How long deleted files can be recovered |
| `data_lake.lifecycle_rules` | raw files | Moves or **deletes** old files. Never target Delta tables |
| `key_vault.integration` | `unity_catalog` | See [Secrets](#secrets) |
| `key_vault.secrets_officer_principal_ids` | none | Groups that manage secrets |
| `monitoring.alert_emails` | none | Required in production |
| `monitoring.monthly_budget` | none | Alerts at 80% spent and 100% forecast. It does not stop anything |
| `delete_locks_enabled` | same as `is_production` | Azure locks on storage, vault and workspace |

> The template deletes files under `bronze/raw/` after 365 days. Check this against your retention obligations.

### workspace.tfvars

| Setting | Default | Meaning |
|---|---|---|
| `databricks_account_id` | required for serverless | Your Databricks account |
| `metastore_id` | automatic | Only for older accounts, where workspaces are not attached to a metastore automatically |
| `serverless_private_connectivity.enabled` | `true` | Without it, serverless compute cannot read the data lake |
| `admin_groups`, `user_groups` | none | Who can open the workspace |
| `data_deployer_application_id` | none | Client ID of `<env>-data` |
| `catalogs` | none | Catalogs, schemas, volumes and access rights |
| `external_location_grants` | none | Direct access to files, by container |
| `secrets_schema`, `secret_reader_groups` | none | Where secrets appear, and who reads them |
| `cluster_policies` | see below | Limits and allowed groups |
| `sql_warehouses` | none | Size, scaling, auto-stop, allowed groups |
| `ip_access_list` | everyone | Allowed public addresses. Include yours and the CI's, or you lock yourself out |
| `system_schemas` | none | Audit and usage tables. Shared by all environments, so set it in one only |
| `bundle_variables` | none | Values passed to the data team |

Full types are in `modules/unity_catalog/variables.tf` and `modules/workspace_config/variables.tf`.

### Access rights

```hcl
catalogs = {
  lakehouse_dev = {
    grants = { "data-analysts" = ["USE_CATALOG"] }
    schemas = {
      gold = {
        managed_container = "gold"
        grants            = { "data-analysts" = ["USE_SCHEMA", "SELECT"] }
      }
    }
  }
}
```

To read a table, a group needs all three: `USE_CATALOG`, `USE_SCHEMA` and `SELECT`.

> **Terraform is the only source of rights** on these objects. A right granted by hand is removed at the next apply.

### Cluster policies

People who are not administrators can only create clusters through these policies.

| Policy | For | Limits |
|---|---|---|
| `personal` | One person | Single machine, stops after 15 idle minutes by default |
| `shared` | A team | 4 workers at most, same auto-stop |
| `jobs` | Scheduled jobs | 10 workers at most, cheaper spot machines |

All of them restrict machine types and add the cost tags. Change the limits with `cluster_policies`, or add your own with `extra_cluster_policies`.

### Secrets

| `key_vault.integration` | Use it when |
|---|---|
| `unity_catalog` | Default. Rights are given per schema, in Unity Catalog |
| `secret_scope` | You need `{{secrets/scope/key}}` in a Spark configuration. The vault then uses access policies, because Databricks scopes do not support Azure RBAC |
| `none` | Databricks must not read the vault |

The vault rejects internet traffic. To add a secret, work from the private network or list your address in `key_vault.allowed_ip_ranges`. Never write a secret in this repository.

## Commands

`scripts/tf.sh <environment> <stack> <command>`

| Command | Effect |
|---|---|
| `plan` | Shows and saves the changes. Refuses to delete protected resources |
| `apply` | Applies the saved plan, and nothing else |
| `drift` | Compares Azure and Databricks with the code. Exit code 2 means a difference |
| `output` | Shows addresses and IDs |
| `destroy` | Deletes the stack. Refused in production |
| anything else | Passed to Terraform: `state list`, `import`, `force-unlock`... |

| Script | Use |
|---|---|
| `test.sh` | Checks all the code and every environment, offline |
| `new-env.sh <project> <env> <cidr> [--production]` | Creates an environment |
| `bootstrap.sh` | Creates or updates the state storage and CI identities |
| `approve-serverless-endpoints.sh <env>` | Approves serverless access to storage |
| `export-bundle-vars.sh <env> <bundle folder>` | Passes values to a Databricks bundle |

## CI/CD

The pipeline is written for Azure DevOps, which can read a GitHub repository.

| When | What happens |
|---|---|
| Pull request | Checks, tests, security scan, then a plan of `dev` |
| Merge to `main` | `dev`, then `staging`, then `prod`. Each stack is planned, approved, then applied |
| Every weekday night | Fails if someone changed something by hand |

### Set it up

1. **Service connections.** In Azure DevOps, *Project settings > Service connections*, create one Azure Resource Manager connection per environment, named `infra-dev`, `infra-staging`, `infra-prod`. Choose *App registration or managed identity (manual)* and *Workload identity federation*, with the client ID of `<env>-infra`.
2. **Trust.** Azure DevOps displays an *issuer* and a *subject*. Copy them into `envs/global/bootstrap.tfvars`:

   ```hcl
   dev = {
     subscription_id   = "..."
     infra_credentials = { azure-devops = { issuer = "...", subject = "..." } }
   }
   ```

   Run `scripts/bootstrap.sh` again, then verify the connection in Azure DevOps.
3. **Databricks rights.** In the Databricks account console, give the **account admin** role to each `<env>-infra` service principal. Serverless connectivity requires it. To avoid this, set `serverless_private_connectivity = { enabled = false }` and `serverless = false` on every SQL warehouse.
4. **Approvals.** Create the Azure DevOps environments `infra-dev`, `infra-staging` and `infra-prod`. Add an approval on the last two.
5. **Pipeline.** Create it from `ci/azure-pipelines.infra.yml`. If you do not use all three environments, change the list under `parameters`.
6. **After the first deployment** of each environment, run `scripts/approve-serverless-endpoints.sh <env>`.

> A pull request runs with the rights of the `dev` identity. Restrict who can open one, and do not build pull requests from forks.

## Working with the data team

Jobs, pipelines and notebooks live in their own repository and are deployed with [Declarative Automation Bundles](https://learn.microsoft.com/azure/databricks/dev-tools/bundles/). To give a bundle the values it needs:

```bash
scripts/export-bundle-vars.sh dev ../my-bundle
```

This writes the values listed in `bundle_variables`, and prints the workspace address to put in the bundle. Each name must be declared as a variable in the bundle. Do not declare in a bundle a schema that Terraform already creates.

## Operations

**Recover a deleted file.** Restore it from the Azure portal within 14 days: storage account, container, *Show deleted blobs*. For a table, use Delta history: `RESTORE TABLE ... TO VERSION AS OF ...`.

**Recover a damaged state.** The state storage keeps earlier versions for 90 days. Restore the previous version of `<stack>.tfstate` in the container of the environment, then run `plan` before anything else.

**Delete a protected resource on purpose.** Read the plan carefully, then:

```bash
ALLOW_DESTRUCTIVE=true scripts/tf.sh dev 20-platform plan
ALLOW_DESTRUCTIVE=true scripts/tf.sh dev 20-platform apply
```

In production, first apply `delete_locks_enabled = false`.

**Follow costs.** Azure Cost Management groups by the `CostCenter` tag. In Databricks:

```sql
SELECT custom_tags['CostCenter'] AS cost_center, sku_name, SUM(usage_quantity) AS dbus
FROM system.billing.usage
WHERE usage_date >= current_date() - INTERVAL 30 DAYS
GROUP BY ALL ORDER BY dbus DESC;
```

**Update the providers.** Change the version in `versions.tf`, then run in each stack:

```bash
terraform -chdir=stacks/<stack> providers lock \
  -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64
```

Run `scripts/test.sh`, commit the `.terraform.lock.hcl` files, and deploy to `dev` first.

## Changing the code

1. Create a branch and make the change in `modules/` or `stacks/`.
2. Add or update a test in the `tests/` folder next to it. Tests use simulated providers and need no cloud access.
3. Run `scripts/test.sh`.
4. Open a pull request.

The outputs of `20-platform` are read by `30-workspace`: change both together. Security findings that were accepted are explained in `.trivyignore`.

## Not included

- **Customer-managed encryption keys.** Microsoft manages the keys.
- **Firewall on the workspace's internal storage.** DBFS is disabled instead.
- **Column masks and row filters.** They depend on tables, so they belong with the data code.
- **Disaster recovery in a second region.** `GZRS` copies the files, not the workspace.
- **A GitHub Actions workflow.** The scripts and identities are compatible, but the workflow is not written.
