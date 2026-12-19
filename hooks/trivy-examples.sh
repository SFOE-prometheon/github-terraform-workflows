#!/usr/bin/env bash
# trivy-examples: the quality gate of CI's security job.
#
# CI runs trivy config on the examples directory (which pulls in the root module through source = "../..") and fails
# on CRITICAL or HIGH findings. Unlike pre-commit-terraform's terraform_trivy, this always scans the whole directory,
# not only the directories of changed files.
#
# Optional arg: <examples dir> (default: examples, the examples_path input of terraform-module-test.yml).
set -uo pipefail

dir=${1:-examples}

if [ ! -d "$dir" ]; then
  echo "No $dir directory, nothing to scan."
  exit 0
fi

exec trivy config --quiet --severity CRITICAL,HIGH --exit-code 1 "$dir"
