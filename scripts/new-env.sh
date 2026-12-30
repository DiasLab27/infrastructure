#!/usr/bin/env bash
# Creates envs/<name> from envs/_template.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[[ $# -ge 3 ]] || die "usage: scripts/new-env.sh <project> <environment> <vnet-cidr> [--production]"
project="$1" environment="$2" cidr="$3" production=false
[[ "${4:-}" != --production ]] || production=true

[[ "$project" =~ ^[a-z][a-z0-9]{1,9}$ ]] || die "project: 2-10 lowercase letters or digits"
[[ "$environment" =~ ^[a-z][a-z0-9]{1,7}$ && "$environment" != global ]] || die "environment: 2-8 lowercase letters or digits"
[[ "$cidr" =~ ^[0-9]+(\.[0-9]+){3}/(1[6-9]|2[0-4])$ ]] || die "vnet-cidr: a block between /16 and /24, e.g. 10.20.0.0/20"

need terraform
target="$ROOT/envs/$environment"
[[ ! -e "$target" ]] || die "envs/$environment already exists"
mkdir "$target"
cp "$ROOT"/envs/_template/{backend.hcl,common.tfvars,platform.tfvars,workspace.tfvars} "$target"/

for file in "$target"/*; do
  content=$(<"$file")
  content=${content//__PROJECT__/$project}
  content=${content//__ENV__/$environment}
  content=${content//__VNET_CIDR__/$cidr}
  content=${content//__IS_PROD__/$production}
  printf '%s\n' "$content" >"$file"
done

terraform fmt "$target" >/dev/null

echo "envs/$environment created. Values left to fill in:"
grep -rnE 'CHANGE_ME|00000000-0000-0000-0000-000000000000' "$target" | sed "s|$ROOT/||"
echo "Then add \"$environment\" to envs/global/bootstrap.tfvars and run scripts/bootstrap.sh."
