#!/usr/bin/env bash
# Vista previa de Intelligence Code en Chromium: aislamiento, módulos y consola.
# Requisitos: dart, node y `playwright` con Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
dart run tool/vista_web_test.dart "$D"
node tool/vista_web_test.cjs "$D" "$PWD/web"
