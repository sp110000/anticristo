#!/usr/bin/env bash
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
#
# Regenera web/code_workspace.js, web/code_worker.js, web/code-licenses.txt y
# lib/services/code/suite_js.dart a partir de tool/code_web/. Esos ficheros SE VERSIONAN (como web/wllama/ y
# web/pdfjs/): así compilar la web no descarga nada de npm y también funcionan
# `flutter run -d chrome` y el build en debug.
#
# Ejecútalo solo si cambias tool/code_web/. Las versiones y sus hashes están en
# tool/code_web/package-lock.json (`npm ci` falla si algo no coincide). La CI
# comprueba que lo versionado corresponde a las fuentes.

set -euo pipefail
cd "$(dirname "$0")/../tool/code_web"

npm ci --no-audit --no-fund --ignore-scripts
node_modules/.bin/esbuild code_workspace.js code_worker.js \
  --bundle --platform=browser --external:fs --external:path \
  --define:process=undefined --outdir=../../web --minify --legal-comments=inline

for pkg in fflate quickjs-emscripten-core @jitl/quickjs-singlefile-cjs-release-sync; do
  echo "== $pkg"
  find "node_modules/$pkg" -maxdepth 1 -iname 'license*' | sort | xargs -r cat
done > ../../web/code-licenses.txt

# La MISMA suite para la VM nativa (packages/anticristo_js), como texto de Dart.
{
  echo '// GENERADO por scripts/vendor_code_web.sh desde tool/code_web/suite.js.'
  echo '// No lo edites a mano.'
  echo "const String suiteJs = r'''"
  sed 's/^export function suite/function suite/' suite.js
  echo "''';"
} > ../../lib/services/code/suite_js.dart
