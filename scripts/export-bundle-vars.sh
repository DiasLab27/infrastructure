#!/usr/bin/env bash
# Hands the Terraform outputs to a Declarative Automation Bundle, through its
# .databricks/bundle/<target>/variable-overrides.json file.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[[ $# -ge 2 ]] || die "usage: scripts/export-bundle-vars.sh <environment> <bundle-directory> [bundle-target]"
environment="$1" bundle_dir="$2" target="${3:-$1}"
need jq
[[ -d "$bundle_dir" ]] || die "no such directory: $bundle_dir"

variables=$("$ROOT/scripts/tf.sh" "$environment" 30-workspace output -json bundle_variables)
url=$("$ROOT/scripts/tf.sh" "$environment" 30-workspace output -raw workspace_url)

out="$bundle_dir/.databricks/bundle/$target"
mkdir -p "$out"
jq . <<<"$variables" >"$out/variable-overrides.json"
echo "written: $out/variable-overrides.json"
echo "targets.$target.workspace.host must be: $url"
