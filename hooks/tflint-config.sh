#!/usr/bin/env bash
# tflint-config: provides the tflint config CI uses as .tflint.hcl in the repository root.
#
# CI's lint job loads aws/.tflint.hcl from SFOE-prometheon/github-tflint-config (branch main). This hook downloads the
# same file when .tflint.hcl is missing or older than 24 hours. When the download fails, an existing file is kept and a
# warning is printed. .tflint.hcl must be listed in .gitignore.
#
# Optional args: <repo> <path> <ref> (defaults: SFOE-prometheon/github-tflint-config aws/.tflint.hcl main),
# matching the tflint_repo_name, tflint_repo_config_path and tflint_repo_ref inputs of terraform-module-test.yml.
set -uo pipefail

repo=${1:-SFOE-prometheon/github-tflint-config}
path=${2:-aws/.tflint.hcl}
ref=${3:-main}
target=.tflint.hcl
url="https://raw.githubusercontent.com/$repo/$ref/$path"

# fresh enough: nothing to do
if [ -f "$target" ] && [ -n "$(find "$target" -mmin -1440 2>/dev/null)" ]; then
  exit 0
fi

tmp=$(mktemp "${TMPDIR:-/tmp}/tflint-config.XXXXXX")
trap 'rm -f "$tmp"' EXIT

if curl -fsSL --max-time 20 -o "$tmp" "$url" && [ -s "$tmp" ]; then
  mv "$tmp" "$target"
  echo "Updated $target from $repo/$path@$ref"
  exit 0
fi

if [ -f "$target" ]; then
  echo "WARNING: could not download $url, keeping the existing $target (it may be outdated)." >&2
  exit 0
fi

echo "ERROR: could not download $url and there is no $target yet. tflint needs it to run with the rules CI uses." >&2
exit 1
