#!/usr/bin/env bash
# Tests de next-version.sh et set-version.sh dans un dépôt temporaire.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0

check() { # check <attendu> <obtenu> <cas>
  if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3 : attendu $1, obtenu $2"; fails=$((fails + 1)); fi
}
commit() { git -C "$tmp/repo" commit -q --allow-empty -m "$1"; }
next() { (cd "$tmp/repo" && "$here/next-version.sh"); }

git init -q "$tmp/repo"
git -C "$tmp/repo" config user.email t@t && git -C "$tmp/repo" config user.name t
commit "chore: départ"
check 0.0.1 "$(next)" "sans tag : correctif depuis 0.0.0"
git -C "$tmp/repo" tag v1.0.1
commit "fix(backend): correction"
check 1.0.2 "$(next)" "fix → correctif"
commit "feat(mobile): nouveauté"
check 1.1.0 "$(next)" "feat → mineure"
commit "refactor(api)!: nouvelle API"
check 2.0.0 "$(next)" "type! → majeure"
git -C "$tmp/repo" tag v2.0.0
commit $'chore: outillage\n\nBREAKING CHANGE: Node 22 requis'
check 3.0.0 "$(next)" "BREAKING CHANGE dans le corps → majeure"
git -C "$tmp/repo" tag v3.0.0
commit "docs: texte"
git -C "$tmp/repo" tag v1.0
check 3.0.1 "$(next)" "un tag vX.Y plus récent est ignoré"

# set-version.sh sur une copie minimale des trois manifestes.
r="$tmp/files"; mkdir -p "$r/backend" "$r/frontend" "$r/mobile"
printf '[package]\nname = "ripo-backend"\nversion = "0.1.0"\n\n[dependencies]\nserde = { version = "1" }\n' >"$r/backend/Cargo.toml"
printf '[[package]]\nname = "axum"\nversion = "0.8.0"\n\n[[package]]\nname = "ripo-backend"\nversion = "0.1.0"\n' >"$r/backend/Cargo.lock"
printf '{\n  "name": "f",\n  "version": "0.1.0"\n}\n' >"$r/frontend/package.json"
printf '{\n  "name": "f",\n  "version": "0.1.0",\n  "lockfileVersion": 3,\n  "packages": {\n    "": {\n      "name": "f",\n      "version": "0.1.0"\n    }\n  }\n}\n' >"$r/frontend/package-lock.json"
printf -- '---\nname: ripo_eleve\nversion: 1.0.0+1\n' >"$r/mobile/pubspec.yaml"
RIPO_ROOT="$r" "$here/set-version.sh" 1.2.3 42 >/dev/null
check 'version = "1.2.3"' "$(grep '^version' "$r/backend/Cargo.toml")" "Cargo.toml"
check 1 "$(grep -c 'version = "1"' "$r/backend/Cargo.toml")" "dépendances du Cargo.toml intactes"
check 'version = "1.2.3"' "$(grep -A1 'ripo-backend' "$r/backend/Cargo.lock" | tail -1)" "Cargo.lock"
check 'version = "0.8.0"' "$(grep -A1 '"axum"' "$r/backend/Cargo.lock" | tail -1)" "autres paquets du Cargo.lock intacts"
check 1.2.3 "$(node -p "require('$r/frontend/package.json').version")" "package.json"
check 1.2.3 "$(node -p "require('$r/frontend/package-lock.json').packages[''].version")" "package-lock.json"
check 'version: 1.2.3+42' "$(grep '^version' "$r/mobile/pubspec.yaml")" "pubspec.yaml"
if RIPO_ROOT="$r" "$here/set-version.sh" 1.2 >/dev/null 2>&1; then check refus accepté "version invalide refusée"; else check refus refus "version invalide refusée"; fi

[ "$fails" -eq 0 ] && echo "Tous les tests passent." || { echo "$fails échec(s)."; exit 1; }
