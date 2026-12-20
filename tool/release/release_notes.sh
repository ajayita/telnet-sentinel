#!/usr/bin/env bash
# Prints the CHANGELOG.md section for one version, without its heading,
# for use as GitHub Release notes.
#
# Usage: tool/release/release_notes.sh 1.2.3
set -euo pipefail

version="${1:?usage: release_notes.sh X.Y.Z}"
awk -v v="$version" '
  index($0, "## [" v "]") == 1 { found = 1; next }
  found && /^## \[/ { exit }
  found { print }
' CHANGELOG.md | sed -e '/./,$!d'
