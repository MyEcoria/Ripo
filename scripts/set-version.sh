#!/usr/bin/env bash
# Écrit la même version dans le backend, le site et l'app.
# Usage : scripts/set-version.sh X.Y.Z [numéro de build de l'app]
#   backend/Cargo.toml et Cargo.lock, frontend/package.json et package-lock.json, mobile/pubspec.yaml.
set -euo pipefail

version=${1:?Usage : set-version.sh X.Y.Z [build]}
build=${2:-1}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version invalide : $version" >&2; exit 1; }
[[ $build =~ ^[0-9]+$ ]] || { echo "Numéro de build invalide : $build" >&2; exit 1; }
root=${RIPO_ROOT:-$(git rev-parse --show-toplevel)}

sed -i "0,/^version = \".*\"/s//version = \"$version\"/" "$root/backend/Cargo.toml"
perl -0pi -e "s/(name = \"ripo-backend\"\nversion = \")[^\"]*/\${1}$version/" "$root/backend/Cargo.lock"
(cd "$root/frontend" && npm version "$version" --no-git-tag-version --allow-same-version >/dev/null)
sed -i "s/^version: .*/version: $version+$build/" "$root/mobile/pubspec.yaml"
echo "$version"
