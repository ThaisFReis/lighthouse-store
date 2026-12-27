#!/usr/bin/env bash
# Builds the web export and publishes it to the gh-pages branch of `origin` (GitHub Pages, testnet only).
# Run only with the human's go-ahead: it pushes to a public repository.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
"$GODOT" --headless --path game --export-release Web "$out/index.html"
cp web/chain.js web/config.json web/stellar-sdk.min.js web/pollar.min.js web/pollar.LICENSE.txt web/thruput.js web/thruput.LICENSE.txt web/login-done.html "$out/"
touch "$out/.nojekyll"
cd "$out"
git init -q -b gh-pages
git add -A
git -c user.name="${GIT_AUTHOR_NAME:-$(git -C - config user.name 2>/dev/null || echo publisher)}" -c user.email="${GIT_AUTHOR_EMAIL:-noreply@users.noreply.github.com}" commit -q -m "Publish web build"
git remote add origin "$(git -C "$OLDPWD" remote get-url origin)"
git push -f origin gh-pages
