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

# Stops when a file still holds template values (comments are ignored)
check_placeholders() {
  local file hits=0
  for file in "$@"; do
    [[ -f "$file" ]] || die "missing file: ${file#"$ROOT"/}"
    if sed 's/#.*//' "$file" | grep -nE 'CHANGE_ME|__[A-Z_]+__|00000000-0000-0000-0000-000000000000' >&2; then
      echo "  ^ in ${file#"$ROOT"/}" >&2
      hits=1
    fi
  done
  [[ $hits -eq 0 ]] || die "replace the values above before running Terraform"
}
