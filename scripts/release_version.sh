#!/usr/bin/env bash
# Resolve the public version for a GitHub Actions build without editing files.
set -euo pipefail

version_pattern='(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.[0-9]'
baseline=$(awk '/^version:/ {print $2}' pubspec.yaml)
if [[ ! "$baseline" =~ ^$version_pattern$ ]]; then
  echo 'Expected a public version such as 1.0.2 in pubspec.yaml.' >&2
  exit 1
fi

# A rerun uses the version already assigned to this commit.
existing=$(git tag --points-at HEAD --list 'v*' |
  sed -nE "s/^v($version_pattern)$/\1/p" | sort -V | tail -n 1)
if [[ -n "$existing" ]]; then
  printf 'version=%s\npublish=false\n' "$existing"
  exit 0
fi

# Recognize older CI tags such as v1.0.1-97, without keeping their suffixes.
latest=$(git tag --list 'v*' |
  sed -nE "s/^v($version_pattern)(-[0-9]+)?$/\1/p" | sort -V | tail -n 1)
if [[ -z "$latest" || $(printf '%s\n' "$baseline" "$latest" | sort -V | tail -n 1) != "$latest" ]]; then
  next=$baseline
else
  IFS=. read -r major minor patch <<< "$latest"
  if (( patch == 9 )); then
    next="$major.$((minor + 1)).0"
  else
    next="$major.$minor.$((patch + 1))"
  fi
fi

printf 'version=%s\npublish=true\n' "$next"
