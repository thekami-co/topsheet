#!/usr/bin/env bash
# Bump the public version (1.0.9 -> 1.1.0); leave Android versionCode to CI.
set -euo pipefail

CURRENT=$(awk '/^version:/ {print $2}' pubspec.yaml)
if [[ ! "$CURRENT" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.([0-9])(\+[0-9]+)?$ ]]; then
  echo 'Expected major.minor.patch in pubspec.yaml (patch 0–9).' >&2
  exit 1
fi
MAJOR=${BASH_REMATCH[1]}
MINOR=${BASH_REMATCH[2]}
PATCH=${BASH_REMATCH[3]}

if [ "$PATCH" -ge 9 ]; then
  MINOR=$((MINOR + 1))
  PATCH=0
else
  PATCH=$((PATCH + 1))
fi

NEW="$MAJOR.$MINOR.$PATCH"

sed -i.bak "s/^version: .*/version: $NEW/" pubspec.yaml
rm pubspec.yaml.bak
echo "Bumped: $CURRENT -> $NEW"
