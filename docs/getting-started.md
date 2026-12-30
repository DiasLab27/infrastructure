# Getting started

This guide takes you from nothing to a working `dev` environment. You do not need to know Terraform. Allow about half a day the first time, mostly for access rights and waiting on Azure.

**Contents:** [Before you start](#before-you-start) · [1. Tools](#step-1-install-the-tools) · [2. Get the code](#step-2-get-the-code) · [3. IDs](#step-3-collect-your-ids) · [4. Groups](#step-4-create-the-user-groups) · [5. Bootstrap](#step-5-bootstrap) · [6. Databricks account](#step-6-register-the-groups-in-databricks) · [7. Platform](#step-7-build-the-azure-platform) · [8. Workspace](#step-8-configure-databricks) · [9. Check](#step-9-check-that-it-works) · [Next](#what-next) · [Delete](#delete-the-environment) · [Problems](#when-something-goes-wrong)

## Before you start

### Six words to know

| Word | Meaning |
|---|---|
| **Terraform** | A tool that reads files describing what you want, and creates it in the cloud |
| **Plan / apply** | `plan` shows what would change. `apply` makes the change. Always read the plan first |
| **State** | Terraform's record of what it created. Stored in Azure, never edited by hand |
| **Environment** | A full, separate copy of the platform: `dev` to experiment, `prod` for real use |
| **Stack** | One layer of the platform. There are four, deployed in order |
| **Unity Catalog** | The part of Databricks that decides who can read or change which data |

### Access you need

Ask your administrators if you are missing one.

- [ ] An Azure subscription where you have the **Owner** role
- [ ] The right to create groups in Microsoft Entra ID, or someone to create them for you
- [ ] The **account admin** role in Databricks. If nobody in your company has it, a Microsoft Entra Global Administrator must sign in once to <https://accounts.azuredatabricks.net> and grant it to you

### Cost

> **This costs money even when nobody uses it.** The NAT gateway, public IP and private endpoints run all day: expect very roughly 60 to 80 USD a month for `dev`, plus the clusters and queries you run. Check with the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/) for your region, and [delete the environment](#delete-the-environment) when you finish testing.

## Step 1: install the tools

The scripts need **bash**. On Windows, install [WSL](https://learn.microsoft.com/windows/wsl/install) and work inside its Ubuntu terminal.

| Tool | Install | Check |
|---|---|---|
| Git | <https://git-scm.com/downloads> | `git --version` |
| Terraform 1.9 or later | <https://developer.hashicorp.com/terraform/install> | `terraform version` |
| Azure CLI | <https://learn.microsoft.com/cli/azure/install-azure-cli> | `az version` |
| jq | `sudo apt install jq` or `brew install jq` | `jq --version` |

## Step 2: get the code

```bash
git clone https://github.com/DiasLab27/infrastructure.git
cd infrastructure
scripts/test.sh
```

> **This repository is public, your configuration should not be.** It will contain your subscription IDs, network ranges and email addresses. Before saving anything, create an empty **private** repository and send your copy there:
>
> ```bash
> git remote rename origin template
> git remote add origin https://github.com/<you>/<your-private-repository>.git
> git push -u origin main
> ```

Run every command of this guide from this folder. The last command checks the code without touching Azure. You should see ten lines starting with `ok`.

## Step 3: collect your IDs

Sign in and select your subscription:

```bash
az login
az account list --output table
az account set --subscription "<name or ID of your subscription>"
```

Write down these two values:

| Value | Where to find it |
|---|---|
| **Subscription ID** | `az account show --query id --output tsv` |
| **Databricks account ID** | <https://accounts.azuredatabricks.net>, click your user icon at the top right |

They identify your accounts but are not passwords.

## Step 4: create the user groups

Rights are given to groups, never to individuals. Create the three groups used by the template:

```bash
for group in platform-admins data-engineers data-analysts; do
  az ad group create --display-name "$group" --mail-nickname "$group" --query id --output tsv
done
```

Each line printed is a group ID, in the same order. Write them down, then add yourself to the administrators:

```bash
az ad group member add --group platform-admins \
  --member-id "$(az ad signed-in-user show --query id --output tsv)"
```

If groups with these names already exist in your company, choose other names and use them in `envs/global/account.tfvars` and `envs/*/workspace.tfvars`.

## Step 5: bootstrap

Terraform needs a place to store its state before it can build anything. This step creates it, along with the identities the CI will use later.

> **Is your copy of this repository public?** Put your IDs and email addresses in `.local` files, which Git ignores: see [Private values](documentation.md#private-values).

Open `envs/global/bootstrap.tfvars` and:

1. Set `subscription_id` to your subscription ID.
2. Set `state_storage_account_name` to a name nobody else in the world uses: 3 to 24 lowercase letters and digits, such as `stlakehousetf4821`.
3. In `environments`, keep only `dev` for now and set its `subscription_id`.

The result looks like this:

```hcl
project                    = "lakehouse"
location                   = "westeurope"
subscription_id            = "<your subscription ID>"
state_storage_account_name = "stlakehousetf4821"

environments = {
  dev = {
    subscription_id = "<your subscription ID>"
  }
}
```

Then run:

```bash
scripts/bootstrap.sh
```

Terraform lists what it will create and waits. Type `yes`. It then moves its state to Azure, which can take a few minutes: messages saying `waiting for the role assignment` are normal.

At the end it prints two client IDs, `dev-infra` and `dev-data`. **Write them down.** It has also filled in `envs/dev/backend.hcl` for you.

## Step 6: register the groups in Databricks

Open `envs/global/account.tfvars` and set:

- `databricks_account_id`: from step 3
- the three IDs in `entra_groups`: from step 4
- the two client IDs from step 5:

```hcl
infra_service_principals = {
  dev = "<client ID of dev-infra>"
}
data_service_principals = {
  dev = "<client ID of dev-data>"
}
```

Preview, read the result, then apply:

```bash
scripts/tf.sh global 10-account plan
scripts/tf.sh global 10-account apply
```

A first plan should end with `0 to change, 0 to destroy`.

## Step 7: build the Azure platform

Fill in two files:

| File | Set |
|---|---|
| `envs/dev/common.tfvars` | `cost_center` (any label), and `owner` if you like |
| `envs/dev/platform.tfvars` | `subscription_id`, `alert_emails`, and `monthly_budget` |

If the network range `10.10.0.0/20` is already used in your company, ask your network team for another one.

```bash
scripts/tf.sh dev 20-platform plan
scripts/tf.sh dev 20-platform apply
```

The workspace alone takes several minutes to create. In the Azure portal, you will then find a resource group named `rg-lakehouse-dev`.

## Step 8: configure Databricks

> **Will a CI pipeline manage this environment?** Then let the pipeline do this step from the start ([CI/CD](documentation.md#cicd)). Whoever creates the catalogs owns them, and the pipeline could not manage objects that belong to you. To simply try the platform, carry on.

In `envs/dev/workspace.tfvars`, set `databricks_account_id`, and `data_deployer_application_id` to the client ID of `dev-data`. Then:

```bash
scripts/tf.sh dev 30-workspace plan
scripts/tf.sh dev 30-workspace apply
```

Finally, allow Databricks serverless compute to reach your storage:

```bash
scripts/approve-serverless-endpoints.sh dev
```

It should report two approved requests. If it finds none, wait a few minutes and run it again.

## Step 9: check that it works

Get the address of your workspace and open it in a browser:

```bash
scripts/tf.sh dev 30-workspace output workspace_url
```

Wait about 10 minutes after the approval in step 8. Then open **SQL Editor**, select the `analytics` warehouse, and run:

```sql
SHOW SCHEMAS IN lakehouse_dev;

CREATE TABLE lakehouse_dev.bronze.hello AS SELECT 'it works' AS message;
SELECT * FROM lakehouse_dev.bronze.hello;
DROP TABLE lakehouse_dev.bronze.hello;
```

If you see `it works`, then the workspace, the storage, the network and the access rights all work together.

Save your configuration:

```bash
git switch -c configure-dev
git add envs
git commit -m "Configure dev"
git push -u origin configure-dev
```

These files contain no password, but push them only to your **private** repository (step 2).

## What next

**Change something.** The cycle is always the same: edit a file in `envs/`, `plan`, read, `apply`. For example, to add a schema, add this inside `schemas = { ... }` in `envs/dev/workspace.tfvars`, then plan and apply `30-workspace`:

```hcl
sandbox = {
  comment = "Free experiments"
  grants  = { "data-engineers" = ["USE_SCHEMA", "SELECT", "CREATE_TABLE"] }
}
```

**Add staging or production.** Their files already exist in `envs/`. Add the environment to `envs/global/bootstrap.tfvars`, run `scripts/bootstrap.sh` again, then repeat steps 6 to 9 with its name.

**Automate.** Follow [CI/CD](documentation.md#cicd) so that changes are reviewed and deployed by a pipeline.

**Deploy jobs and notebooks.** They do not belong in this repository. See [Working with the data team](documentation.md#working-with-the-data-team).

## Delete the environment

This erases the environment **and its data**. It is refused for production. Delete in reverse order:

```bash
scripts/tf.sh dev 30-workspace destroy
scripts/tf.sh dev 20-platform destroy
```

Type `yes` each time. The Key Vault stays recoverable for 90 days, and its name is reserved during that time. If you create the same environment again, Terraform recovers it.

## When something goes wrong

Read the first error message: the later ones are often consequences of it.

| Message or symptom | What to do |
|---|---|
| `replace the values above before running Terraform` | A listed file still contains `CHANGE_ME` or an ID made of zeros |
| `no saved plan` | Run `plan` before `apply` |
| `Protected resources would be deleted or replaced` | The change would destroy something important. Check your edit before anything else |
| `StorageAccountAlreadyTaken` | Someone uses this name: choose another `state_storage_account_name` |
| `AuthorizationFailed` | A role is missing: see [Access you need](#access-you-need) |
| `403` on an external location in step 8 | Azure is still activating the rights: wait 5 minutes, then plan and apply again |
| `403` on storage when running a query | The serverless access is not ready: check step 8 and wait 10 minutes |
| `Error acquiring the state lock` | Another run is in progress. If you are sure there is none: `scripts/tf.sh dev <stack> force-unlock <lock ID>` |
| Expired token or login error | Run `az login` again |
| `AADSTS70011` or `scope ... does not exist` in step 6 or 8 | You sign in as a guest or with a personal account: set `azure_tenant_id` in `envs/global/account.tfvars` and `envs/*/workspace.tfvars` (`az account show --query tenantId -o tsv`) |
