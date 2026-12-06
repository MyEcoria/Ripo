#!/usr/bin/env bash
# Prochaine version X.Y.Z, d'après les commits depuis la dernière release vX.Y.Z (Conventional Commits) :
#   « type!: … » ou « BREAKING CHANGE » → majeure, « feat… » → mineure, sinon correctif.
# Usage : scripts/next-version.sh   (dans le dépôt, tags récupérés)
set -euo pipefail

last=$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null || echo v0.0.0)
IFS=. read -r major minor patch <<<"${last#v}"
if [ "$last" = v0.0.0 ]; then range=HEAD; else range="$last..HEAD"; fi
log=$(git log --format='%s%n%b' "$range")

if grep -qE '^[a-z]+(\([^)]*\))?!:|^BREAKING[ -]CHANGE' <<<"$log"; then
  echo "$((major + 1)).0.0"
elif grep -qE '^feat(\([^)]*\))?:' <<<"$log"; then
  echo "$major.$((minor + 1)).0"
else
  echo "$major.$minor.$((patch + 1))"
fi
