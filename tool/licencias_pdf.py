#!/usr/bin/env python3
"""Junta las licencias del lector de PDF en assets/licencias/lili_pdf.txt.

Repetir al cambiar packages/lili_pdf/rust/Cargo.lock (necesita Rust):
    python3 -I tool/licencias_pdf.py
"""
import collections, glob, json, os, subprocess

raiz = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rust = os.path.join(raiz, 'packages/lili_pdf/rust')
m = json.loads(subprocess.check_output(
    ['cargo', 'metadata', '--format-version', '1', '--locked'], cwd=rust))
# Solo lo que se enlaza: fuera dependencias de compilación y de pruebas.
nodos = {n['id']: n for n in m['resolve']['nodes']}
usados, cola = set(), [m['resolve']['root']]
while cola:
    i = cola.pop()
    if i in usados:
        continue
    usados.add(i)
    cola += [d['pkg'] for d in nodos[i]['deps'] if any(k['kind'] is None for k in d['dep_kinds'])]
textos, sin = collections.defaultdict(list), []
for p in sorted(m['packages'], key=lambda p: p['name']):
    if p['id'] not in usados or p['id'] == m['resolve']['root']:
        continue
    d = os.path.dirname(p['manifest_path'])
    fs = sorted(f for g in ('LICENSE*', 'LICENCE*', 'COPYING*', 'NOTICE*', 'assets/LICENSE*')
                for f in glob.glob(os.path.join(d, g)) if os.path.isfile(f))
    # Con varias a elegir, la MIT; si no hay fichero MIT, todas las que traiga.
    mit = [f for f in fs if 'MIT' in os.path.basename(f).upper()]
    fs = (mit + [f for f in fs if 'FOXIT' in f]) if mit and 'MIT' in (p['license'] or '') and ' AND ' not in p['license'] else fs
    nombre = f"{p['name']} {p['version']} ({p['license']})"
    if not fs:
        sin.append(f"{nombre} {p['repository'] or ''}; {', '.join(p['authors'])}")
    for f in fs:
        textos[open(f, encoding='utf-8').read().strip()].append(nombre)
with open(os.path.join(raiz, 'assets/licencias/lili_pdf.txt'), 'w', encoding='utf-8') as o:
    o.write('Componentes del lector de PDF de LILI (packages/lili_pdf).\n')
    if sin:
        o.write('\nSin fichero de licencia en su paquete; se publican bajo la que se indica:\n')
        o.write(''.join(f'  {s}\n' for s in sin))
    for t, ns in textos.items():
        o.write(f"\n{'-' * 72}\n{chr(10).join(ns)}\n\n{t}\n")
print(len(usados) - 1, 'componentes;', len(textos), 'textos; sin fichero:', len(sin))
