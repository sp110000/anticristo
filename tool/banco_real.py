#!/usr/bin/env python3
"""Banco con proyectos de verdad: errores y mejoras que sus autores ya resolvieron.

Cada encargo parte de una versión publicada de una biblioteca y pide lo que cambió la
siguiente. Juzgan las pruebas de la versión siguiente, que el agente no ve. El código
ajeno no se guarda aquí: se baja de PyPI o del proxy de Go y se comprueba su huella.

  python3 tool/banco_real.py --bajar                    # una vez, con internet
  python3 tool/banco_real.py --comprobar anticristo-code # sin modelo: ¿es justo el juez?
  python3 tool/banco_real.py anticristo-code medidas.json modelo.gguf --segundos 1200

Un modelo pudo ver estas bibliotecas al entrenarse. Sirve para comparar agentes y
versiones con el mismo modelo, no para presumir de una cifra suelta.
"""
import argparse
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

import banco_code

DEPOSITO = Path(os.environ.get('ANTICRISTO_BANCO', Path.home() / '.cache/anticristo-banco'))

# nombre: (biblioteca, antes, después, archivos con pruebas que juzgan, encargo)
ENCARGOS = {
    'hum-bytes': ('humanize', '4.12.0', '4.12.1', ['tests/test_filesize.py'],
        "naturalsize enseña los decimales cuando el tamaño es menor que la base: "
        "naturalsize(1.123456789) da '1.123456789 Bytes' y debería dar '1 Bytes'; con "
        "gnu=True debería dar '1B'. Los tamaños mayores ya salen bien."),
    'hum-metrica': ('humanize', '4.9.0', '4.10.0', ['tests/test_number.py'],
        "metric falla cuando la precisión es menor que las cifras enteras: "
        "metric(10.5123, '', 0) lanza un ValueError. Debe dar el número sin decimales: "
        "'11' en ese caso, '100' para metric(100, '', 1) y '1 k' para metric(1000, '', 0)."),
    'parse-subsegundos': ('parse', '1.20.0', '1.20.1', ['tests/test_parse.py'],
        "En los formatos de fecha, %f solo acepta 6 cifras. Debe aceptar de 1 a 6: "
        "'2023-11-21 13:23:27.123' con '{dt:%Y-%m-%d %H:%M:%S.%f}' son 123000 "
        "microsegundos. Además, añade a Parser una propiedad de solo lectura, format, con "
        "el formato original."),
    'parse-guion': ('parse', '1.20.1', '1.20.2', ['tests/test_parse.py'],
        "Los nombres de campo no admiten guiones: '/local/{user-id}/x' no reconoce el "
        "campo. Debe reconocerlo y devolverse como result['user-id']. En named_fields el "
        "guion pasa a '_', y si choca con otro campo se resuelve como ya se hace con el "
        "punto: '{user-id}/{user_id}/{user.id}' da ['user_id', 'user__id', 'user___id']."),
    'parse-miles': ('parse', '1.20.2', '1.21.0', ['tests/test_parse.py'],
        "Admite el separador de miles de los formatos de Python en los enteros: "
        "'{:,d}' debe leer '1,000,000' y '-1,000,000', y '{:_d}' debe leer '1_000_000' y "
        "'-1_000_000'. El resultado es el entero sin separadores."),
    'parse-micros': ('parse', '1.21.0', '1.21.1', ['tests/test_bugs.py'],
        "Los microsegundos pierden precisión: parse('{:ti}', "
        "'2023-10-14T15:09:08.501902Z') da 501901 en vez de 501902. Con menos de 6 cifras "
        "se completa con ceros ('.1' son 100000) y con más de 6 se cortan las que sobran, "
        "sin redondear."),
    'parse-entero': ('parse', '1.22.0', '1.22.1', ['tests/test_parse.py'],
        "Python escribe format(20.0, '.0f') como '20', sin punto, pero '{:.0f}' no lo "
        "lee. Con precisión 0, los tipos f y F deben leer el número sin punto decimal, y no "
        "deben aceptar '12.0'."),
    'parse-infinito': ('parse', '1.22.1', '1.22.2', ['tests/test_parse.py'],
        "El tipo F no acepta signo: '{:F}' no lee '-12.1' ni '+12.1', y f sí. Además, f y F "
        "deben aceptar nan, inf y -inf, como ya hacen e y g. F sigue devolviendo Decimal."),
    'parse-zona': ('parse', '1.22.2', '1.22.3', ['tests/test_parse.py'],
        "Al leer solo una hora con zona, la zona se pierde: parse('{:%H:%M:%S%z}', "
        "'12:34:56+0530') da una hora sin tzinfo. Debe conservarla. Sin %z la hora sigue "
        "sin zona."),
    'go-ceros': ('go:github.com/dustin/go-humanize', 'v1.0.0', 'v1.0.1', ['ftoa_test.go'],
        "Ftoa y FtoaWithDigits se comen ceros de números enteros: FtoaWithDigits(20.0, 0) "
        "da \"2\" y debe dar \"20\". Solo hay que quitar ceros de la parte decimal."),
    'go-prefijos': ('go:github.com/dustin/go-humanize', 'v1.0.0', 'v1.0.1', ['si_test.go'],
        "Añade los prefijos nuevos del Sistema Internacional a SI, ComputeSI y ParseSI: "
        "quecto (q, 1e-30), ronto (r, 1e-27), ronna (R, 1e27) y quetta (Q, 1e30). "
        "SI(1e-30, \"F\") debe dar \"1 qF\"."),
    'go-semver': ('go:github.com/Masterminds/semver/v3', 'v3.3.0', 'v3.3.1', ['version_test.go'],
        "NewVersion acepta versiones que no son válidas. Debe rechazar con error los números "
        "con ceros delante ('01.1.1', '1.01.1', '1.1.01'), también en las partes numéricas de "
        "la preliminar ('1.2.3-0123'), y las partes vacías ('1.0.0-alpha..1', "
        "'1.1.2+.123'). Siguen valiendo las versiones cortas como '1.2' y '20221209-x-v4'. "
        "StrictNewVersion también debe rechazar esas."),
}

# sha256 de cada archivo publicado.
HUELLAS = {
    'humanize-4.12.0':
        '87ff7b43591370b12a1d103c9405849d911d4b039ed22d80b718b62c76eec8a3',
    'humanize-4.12.1':
        '1338ba97415c96556758a6e2f65977ed406dddf4620d4c6db9bbdfd07f0f1232',
    'humanize-4.9.0':
        '582a265c931c683a7e9b8ed9559089dea7edcf6cc95be39a3cbc2c5d5ac2bcfa',
    'humanize-4.10.0':
        '06b6eb0293e4b85e8d385397c5868926820db32b9b654b932f57fa41c23c9978',
    'parse-1.20.0':
        'bd28bae37714b45d5894d77160a16e2be36b64a3b618c81168b3684676aa498b',
    'parse-1.20.1':
        '09002ca350ad42e76629995f71f7b518670bcf93548bdde3684fd55d2be51975',
    'parse-1.20.2':
        'b41d604d16503c79d81af5165155c0b20f6c8d6c559efa66b4b695c3e5a0a0ce',
    'parse-1.21.0':
        '937725d51330ffec9c7a26fdb5623baa135d8ba8ed78817ea9523538844e3ce4',
    'parse-1.21.1':
        '825e1a88e9d9fb481b8d2ca709c6195558b6eaa97c559ad3a9a20aa2d12815a3',
    'parse-1.22.0':
        'd4987d68ccf08b6ba3bf80b5004ff7de61c4337cba2d8350ae5c9925794979d9',
    'parse-1.22.1':
        'd3a4740ec3da338e2b258b2d69741b731eadfddca59e24a14bc4ee5fce38c911',
    'parse-1.22.2':
        '8ff0b98202798b8cefa4f8fac06b670d6d00e5ec6ecbbacaf97ac0d0e93a54e6',
    'parse-1.22.3':
        '7e79bb39c72c3bf1613510fd5cdffe5baa9a7873892bef1d4566f1672c8a42f4',
    'github.com_dustin_go-humanize-v1.0.0':
        'e01916e082a6646ea12d7800d77af43045c27284ff2a0a77e3484509989cc107',
    'github.com_dustin_go-humanize-v1.0.1':
        '319404ea84c8a4e2d3d83f30988b006e7dd04976de3e1a1a90484ad94679fa46',
    'github.com_Masterminds_semver_v3-v3.3.0':
        'b492e8f6fa4c8240234a6d5095521f75d9e2e7c52672b90b5afde533281b540f',
    'github.com_Masterminds_semver_v3-v3.3.1':
        'e1b204876a92f8aae3488670395d8ee0813fc775cd883727f47768e9040905eb',
}

# Lo que no hace falta o necesita algo que no está en el proyecto.
FUERA = ('docs/', 'test_time.py', 'test_i18n.py', 'locale/', 'scripts/', '.egg-info/', '.github/', 'benchmark')
DENTRO = ('.py', '.toml', '.cfg', '.go', '.mod', '.sum')


def direccion(biblio, v):
    if biblio.startswith('go:'):
        m = ''.join('!' + c.lower() if c.isupper() else c for c in biblio[3:])
        return f'https://proxy.golang.org/{m}/@v/{v}.zip'
    with urllib.request.urlopen(f'https://pypi.org/pypi/{biblio}/{v}/json', timeout=60) as r:
        return next(f['url'] for f in json.load(r)['urls'] if f['packagetype'] == 'sdist')


def guardado(biblio, v):
    return DEPOSITO / (biblio.replace('go:', '').replace('/', '_') + f'-{v}')


def bajar():
    DEPOSITO.mkdir(parents=True, exist_ok=True)
    for b, a, d, *_ in ENCARGOS.values():
        for v in (a, d):
            f = guardado(b, v)
            if not f.exists():
                with urllib.request.urlopen(direccion(b, v), timeout=120) as r:
                    datos = r.read()
                h = hashlib.sha256(datos).hexdigest()
                if HUELLAS.get(f.name) != h:
                    sys.exit(f'{f.name}: la huella no coincide ({h})')
                f.write_bytes(datos)
    print(f'Listo en {DEPOSITO}')


def archivos(biblio, v):
    f = guardado(biblio, v)
    if not f.exists():
        sys.exit('Falta bajar los proyectos: python3 tool/banco_real.py --bajar')
    datos = f.read_bytes()
    if HUELLAS.get(f.name) != hashlib.sha256(datos).hexdigest():
        sys.exit(f'{f.name}: la huella no coincide')
    if biblio.startswith('go:'):
        z = zipfile.ZipFile(io.BytesIO(datos))
        crudo = {n.split('@', 1)[1].split('/', 1)[1]: z.read(n) for n in z.namelist() if not n.endswith('/')}
    else:
        z = tarfile.open(fileobj=io.BytesIO(datos))
        crudo = {m.name.split('/', 1)[1]: z.extractfile(m).read() for m in z if m.isfile() and '/' in m.name}
    out = {}
    for n, b in crudo.items():
        if n.endswith(DENTRO) and not any(x in n for x in FUERA) and '..' not in n:
            try:
                out[n] = b.decode('utf8')
            except UnicodeDecodeError:
                pass
    if not biblio.startswith('go:'):
        # Los ajustes de pytest de los autores piden extensiones que no usa el
        # encargo, y alguna biblioteca busca sus datos de instalación.
        out.pop('setup.cfg', None)
        out['pyproject.toml'] = '[tool.pytest.ini_options]\npythonpath = [".", "src"]\n'
        out[f'src/{biblio}.egg-info/PKG-INFO'] = f'Metadata-Version: 2.1\nName: {biblio}\nVersion: {v}\n'
    if biblio.startswith('go:'):
        out.setdefault('go.mod', f'module {biblio[3:]}\n\ngo 1.18\n')
    return out


def tarea(nombre):
    biblio, a, d, juez, objetivo = ENCARGOS[nombre]
    antes, despues = archivos(biblio, a), archivos(biblio, d)
    return dict(archivos=antes, objetivo=objetivo, despues=despues,
                reservadas={f: despues[f] for f in juez},
                necesita='go' if biblio.startswith('go:') else 'python3')


def comprobar(cli):
    """Sin modelo: el juez rechaza el código de antes y acepta el del autor."""
    mal = 0
    for n in ENCARGOS:
        t = tarea(n)
        pasa = []
        for codigo, reservadas in ((t['archivos'], {}), (t['archivos'], t['reservadas']),
                                   (t['despues'], t['reservadas'])):
            with tempfile.TemporaryDirectory(prefix='banco') as d:
                for f, s in {**codigo, **reservadas}.items():
                    (Path(d) / f).parent.mkdir(parents=True, exist_ok=True)
                    (Path(d) / f).write_text(s)
                r = banco_code.corre(d, [cli, 'test'], 400)
                pasa.append(r[0] == 0)
                salida = r[1] + r[2]
        bien = pasa == [True, False, True]
        mal += not bien
        print(f"{n}: {'bien' if bien else 'MAL'} · original {pasa[0]}, original con el juez "
              f"{pasa[1]}, arreglo del autor {pasa[2]}", flush=True)
        if not bien:
            print(salida[-700:])
    sys.exit(1 if mal else 0)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('cli', nargs='?')
    p.add_argument('salida', nargs='?', type=Path)
    p.add_argument('modelos', nargs='*')
    p.add_argument('--bajar', action='store_true')
    p.add_argument('--comprobar', action='store_true')
    p.add_argument('--tareas', default=','.join(ENCARGOS))
    p.add_argument('--segundos', type=int, default=1200)
    a = p.parse_args()
    if a.bajar:
        bajar()
    elif a.comprobar:
        comprobar(shutil.which(a.cli) or str(Path(a.cli).resolve()))
    else:
        nombres = a.tareas.split(',')
        banco_code.TAREAS = {n: tarea(n) for n in nombres}
        banco_code.pasada(a.cli, a.salida, a.modelos, nombres, a.segundos)
