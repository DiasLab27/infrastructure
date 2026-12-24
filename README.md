# Azure Databricks infrastructure

A Terraform template that builds a secured Azure Databricks platform: network, storage, workspace, data governance, cost controls, monitoring and CI/CD. You describe your project in a few configuration files, and the same code builds every environment.

| I want to... | Read |
|---|---|
| Deploy it for the first time | [Getting started](docs/getting-started.md), step by step, no Terraform experience needed |
| Understand it, or change a setting | [Documentation](docs/documentation.md) |
| Learn the concepts (in French) | [Guide complet Azure Databricks](docs/Guide_Complet_Azure_Databricks_v2.pdf) |

> **Status:** the code passes validation, tests against simulated Azure and Databricks, linting and a security scan. It has not been applied to a real subscription yet, so start with `dev`.

> **Using it for real?** Work in a private copy: your configuration will contain subscription IDs, network ranges and email addresses. [Getting started](docs/getting-started.md#step-2-get-the-code) shows how.

## What it builds

```mermaid
flowchart LR
  users([Users]) --> ws
  subgraph azure [Your Azure subscription]
    subgraph vnet [Private network]
      clusters[Databricks clusters]
      pe[Private endpoints]
    end
    ws[Databricks workspace]
    lake[(Data lake<br/>bronze, silver, gold)]
    kv[Key Vault]
    logs[Logs, alerts, budget]
  end
  uc{{Unity Catalog<br/>who can read what}}
  ws --> clusters
  clusters --> pe
  pe --> lake
  pe --> kv
  ws --- uc
  uc --> lake
  ws --> logs
```

- **Closed by default.** Storage and Key Vault reject internet traffic, and clusters have no public IP.
- **No stored password.** Azure managed identities are used everywhere, including in the CI.
- **Separate environments.** Each one has its own network, storage, workspace and Terraform state.
- **Hard to break by accident.** Plans that would delete data are refused, and production is locked.

## Repository

```
├── docs/       guides and documentation
├── envs/       your configuration: the only files you normally edit
├── stacks/     the four layers, deployed in order
├── modules/    building blocks used by the stacks
├── scripts/    the commands you run
└── ci/         Azure DevOps pipeline
```

## Commands

```bash
scripts/test.sh                                  # check everything, no cloud access needed
scripts/new-env.sh <project> <env> <vnet-cidr>   # create an environment (add --production for prod)
scripts/bootstrap.sh                             # once: Terraform state and deployment identities
scripts/tf.sh <env> <stack> plan                 # preview
scripts/tf.sh <env> <stack> apply                # apply exactly what was previewed
```

## License

[MIT](LICENSE)
