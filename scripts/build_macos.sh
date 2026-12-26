#!/usr/bin/env bash
# Compila Intelligence para macOS (Apple Silicon) con su motor: llama.cpp con Metal y
# QuickJS. Hace falta un Mac con Xcode, CMake y el Flutter de CLAUDE.md.
#
#   bash scripts/build_macos.sh          → build/macos/vierordt-macos-arm64.zip
#
# Las librerías se compilan aparte y se copian en Contents/Frameworks: así no hace falta
# un podspec. La app queda firmada «ad hoc», sin cuenta de Apple: la primera vez hay que
# abrirla desde Ajustes del Sistema → Privacidad y seguridad.
# Pide macOS 13.3 o posterior (Info.plist): es para lo que se compila la GPU.
set -euo pipefail
cd "$(dirname "$0")/.."
opciones=(-DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0)
cmake -S packages/vierordt_llm/src -B build/motor "${opciones[@]}" \
  -DBUILD_SHARED_LIBS=OFF -DGGML_METAL_EMBED_LIBRARY=OFF -DGGML_METAL_MACOSX_VERSION_MIN=13.3 -DGGML_OPENMP=OFF -DGGML_BLAS=OFF
# ggml-metal-lib: los programas de la GPU ya compilados. Dentro de la librería irían en
# texto, y el primer arranque se pasaba 20 s compilándolos.
cmake --build build/motor --target vierordt_llm ggml-metal-lib -j "$(sysctl -n hw.ncpu)"
cmake -S packages/anticristo_js/src -B build/js "${opciones[@]}"
cmake --build build/js --target anticristo_js -j "$(sysctl -n hw.ncpu)"
[ "${1:-}" = solo-motor ] && exit 0

flutter build macos --release
app=$(ls -d build/macos/Build/Products/Release/*.app)
for l in build/motor/libvierordt_llm.dylib build/js/libanticristo_js.dylib; do
  cp "$l" "$app/Contents/Frameworks/"
  # Nada de rutas del equipo donde se compiló.
  install_name_tool -id "@rpath/$(basename "$l")" "$app/Contents/Frameworks/$(basename "$l")"
  codesign --force --sign - "$app/Contents/Frameworks/$(basename "$l")"
done
cp build/motor/bin/default.metallib "$app/Contents/Resources/"
codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" build/macos/vierordt-macos-arm64.zip
