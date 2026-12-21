#!/usr/bin/env bash
# Benchmark del sustrato web: sirve web/ (puente y wllama reales) + la página
# de medida y la abre en Chromium. Como scripts/e2e_web.sh, con COOP/COEP
# para que wllama pueda usar hilos (crossOriginIsolated).
#   bash tool/benchmark/bench_web.sh <modelo.gguf> [runs] [n_predict] [penalización voraz] > res.json
set -euo pipefail
cd "$(dirname "$0")/../.."
MODELO="$(realpath "$1")"; RUNS="${2:-3}"; N="${3:-128}"; PEN="${4:-1.1}"
SITIO="$(mktemp -d)"
trap 'kill "${SERVIDOR:-0}" 2>/dev/null || true; rm -rf "$SITIO"' EXIT
cp -r web/. "$SITIO/"
cp tool/benchmark/web/bench.html tool/benchmark/web/bench.js "$SITIO/"
ln -s "$MODELO" "$SITIO/modelo-chat.gguf"
PUERTO="${BENCH_PUERTO:-8798}"
python3 - "$SITIO" "$PUERTO" >/dev/null 2>&1 <<'PY' &
import functools, http.server, sys
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        super().end_headers()
http.server.ThreadingHTTPServer(('127.0.0.1', int(sys.argv[2])),
    functools.partial(H, directory=sys.argv[1])).serve_forever()
PY
SERVIDOR=$!
sleep 1
node tool/benchmark/bench_web.cjs "http://localhost:$PUERTO/bench.html?runs=$RUNS&n=$N&pen=$PEN" 1800 \
  | python3 -c "import json,sys,os; r=json.load(sys.stdin); r['modelo']=os.path.basename('$MODELO'); print(json.dumps([r], indent=1))"
