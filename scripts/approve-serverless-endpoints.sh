#!/usr/bin/env bash
# Approves, on the data lake, the private endpoint requests created by this
# environment's Databricks network configuration. Other pending requests are listed, never approved.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[[ $# -eq 1 ]] || die "usage: scripts/approve-serverless-endpoints.sh <environment>"
need az
need jq

storage_id=$("$ROOT/scripts/tf.sh" "$1" 20-platform output -json data_lake | jq -r .storage_account_id)
expected=$("$ROOT/scripts/tf.sh" "$1" 30-workspace output -json serverless_endpoint_names | jq -c '[.[] | select(. != null and . != "")]')
[[ "$expected" != "[]" ]] || die "no serverless endpoint in the 30-workspace outputs: is serverless_private_connectivity enabled and applied?"

pending=$(az network private-endpoint-connection list --id "$storage_id" -o json |
  jq -c '[.[] | select(.properties.privateLinkServiceConnectionState.status == "Pending")
          | {id, endpoint: (.properties.privateEndpoint.id | split("/") | last)}]')

approved=0
while IFS=$'\t' read -r id endpoint known; do
  [[ -n "$id" ]] || continue
  if [[ $known == true ]]; then
    az network private-endpoint-connection approve --id "$id" --description "Databricks serverless ($1)" -o none
    echo "approved  $endpoint"
    approved=$((approved + 1))
  else
    echo "ignored   $endpoint (not created by this environment)"
  fi
done < <(jq -r --argjson expected "$expected" '.[] | [.id, .endpoint, (.endpoint as $e | $expected | index($e) != null)] | @tsv' <<<"$pending")

echo "$approved request(s) approved. Databricks shows them as ESTABLISHED after about 10 minutes."
