# shellcheck shell=bash
# Shared helpers. Sourced, not executed.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC2034 # used by the scripts that source this file
WORK_DIR="$ROOT/.work" # git-ignored: provider links and saved plans

die() { echo "error: $*" >&2; exit 1; }

need() { command -v "$1" >/dev/null || die "$1 is not installed"; }

# hcl_value <file> <key>: reads a top-level `key = value` line
hcl_value() {
  sed -nE "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*\"?([^\"#]*[^\"# ])\"?.*/\1/p" "$1" | head -n1
}

# local_file <file>: its git-ignored twin, for example platform.tfvars -> platform.local.tfvars
local_file() { echo "${1%.*}.local.${1##*.}"; }

# backend_file <environment directory>: the private file when it is filled in
backend_file() {
  if [[ -s "$1/backend.local.hcl" ]]; then echo "$1/backend.local.hcl"; else echo "$1/backend.hcl"; fi
}

# Prints a file without the top-level settings that its local twin replaces
not_overridden() {
  local twin
  twin=$(local_file "$1")
  [[ -f "$twin" ]] || twin=/dev/null
  awk 'FILENAME != base { if (match($0, /^[a-z_]+[ \t]*=/)) { split($0, k, /[ \t=]/); seen[k[1]] = 1 }; next }
    match($0, /^[a-z_]+[ \t]*=/) { split($0, k, /[ \t=]/); skip = (k[1] in seen) }
    { print skip ? "" : $0 }' base="$1" "$twin" "$1"
}

# Stops when a file still holds template values (comments are ignored)
check_placeholders() {
  local file hits=0
  for file in "$@"; do
    [[ -f "$file" ]] || die "missing file: ${file#"$ROOT"/}"
    if not_overridden "$file" | sed 's/#.*//' | grep -nE 'CHANGE_ME|__[A-Z_]+__|00000000-0000-0000-0000-000000000000' >&2; then
      echo "  ^ in ${file#"$ROOT"/}" >&2
      hits=1
    fi
  done
  [[ $hits -eq 0 ]] || die "replace the values above before running Terraform"
}
