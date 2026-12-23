#!/usr/bin/env bash
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
#
# Regenera web/code_workspace.js, web/code_worker.js y web/code-licenses.txt a
# partir de tool/code_web/. Esos tres ficheros SE VERSIONAN (como web/wllama/ y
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
