#!/usr/bin/env bash
# Rebuilds web/pollar.min.js (the optional sign-in) from the pinned @pollar/core release, in a temporary folder.
# The package is Apache-2.0: its LICENSE and NOTICE are copied next to the bundle. Needs node and npm, and network.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="0.12.0"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
(cd "$tmp" && npm init -y >/dev/null 2>&1 && npm install --silent "@pollar/core@$VERSION" esbuild >/dev/null)
"$tmp/node_modules/.bin/esbuild" --bundle --format=iife --global-name=Pollar --platform=browser --minify \
  "$tmp/node_modules/@pollar/core/dist/index.mjs" --outfile=web/pollar.min.js --log-level=warning
cat "$tmp/node_modules/@pollar/core/LICENSE" > web/pollar.LICENSE.txt
printf '\n\n----- NOTICE -----\n' >> web/pollar.LICENSE.txt
cat "$tmp/node_modules/@pollar/core/NOTICE" >> web/pollar.LICENSE.txt
echo "web/pollar.min.js built from @pollar/core@$VERSION"
