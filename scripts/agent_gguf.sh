#!/usr/bin/env bash
set -euo pipefail
model="$(realpath "${1:?ruta al GGUF ChatML}")"
cd "$(dirname "$0")/.."
dart tool/agent_gguf.dart "$model"
