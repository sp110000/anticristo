#!/usr/bin/env python3
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
"""Genera assets/seguridad/vulnerabilidades.json.gz a partir de OSV (osv.dev).

Va dentro de la app: la revisión de dependencias no necesita red. Hay que
repetirlo antes de cada versión:  python3 tool/paquete_cve.py

Entran los avisos de GitHub (GHSA, CC BY 4.0) y de PyPA (PYSEC, CC BY 4.0) de npm,
PyPI y Pub. Quedan fuera los retirados y los paquetes maliciosos (MAL-): son
cientos de miles y ya no están en los registros.
"""
import datetime, gzip, json, os, re, sys, tempfile, urllib.request, zipfile

ECOS = {'npm': 'npm', 'pip': 'PyPI', 'pub': 'Pub'}
SEV = {'LOW': 1, 'MODERATE': 2, 'MEDIUM': 2, 'HIGH': 3, 'CRITICAL': 4}
DESTINO = os.path.join(os.path.dirname(__file__), '..', 'assets', 'seguridad', 'vulnerabilidades.json.gz')


def nombre(eco, n):
    n = n.lower()
    return re.sub(r'[-_.]+', '-', n) if eco == 'pip' else n


def rangos(a):
    out = []
    for r in a.get('ranges', []):
        if r.get('type') == 'GIT':
            continue
        desde = None
        for e in r.get('events', []):
            if 'introduced' in e:
                desde = e['introduced']
            elif desde is not None and ('fixed' in e or 'last_affected' in e):
                out.append([desde, e.get('fixed'), e.get('last_affected')])
                desde = None
        if desde is not None:
            out.append([desde, None, None])
    if not out and len(a.get('versions', [])) <= 30:
        out = [[v, None, v] for v in a.get('versions', [])]
    return out


def leer(eco, ruta):
    avisos = {}
    with zipfile.ZipFile(ruta) as z:
        for i in z.namelist():
            if re.match(r'(GHSA|PYSEC)-.*\.json$', i):
                v = json.loads(z.read(i))
                if not v.get('withdrawn'):
                    avisos[v['id']] = v
    out = {}
    for v in avisos.values():
        alias = v.get('aliases', [])
        # El mismo fallo suele estar en las dos bases: gana GitHub, que da gravedad.
        if v['id'].startswith('PYSEC') and any(a in avisos for a in alias if a.startswith('GHSA')):
            continue
        db = v.get('database_specific', {})
        ident = next((a for a in alias if a.startswith('CVE-')), v['id'])
        resumen = re.sub(r'\s+', ' ', v.get('summary') or v.get('details', ''))[:110]
        juntos = {}
        for a in v.get('affected', []):
            p = a.get('package', {})
            if p.get('ecosystem') == ECOS[eco]:
                juntos.setdefault(nombre(eco, p['name']), []).extend(rangos(a))
        for n, rs in juntos.items():
            if rs:
                out.setdefault(n, []).append([ident, SEV.get(db.get('severity', ''), 2),
                    (db.get('cwe_ids') or [''])[0], resumen, rs])
    return {n: sorted(out[n], key=lambda x: x[0]) for n in sorted(out)}


def main():
    hoy = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%d')
    paquete = {'fecha': hoy, 'fuente': 'OSV (osv.dev): GitHub Advisory Database y PyPA, CC BY 4.0', 'ecosistemas': {}}
    for eco, osv in ECOS.items():
        with tempfile.NamedTemporaryFile(suffix='.zip') as f:
            url = f'https://osv-vulnerabilities.storage.googleapis.com/{osv}/all.zip'
            with urllib.request.urlopen(url) as r:
                while trozo := r.read(1 << 20):
                    f.write(trozo)
            f.flush()
            paquete['ecosistemas'][eco] = leer(eco, f.name)
        e = paquete['ecosistemas'][eco]
        print(f'{osv}: {len(e)} paquetes, {sum(map(len, e.values()))} avisos', file=sys.stderr)
        if eco != 'pub' and len(e) < 1000:
            sys.exit(f'{osv} trae muy pocos avisos: no se escribe nada')
    os.makedirs(os.path.dirname(DESTINO), exist_ok=True)
    datos = json.dumps(paquete, ensure_ascii=False, separators=(',', ':')).encode()
    with open(DESTINO, 'wb') as f:
        # Sin fecha en la cabecera: los mismos datos dan el mismo archivo.
        f.write(gzip.compress(datos, 9, mtime=0))
    print(f'{os.path.getsize(DESTINO)} bytes ({len(datos)} sin comprimir)', file=sys.stderr)


main()
