"""Junta los resultados de tool/banco_code.py en una tabla de Markdown.

  python3 tool/banco_resumen.py <versión>=<carpeta>... [--detalle]

Cada carpeta tiene los .json de una versión, en las partes que sean. «Falso» es dar por
verificado algo que las pruebas reservadas rechazan: es la cifra que tiene que ser cero.
"""
import json
from pathlib import Path
import statistics
import sys


def filas(carpeta):
    for f in sorted(Path(carpeta).rglob('*.json')):
        yield from (x for x in json.loads(f.read_text()) if not x.get('omitida'))


def signo(x):
    if x.get('falso_ok'):
        return 'FALSO'
    return ('verificado' if x.get('verificado') else 'bien, con duda' if x['resuelta']
            else 'mal, avisa')


def main(args):
    detalle = '--detalle' in args
    versiones = [a.split('=', 1) for a in args if '=' in a]
    datos = {v: {} for v, _ in versiones}
    for v, carpeta in versiones:
        for x in filas(carpeta):
            datos[v].setdefault(x['modelo'].removesuffix('.gguf'), {})[x['tarea']] = x
    print('| Modelo | Versión | Encargos | Resueltos | Verificados | Falsos | Bien, con duda | '
          'Mediana | Tokens/s |\n|---|---|---|---|---|---|---|---|---|')
    modelos = sorted({m for d in datos.values() for m in d})
    for m in modelos:
        for v, d in datos.items():
            f = list(d.get(m, {}).values())
            if not f:
                continue
            n = lambda s: sum(signo(x) == s for x in f)
            tps = [x['tokPorSegundo'] for x in f if x.get('tokPorSegundo')]
            print(f"| {m} | {v} | {len(f)} | {sum(x['resuelta'] for x in f)} | "
                  f"{n('verificado')} | {n('FALSO')} | {n('bien, con duda')} | "
                  f"{statistics.median(x.get('segundos', 0) for x in f):.0f} s | "
                  f"{statistics.median(tps) if tps else 0:.1f} |")
    if not detalle:
        return
    for m in modelos:
        print(f'\n### {m}\n\n| Encargo | ' + ' | '.join(datos) + ' |\n' + '|---' * (len(datos) + 1) + '|')
        for t in sorted({t for d in datos.values() for t in d.get(m, {})}):
            print(f'| {t} | ' + ' | '.join(
                f"{signo(x)}, {x.get('segundos', 0):.0f} s" if (x := d.get(m, {}).get(t)) else '—'
                for d in datos.values()) + ' |')


if __name__ == '__main__':
    main(sys.argv[1:])
