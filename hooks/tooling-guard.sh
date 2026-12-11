#!/usr/bin/env bash
# shellcheck disable=SC2001 # sed is clearer than parameter expansion for indenting multi-line output
# tooling-guard: fails when the local tooling differs from what the module's CI uses.
#
# Checks, from the root of a module repository:
#   1. tofu, tflint, trivy and terraform-docs on PATH have the versions mise resolves for the repository
#      (mise.toml includes tooling/terraform-module.mise.toml of github-terraform-workflows).
#   2. Every hook repo in .pre-commit-config.yaml is pinned to a 40-character commit SHA.
#   3. All references to github-terraform-workflows (workflow uses:, mise include, pre-commit rev) name one commit.
#      Same rule as the "Check github-terraform-workflows references" step in terraform-module-test.yml; keep both in sync.
#
# Must work with bash 3.2 (macOS).
set -uo pipefail

errors=0
fail() {
  echo "ERROR: $*" >&2
  errors=$((errors + 1))
}

# --- 1. tool versions --------------------------------------------------------------------------------------------------
if ! command -v mise >/dev/null 2>&1; then
  fail "mise not found on PATH. Install it (https://mise.jdx.dev/getting-started.html), then run 'mise trust' and 'mise install' in this repository."
else
  version_of() {
    # first X.Y.Z in the tool's version output
    "$@" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1
  }
  tool_mismatch=0
  for pair in "tofu:opentofu" "tflint:tflint" "trivy:trivy" "terraform-docs:terraform-docs"; do
    bin=${pair%%:*}
    tool=${pair#*:}
    expected=$(mise current "$tool" 2>/dev/null | awk '{print $1}')
    expected=${expected#v}
    if [ -z "$expected" ]; then
      fail "mise resolves no version for $tool. Check that mise.toml includes tooling/terraform-module.mise.toml and run 'mise trust'."
      tool_mismatch=1
      continue
    fi
    if ! command -v "$bin" >/dev/null 2>&1; then
      fail "$bin not found on PATH (expected $expected from mise)."
      tool_mismatch=1
      continue
    fi
    case $bin in
      tofu) found=$(version_of tofu version) ;;
      *) found=$(version_of "$bin" --version) ;;
    esac
    if [ "$found" != "$expected" ]; then
      fail "$bin on PATH is ${found:-unknown} ($(command -v "$bin")), expected $expected from mise."
      tool_mismatch=1
    fi
  done
  if [ "$tool_mismatch" -ne 0 ]; then
    echo "Fix: run 'mise install' in this repository and make sure your shell or IDE uses mise's tools:" >&2
    echo "  - shell: eval \"\$(mise activate bash)\" (or zsh/fish) in your shell profile" >&2
    echo "  - IDE or GUI git clients: put mise's shims directory first on PATH (see 'mise activate --shims')" >&2
  fi
fi

# --- 2. hook revs are commit SHAs ---------------------------------------------------------------------------------------
config=.pre-commit-config.yaml
if [ -f "$config" ]; then
  bad_revs=$(awk '
    { sub(/\r$/, "") }  # CRLF checkouts (Windows/WSL)
    /^[[:space:]]*-?[[:space:]]*repo:/ {
      repo = $0; sub(/.*repo:[[:space:]]*/, "", repo); sub(/[[:space:]]+#.*/, "", repo); gsub(/["\047]/, "", repo)
      next
    }
    /^[[:space:]]*rev:/ && repo != "" && repo != "local" && repo != "meta" {
      rev = $0; sub(/.*rev:[[:space:]]*/, "", rev); sub(/[[:space:]#].*/, "", rev); gsub(/["\047]/, "", rev)
      if (rev !~ /^[0-9a-f]+$/ || length(rev) != 40) print repo " (rev: " rev ")"
      repo = ""
    }' "$config")
  if [ -n "$bad_revs" ]; then
    fail "hook repos in $config must be pinned to a 40-character commit SHA, with the tag as a comment (pre-commit autoupdate --freeze):"
    echo "$bad_revs" | sed 's/^/  /' >&2
  fi
fi

# --- 3. one commit of github-terraform-workflows -----------------------------------------------------------------------
refs=$(
  {
    for f in .github/workflows/*.yml .github/workflows/*.yaml; do
      [ -f "$f" ] && grep -HioE 'sfoe-prometheon/github-terraform-workflows/\.github/workflows/[^@[:space:]]+@[^[:space:]#"]+' "$f" | sed -E 's/^([^:]+):.*@/\1 (uses): /'
    done
    for f in mise.toml .mise.toml; do
      [ -f "$f" ] && grep -HioE 'github-terraform-workflows\.git//[^?"[:space:]]*\?ref=[^"&[:space:]]+' "$f" | sed -E 's/^([^:]+):.*\?ref=/\1 (include): /'
    done
    [ -f "$config" ] && awk '{ sub(/\r$/, "") } tolower($0) ~ /repo:[[:space:]]*["\047]?https:\/\/github\.com\/sfoe-prometheon\/github-terraform-workflows/ {f=1; next} f && /^[[:space:]]*rev:/ {sub(/.*rev:[[:space:]]*/, ""); sub(/[[:space:]#].*/, ""); gsub(/["\047]/, ""); print ".pre-commit-config.yaml (rev): " $0; f=0}' "$config"
  } || true
)
if [ "$(printf '%s\n' "$refs" | awk -F': ' 'NF > 1 {print $NF}' | sort -u | wc -l)" -gt 1 ]; then
  fail "this repository references github-terraform-workflows at more than one commit. Use the same commit SHA (and # vN comment) everywhere:"
  echo "$refs" | sed 's/^/  /' >&2
fi

exit $((errors > 0))
