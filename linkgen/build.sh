#!/usr/bin/env bash
# Bundle make-link.ts with Everybird's code and data into one file, make-link.mjs.
# Usage: ./build.sh /path/to/everybird-checkout
set -euo pipefail
EB="${1:?path to an everybird checkout}"
cd "$(dirname "$0")"
npx esbuild make-link.ts --bundle --platform=node --format=esm --target=node20 \
  --alias:@data="$EB/public/data" --alias:@="$EB/src" \
  --loader:.json=json --alias:papaparse="$PWD/node_modules/papaparse" --alias:fflate="$PWD/node_modules/fflate" --outfile=make-link.mjs --log-level=warning
echo "built make-link.mjs ($(du -h make-link.mjs | cut -f1)) from everybird $(git -C "$EB" rev-parse --short HEAD 2>/dev/null || echo '?')"
