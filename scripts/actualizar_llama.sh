#!/usr/bin/env bash
# Trae una versión oficial de llama.cpp al repositorio.
#
#   bash scripts/actualizar_llama.sh            la última publicada
#   bash scripts/actualizar_llama.sh b13602     una concreta
#   LLAMA_ORIGEN=/ruta/llama.cpp bash scripts/actualizar_llama.sh b13602
#
# Copia solo lo que usan el motor y el conversor de modelos. No cambia ni una línea de
# lo que copia, así que el cambio que ves en git es exactamente el de llama.cpp.
# Después hay que compilar y probar: packages/vierordt_llm/README.md.
set -euo pipefail
cd "$(dirname "$0")/.."
destino=packages/vierordt_llm/src/llama.cpp
origen=${LLAMA_ORIGEN:-https://github.com/ggml-org/llama.cpp}
version=${1:-$(git ls-remote --tags --refs --sort=-v:refname "$origen" 'b[0-9]*' | head -1 | sed 's#.*/##')}
[[ $version =~ ^b[0-9]+$ ]] || { echo "Versión no válida: $version" >&2; exit 1; }
[ -z "$(git status --porcelain -- $destino)" ] || { echo "Hay cambios sin guardar en $destino" >&2; exit 1; }

partes=(CMakeLists.txt LICENSE AUTHORS licenses cmake include src ggml common vendor
        tools
        convert_hf_to_gguf.py conversion gguf-py models/templates)

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
git clone -q --depth 1 --branch "$version" "$origen" "$tmp/l"
commit=$(git -C "$tmp/l" rev-parse HEAD)
for p in "${partes[@]}"; do
  [ -e "$tmp/l/$p" ] || { echo "llama.cpp $version ya no trae $p: revisa este script" >&2; exit 1; }
done
mkdir "$tmp/n"
git -C "$tmp/l" archive HEAD "${partes[@]}" | tar -x -C "$tmp/n"
printf '%s\n%s\nhttps://github.com/ggml-org/llama.cpp\n' "$version" "$commit" > "$tmp/n/VERSION_ANTICRISTO"
rm -rf "$destino"  # la copia anterior sigue en git
mv "$tmp/n" "$destino"
git add -A -f -- "$destino"  # -f: nuestro .gitignore no debe dejar fuera nada
echo "llama.cpp $version ($commit)"
