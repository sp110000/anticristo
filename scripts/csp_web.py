#!/usr/bin/env python3
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
#
# scripts/csp_web.py <build/web/index.html>
#
# Mete la Content-Security-Policy de Vierordt web en index.html (GitHub Pages
# no permite cabeceras). Los <script> en línea de index.html se autorizan por
# su hash SHA-256, calculado aquí sobre el HTML ya compilado: si cambias uno,
# no hay que tocar nada más.
#
# Qué permite y por qué:
#   script-src 'wasm-unsafe-eval'  WebAssembly (wllama, CanvasKit, sqlite3, OCR)
#   worker-src blob:               workers de wllama y tesseract
#   connect-src huggingface/hf.co  descarga de modelos del catálogo (Hugging
#                                  Face redirige a sus CDN *.hf.co)
#   connect-src historiasclinicas  manifiesto del catálogo (instalaciones viejas)
#   connect-src wikipedia…        búsquedas que la persona aprueba una a una
#                                  (lib/services/internet/busqueda_internet.dart)
# Nada más sale del navegador: el resto de la red queda bloqueada.

import base64
import hashlib
import re
import sys

ruta = sys.argv[1]
html = open(ruta, encoding='utf-8').read()

hashes = []
for m in re.finditer(r'<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>', html, re.S):
    h = base64.b64encode(hashlib.sha256(m.group(1).encode('utf-8')).digest())
    hashes.append(f"'sha256-{h.decode()}'")

csp = '; '.join([
    "default-src 'self'",
    "script-src 'self' 'wasm-unsafe-eval' " + ' '.join(hashes),
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self' data:",
    "connect-src 'self' data: blob: https://huggingface.co "
    "https://*.huggingface.co https://*.hf.co https://historiasclinicas.net "
    "https://es.wikipedia.org https://api.openalex.org https://api.stackexchange.com",
    "worker-src 'self' blob:",
    "media-src 'self' blob:",
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'none'",
])
meta = f'<meta http-equiv="Content-Security-Policy" content="{csp}">'
if 'Content-Security-Policy' in html:
    sys.exit('index.html ya tiene una CSP')
html = html.replace('<meta charset="UTF-8">', '<meta charset="UTF-8">\n  ' + meta, 1)
if meta not in html:
    sys.exit('no encontré <meta charset="UTF-8"> en index.html')
open(ruta, 'w', encoding='utf-8').write(html)
print(f'CSP con {len(hashes)} script(s) en línea autorizados por hash')
