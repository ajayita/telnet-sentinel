#!/usr/bin/env bash
# Checks that a release tag, pubspec.yaml, lib/src/version.dart and
# CHANGELOG.md all agree on the version.
#
# Usage: tool/release/check_version.sh v1.2.3
set -euo pipefail

tag="${1:?usage: check_version.sh vX.Y.Z}"
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: tag '$tag' is not of the form vX.Y.Z" >&2
  exit 1
fi
version="${tag#v}"

pubspec=$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml)
dart_const=$(sed -n "s/^const String packageVersion = '\(.*\)';/\1/p" lib/src/version.dart)

status=0
if [[ "$pubspec" != "$version" ]]; then
  echo "error: pubspec.yaml version is '$pubspec', tag is '$version'" >&2
  status=1
fi
if [[ "$dart_const" != "$version" ]]; then
  echo "error: lib/src/version.dart has '$dart_const', tag is '$version'" >&2
  status=1
fi
if ! grep -q "^## \[$version\]" CHANGELOG.md; then
  echo "error: CHANGELOG.md has no '## [$version]' section" >&2
  status=1
fi
[[ $status -eq 0 ]] && echo "ok: $tag matches pubspec.yaml, version.dart and CHANGELOG.md"
exit $status
