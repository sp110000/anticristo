#!/usr/bin/env bash
# Prueba de extremo a extremo del motor web (wllama) con modelos reales.
#
# Sirve `web/` (el mismo puente `wllama_glue.js` y el mismo wllama vendorizado
# que publica la app) junto con tool/e2e_web/, y en Chromium: carga un modelo
# de chat pequeño, hace tres preguntas y comprueba que las respuestas no se
# cortan ni arrastran texto de la anterior; después carga el modelo de
# búsqueda por significado y comprueba los vectores.
#
# Requisitos: python3, node y el paquete `playwright` con Chromium.
# Modelos: se descargan a $E2E_MODELOS (por defecto .e2e-modelos/) la primera vez.
#   E2E_SIN_EMBED=1  omite la parte de embeddings.
#   E2E_VISION=carpeta  prueba además la lectura de imágenes, con los dos
#     ficheros de PaddleOCR-VL (1,1 GB) que hay en esa carpeta.
#   E2E_SOLO_VISION=1  solo esa parte.
set -euo pipefail
cd "$(dirname "$0")/.."

MODELOS="${E2E_MODELOS:-.e2e-modelos}"
CHAT_URL="https://huggingface.co/bartowski/SmolLM2-135M-Instruct-GGUF/resolve/main/SmolLM2-135M-Instruct-Q8_0.gguf"
EMBED_URL="https://github.com/sp110000/intelligence/releases/download/modelos/multilingual-e5-small-q5_0.gguf"

mkdir -p "$MODELOS"
[ -s "$MODELOS/chat.gguf" ] || curl -fsSL --retry 3 -o "$MODELOS/chat.gguf" "$CHAT_URL"
if [ -z "${E2E_SIN_EMBED:-}" ]; then
  [ -s "$MODELOS/embed.gguf" ] || curl -fsSL --retry 3 -o "$MODELOS/embed.gguf" "$EMBED_URL"
fi

SITIO="$(mktemp -d)"
PERFIL=""
trap 'kill "${SERVIDOR:-0}" 2>/dev/null || true; rm -rf "$SITIO" ${PERFIL:+"$PERFIL"}' EXIT
cp -r web/. "$SITIO/"
cp tool/e2e_web/prueba.html tool/e2e_web/prueba.js tool/e2e_web/gramaticas.json "$SITIO/"
ln -s "$(realpath "$MODELOS/chat.gguf")" "$SITIO/modelo-chat.gguf"
[ -z "${E2E_SIN_EMBED:-}" ] && ln -s "$(realpath "$MODELOS/embed.gguf")" "$SITIO/modelo-embed.gguf"

PUERTO="${E2E_PUERTO:-8799}"
python3 -m http.server "$PUERTO" --directory "$SITIO" >/dev/null 2>&1 &
SERVIDOR=$!
sleep 1

Q=""
[ -n "${E2E_SIN_EMBED:-}" ] && Q="?sin-embed"
if [ -n "${E2E_VISION:-}" ]; then
  for f in "$E2E_VISION"/*.gguf; do ln -s "$(realpath "$f")" "$SITIO/$(basename "$f")"; done
  cp test/rag_eval/archivos/horario_trenes.png "$SITIO/"
  PERFIL="$(mktemp -d)"; export E2E_PERFIL="$PERFIL"
  Q="${Q:-?}&vision${E2E_SOLO_VISION:+&solo-vision}"
fi
node tool/e2e_web/correr.cjs "http://localhost:$PUERTO/prueba.html$Q" "${E2E_TIMEOUT:-900}"
