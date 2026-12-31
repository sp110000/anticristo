#!/usr/bin/env bash
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
#
# Build web de LILI. **Usa esto en vez de `flutter build web` a secas.**
#
# El flag `--no-web-resources-cdn` NO es un detalle de optimización: sin él, el
# motor web de Flutter descarga CanvasKit —el renderizador— de
# `https://www.gstatic.com` en cada arranque en frío. Verificado en Chromium
# sobre el bundle de producción: si esa petición no llega (usuario sin conexión,
# o `Cross-Origin-Embedder-Policy: require-corp` bloqueando un subrecurso de otro
# origen sin cabecera CORP), la app **no llega a pintar nada**:
#
#   pageerror: TypeError: Failed to fetch dynamically imported module:
#     https://www.gstatic.com/flutter-canvaskit/<hash>/chromium/canvaskit.js
#
# El propio `flutter build` ya copia CanvasKit a `build/web/canvaskit/`; el flag
# solo le dice al runtime que use esa copia. Además contradice el diseño offline
# del proyecto pedir el renderizador a un CDN.
#
# (Las otras dos salidas de red del arranque se cerraron igual: la fuente Roboto
# se empaqueta —ver assets/fonts/LICENSE-Roboto.txt— y pdf.js se vendoriza en
# web/pdfjs/ —ver web/pdfjs/README.md—.)
#
# En desarrollo, `flutter run -d chrome` acepta el mismo flag:
#   flutter run -d chrome --no-web-resources-cdn
#
# Uso:
#   scripts/build_web.sh                 # build en build/web
#   scripts/build_web.sh --base-href /x/ # cualquier flag extra se pasa tal cual

set -euo pipefail

cd "$(dirname "$0")/.."

# Un modelo en web/models/model.gguf se publica con la app y se carga solo.
if [ -f web/models/model.gguf ]; then set -- --dart-define=LILI_MODELO_WEB=true "$@"; fi

# Empaquetar antes de generar el manifiesto offline de Flutter.
bash scripts/lenguajes_web.sh
echo "▸ flutter build web --release --no-web-resources-cdn $*"
flutter build web --release --no-web-resources-cdn "$@"

# Fuentes Noto de reserva (japonés, árabe, hindi, emojis…): el navegador solo baja
# el trozo que necesita, y de esta web, no de Google. La lista sale del propio
# build porque depende de la versión de Flutter.
echo "▸ fuentes para todos los alfabetos"
grep -oE '"[a-z0-9]+/v[0-9]+/[A-Za-z0-9_.-]+\.(woff2|ttf|otf)"' build/web/main.dart.js | tr -d '"' | sort -u \
  | sed 's#.*#url = "https://fonts.gstatic.com/s/&"\noutput = "build/web/fuentes/&"#' \
  | curl -fsS --parallel --parallel-max 16 --retry 3 --create-dirs --config -
sed 's/^Copyright .*/Copyright The Noto Project Authors (https:\/\/github.com\/notofonts)/' \
  assets/fonts/OFL-JetBrainsMono.txt > build/web/fuentes/OFL.txt

# Comprobación de assets: si falta alguno, el fallo en el navegador es oscuro
# (p. ej. un .wasm ausente hace que el servidor devuelva index.html y el
# navegador se queje del tipo MIME, no de que el fichero no esté).
faltan=0
for f in \
  build/web/boveda.js \
  build/web/code_workspace.js \
  build/web/code_worker.js \
  build/web/fuentes/notosansjp \
  build/web/code-licenses.txt \
  build/web/wllama_glue.js \
  build/web/wllama/esm/index.js \
  build/web/wllama/esm/wasm/wllama.wasm \
  build/web/wllama/compat/wllama.wasm \
  build/web/sqlite3.wasm \
  build/web/drift_worker.js \
  build/web/canvaskit/canvaskit.wasm \
  build/web/pdfjs/pdf.min.mjs \
  build/web/_headers \
  build/web/coi_sw.js \
  build/web/ocr_glue.js \
  build/web/tesseract/worker.min.js \
  build/web/tesseract/core/tesseract-core-simd-lstm.wasm.js \
  build/web/tesseract/lang/spa.traineddata.gz
do
  if [ ! -e "$f" ]; then
    echo "✗ FALTA: $f" >&2
    faltan=1
  fi
done

if [ "$faltan" -ne 0 ]; then
  echo "El build está incompleto: revisa los assets anteriores." >&2
  exit 1
fi

echo "✓ build/web listo y con todos los assets."
echo
echo "Para probarlo con las cabeceras COOP/COEP de producción, sirve build/web"
echo "con Cross-Origin-Opener-Policy: same-origin y"
echo "Cross-Origin-Embedder-Policy: require-corp (ver docs/18-despliegue-web.md)."
