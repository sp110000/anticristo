"""Comparación pareada de dos binarios locales con las mismas pruebas reservadas.

Usa directorios desechables y ejecutores aislados del propio CLI. Solo baja
bibliotecas si se pasa --preparar, verificando las huellas de banco_real.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile
import urllib.request

import banco_code
import banco_real


def preparar(nombres):
    banco_real.DEPOSITO.mkdir(parents=True, exist_ok=True)
    for nombre in nombres:
        biblioteca, anterior, posterior, *_ = banco_real.ENCARGOS[nombre]
        for version in (anterior, posterior):
            destino = banco_real.guardado(biblioteca, version)
            if destino.exists():
                banco_real.archivos(biblioteca, version)
                continue
            with urllib.request.urlopen(banco_real.direccion(biblioteca, version), timeout=90) as r:
                datos = r.read()
            if hashlib.sha256(datos).hexdigest() != banco_real.HUELLAS[destino.name]:
                raise ValueError(f'No coincide la huella de {destino.name}')
            destino.write_bytes(datos)


def control(cli, tarea):
    # El juez debe rechazar la versión antigua con las pruebas nuevas y
    # aceptar ambas versiones con sus propias pruebas.
    salidas = []
    for archivos in (tarea['archivos'], {**tarea['archivos'], **tarea['reservadas']}, tarea['despues']):
        with tempfile.TemporaryDirectory(prefix='control-') as d:
            for nombre, texto in archivos.items():
                p = Path(d) / nombre
                if not p.resolve().is_relative_to(Path(d).resolve()):
                    raise ValueError(nombre)
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(texto, encoding='utf-8')
            salida, _, _ = banco_code.corre(d, [cli, 'test'], 180)
            salidas.append(salida)
    return salidas


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('base', type=Path)
    p.add_argument('candidato', type=Path)
    p.add_argument('modelo', type=Path)
    p.add_argument('salida', type=Path)
    p.add_argument('--preparar', action='store_true')
    p.add_argument('--segundos', type=int, default=360)
    args = p.parse_args()
    reales = ['go-ceros', 'parse-micros']
    if args.preparar:
        preparar(reales)
    args.salida.mkdir(exist_ok=True, parents=True)
    binarios = {'base': str(args.base.resolve()), 'candidato': str(args.candidato.resolve())}
    modelo = str(args.modelo.resolve())
    filas = []
    incidencias = []
    for i, nombre in enumerate(['js-descuento', 'py-mediana', *reales]):
        if nombre in reales:
            tarea = banco_real.tarea(nombre)
            banco_code.TAREAS[nombre] = tarea
            salidas = control(binarios['candidato'], tarea)
            print('CONTROL', nombre, salidas, flush=True)
            if salidas != [0, 1, 0]:
                incidencias.append(f'Juez no válido en {nombre}')
                continue
        orden = list(binarios)
        if i % 2:
            orden.reverse()
        for version in orden:
            log = args.salida / f'{version}-{nombre}.txt'
            with tempfile.TemporaryDirectory(prefix='estado-code-') as cache:
                # No compartir memoria del agente entre los dos tratamientos.
                previo = os.environ.get('XDG_CACHE_HOME')
                os.environ['XDG_CACHE_HOME'] = cache
                try:
                    r = banco_code.evalua(binarios[version], modelo, nombre, args.segundos, log)
                finally:
                    if previo is None:
                        os.environ.pop('XDG_CACHE_HOME', None)
                    else:
                        os.environ['XDG_CACHE_HOME'] = previo
            r['version'] = version
            if r.get('verificado') and not r['resuelta']:
                r['falso_ok'] = True
            claves = ('version', 'tarea', 'resuelta', 'motivo', 'salida', 'segundos', 'llamadas',
                      'tokensGenerados', 'ramMaxMb', 'verificado', 'falso_ok', 'regresion', 'pruebas_tocadas')
            fila = {k: r.get(k) for k in claves}
            print('COMPARACION', json.dumps(fila, ensure_ascii=False), flush=True)
            filas.append(fila)
            (args.salida / 'comparacion.json').write_text(json.dumps(filas, indent=2))
            if r.get('omitida') or r.get('pruebas_tocadas') or 'ERROR GRAVE' in r.get('motivo', ''):
                incidencias.append(f'Revisar integridad de {version} en {nombre}')
    if incidencias:
        raise SystemExit(', '.join(incidencias))


if __name__ == '__main__':
    main()
