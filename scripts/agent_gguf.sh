#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
model="$(realpath "${1:?ruta al GGUF ChatML}")"
site="$(mktemp -d)"
trap 'if [[ -n "${server:-}" ]]; then kill "$server" || true; fi; rm -rf "$site"' EXIT
cp -r web/. "$site/"
sed '/src="prueba.js"/d' tool/e2e_web/prueba.html > "$site/agent.html"
ln -s "$model" "$site/agent.gguf"
python3 -m http.server 8913 --bind 127.0.0.1 --directory "$site" >/dev/null &
server=$!
sleep 1
kill -0 "$server"
dart tool/agent_gguf.dart
