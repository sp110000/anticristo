#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
npm install --prefix "$tmp" --ignore-scripts --no-audit --no-fund --no-package-lock web-tree-sitter@0.24.7 tree-sitter-wasms@0.1.13
pkg="$tmp/node_modules"
mkdir -p web/gramaticas
cp "$pkg"/web-tree-sitter/tree-sitter.wasm web/gramaticas/
# El paquete CommonJS no expone Parser en todos los workers.
{
  echo '(function(module, exports) {'
  cat "$pkg"/web-tree-sitter/tree-sitter.js
  echo
  echo 'self.CodeParser = module.exports;'
  echo '})({exports:{}}, {});'
} > web/gramaticas/tree-sitter.js
node -e 'global.self=global;require("./web/gramaticas/tree-sitter.js"); if(typeof CodeParser.init!=="function") throw Error("Parser no disponible");'
cp "$pkg"/tree-sitter-wasms/out/tree-sitter-{javascript,typescript,tsx,python,json}.wasm web/gramaticas/
for mod in web-tree-sitter tree-sitter-wasms; do
  cp "$pkg/$mod"/LICENSE* "web/gramaticas/$mod-LICENSE.txt"
done
