"""Mejora recursiva de Intelligence Code: propone, mide y deja decidir a una persona.

  python3 tool/mejora.py proponer <carpeta> <modelo.gguf> [--mide modelo.gguf...]
  python3 tool/mejora.py medir <carpeta> <cambio.patch> <modelo.gguf>...

`proponer`: Intelligence Code lee en qué falló con los encargos de ajuste y escribe un cambio
de su propio código en una copia. Después se mide igual que uno escrito por una persona.

`medir` compara el agente de HEAD con el del cambio:
  1. El cambio solo puede tocar cómo trabaja el agente (`PERMITIDO`). Ni las pruebas, ni
     este banco, ni el aislamiento, ni lo que protege archivos y secretos: ahí el banco no
     notaría que ha empeorado.
  2. Tiene que pasar el análisis y las pruebas del agente.
  3. Encargos de ajuste (`banco_code.py`). Si no mejora, se acaba aquí.
  4. Encargos de examen (`banco_real.py`), que no se usan para proponer.

Todo queda en <carpeta>: medidas, registros e `informe.md`. **Nunca aplica el cambio**, ni
lo sube, ni lo publica. Salida 0 si se recomienda.

Un modelo pequeño casi nunca sabrá mejorar el agente; para eso está la medida. Y cada uso
del examen lo gasta un poco: `historial.jsonl` lleva la cuenta.
"""
import argparse
import hashlib
import json
from math import comb
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

import banco_code
import banco_real

RAIZ = Path(__file__).resolve().parent.parent
PERMITIDO = re.compile(
    r'lib/services/code/(tarea_code|tarea/\w+|accion_modelo|contraste|mutantes|injerto|comprobador|'
    r'code_agent|context_policy|guiones_prueba|indice_proyecto)\.dart')
PRUEBAS = ['test/tarea_code_test.dart', 'test/contraste_test.dart', 'test/mutantes_test.dart',
           'test/cambios_code_test.dart', 'test/modos_code_test.dart']


def no_permitidos(parche):
    """Archivos que cambia [parche] y no debería. Se aplica a un índice aparte y se mira el
    resultado: leer el parche no basta (un cambio de nombre esconde el archivo de origen)."""
    with tempfile.TemporaryDirectory() as d:
        def git(*o):
            return subprocess.run(['git', *o], cwd=RAIZ, capture_output=True, text=True, check=False,
                                  env={**os.environ, 'GIT_INDEX_FILE': f'{d}/indice'})

        git('read-tree', 'HEAD')
        r = git('apply', '--cached', str(Path(parche).resolve()))
        nombres = git('diff', '--cached', '--name-only', '--no-renames', '-z', 'HEAD').stdout
    if r.returncode or not nombres:
        sys.exit('El cambio no se puede aplicar: ' + (r.stderr.strip() or 'está vacío'))
    return sorted(n for n in nombres.split('\0') if n and not PERMITIDO.fullmatch(n))


def nota(f):
    """0 no resuelta · 1 resuelta con duda · 2 resuelta y verificada."""
    return (1 + bool(f.get('verificado'))) if f['resuelta'] else 0


def compara(base, nuevo):
    clave = lambda f: (f['modelo'], f['tarea'])
    b = {clave(f): f for f in base if not f.get('omitida')}
    n = {clave(f): f for f in nuevo if not f.get('omitida')}
    if b.keys() != n.keys():
        raise ValueError('No se han medido los mismos encargos')
    mejor = [k for k in b if nota(n[k]) > nota(b[k])]
    peor = [k for k in b if nota(n[k]) < nota(b[k])]
    t = len(mejor) + len(peor)
    return dict(
        encargos=len(b), mejor=mejor, peor=peor,
        resueltas=[sum(f['resuelta'] for f in x.values()) for x in (b, n)],
        verificadas=[sum(nota(f) == 2 for f in x.values()) for x in (b, n)],
        falsos=[sum(bool(f.get('falso_ok')) for f in x.values()) for x in (b, n)],
        segundos=[round(sum(f.get('segundos', 0) for f in x.values())) for x in (b, n)],
        # Prueba de los signos: qué probable es ganar así por casualidad.
        azar=round(sum(comb(t, i) for i in range(len(mejor), t + 1)) / 2 ** t, 3))


def veredicto(c, examen):
    """`None` si pasa; si no, por qué no. El ajuste exige ganar; el examen, no perder."""
    if c['falsos'][1] > c['falsos'][0]:
        return 'da por bueno código falso'
    if len(c['peor']) > len(c['mejor']) or (not examen and len(c['mejor']) == len(c['peor'])):
        return 'no resuelve más'
    if c['segundos'][1] > 1.25 * c['segundos'][0]:
        return 'tarda bastante más'
    return None


def compila(carpeta, parche):
    """Copia de HEAD, con [parche] si lo hay, y su `anticristo-code`."""
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=RAIZ, text=True).strip()
    firma = head[:12] + ('-' + hashlib.sha256(Path(parche).read_bytes()).hexdigest()[:12] if parche else '')
    cli = carpeta / f'cli-{firma}'
    if cli.exists():
        return cli
    with tempfile.TemporaryDirectory(prefix='mejora') as d:
        copia = Path(d) / 'a'

        def orden(*o):
            r = subprocess.run(o, cwd=copia, capture_output=True, text=True, check=False)
            if r.returncode:
                sys.exit(f"Falla «{' '.join(o[:3])}»:\n{(r.stdout + r.stderr)[-3000:]}")

        subprocess.run(['git', 'clone', '-q', '--no-hardlinks', str(RAIZ), str(copia)], check=True)
        orden('git', 'checkout', '-q', head)
        orden('flutter', 'pub', 'get', '--offline', '--enforce-lockfile')
        if parche:
            orden('git', 'apply', str(Path(parche).resolve()))
            orden('dart', 'analyze', '--fatal-warnings', 'lib/services/code')
            orden('flutter', 'test', '--no-pub', '--no-color', *PRUEBAS)
        orden('dart', 'compile', 'exe', 'bin/anticristo_code.dart', '-o', str(cli))
    return cli


def mide(carpeta, cli, modelos, tareas, segundos, evalua=banco_code.evalua):
    """Lo ya medido no se repite: con temperatura 0 sale lo mismo."""
    archivo = carpeta / f'{cli.name}.json'
    filas = json.loads(archivo.read_text()) if archivo.exists() else []
    hechas = {(f['modelo'], f['tarea'], f['limite']) for f in filas}
    for m in modelos:
        for t in tareas:
            if (Path(m).name, t, segundos) in hechas:
                continue
            f = evalua(str(cli), m, t, segundos, carpeta / f'{cli.name}-{Path(m).stem}-{t}.txt')
            print(f"  {cli.name[:12]} {Path(m).stem} {t}: {f.get('motivo')}", flush=True)
            filas.append(dict(f, limite=segundos))
            archivo.write_text(json.dumps(filas, ensure_ascii=False, indent=1))
    nombres = {Path(m).name for m in modelos}
    return [f for f in filas if f['modelo'] in nombres and f['tarea'] in tareas and f['limite'] == segundos]


def medir(carpeta, parche, modelos, segundos):
    if malos := no_permitidos(parche):
        sys.exit('Este cambio lo tiene que revisar una persona; el banco no lo mide: ' + ', '.join(malos))
    examen = list(banco_real.ENCARGOS)
    ajuste = [t for t in banco_code.TAREAS if t not in examen]
    banco_code.TAREAS.update({n: banco_real.tarea(n) for n in examen})
    base, nuevo = compila(carpeta, None), compila(carpeta, parche)
    partes, motivo = [], None
    for nombre, tareas in (('Ajuste', ajuste), ('Examen', examen)):
        print(nombre, flush=True)
        c = compara(*(mide(carpeta, x, modelos, tareas, segundos) for x in (base, nuevo)))
        partes.append((nombre, c))
        motivo = veredicto(c, nombre == 'Examen')
        if motivo:
            motivo = f'{nombre.lower()}: {motivo}'
            break
    with (carpeta / 'historial.jsonl').open('a') as h:
        h.write(json.dumps(dict(fecha=time.strftime('%Y-%m-%d %H:%M'), cli=nuevo.name,
                                examen=len(partes) == 2, resultado=motivo or 'recomendado'),
                           ensure_ascii=False) + '\n')
    usos = sum(json.loads(l)['examen'] for l in (carpeta / 'historial.jsonl').read_text().splitlines())
    texto = informe(parche, modelos, partes, motivo, usos)
    (carpeta / 'informe.md').write_text(texto)
    print(texto)
    return motivo is None


def informe(parche, modelos, partes, motivo, usos):
    l = ['# ' + (f'No se recomienda ({motivo})' if motivo else 'Se recomienda, si a ti te lo parece'), '',
         'Modelos: ' + ', '.join(Path(m).stem for m in modelos), '',
         '| | Encargos | Resueltos | Verificados | Falsos | Segundos | Por azar |', '|---|---|---|---|---|---|---|']
    for nombre, c in partes:
        l.append(f"| {nombre} | {c['encargos']} | " + ' | '.join(
            f'{c[k][0]} → {c[k][1]}' for k in ('resueltas', 'verificadas', 'falsos', 'segundos')) + f" | {c['azar']} |")
    for nombre, c in partes:
        for que, k in (('mejoran', 'mejor'), ('empeoran', 'peor')):
            if c[k]:
                l.append(f"\n{nombre}, {que}: " + ', '.join(f'{t} ({Path(m).stem})' for m, t in c[k]))
    l += ['', f'«Por azar» es la probabilidad de ganar así sin haber mejorado: por encima de 0,05 no demuestra '
          f'nada. El examen se ha usado {usos} {"vez" if usos == 1 else "veces"}.', '',
          'Nada se ha aplicado. Para hacerlo, lee el cambio y ejecuta en el repositorio:', '',
          f'    git apply {Path(parche).resolve()}', '']
    return '\n'.join(l)


def proponer(carpeta, modelo, modelos, segundos):
    cli = compila(carpeta, None)
    ajuste = [t for t in banco_code.TAREAS if t not in banco_real.ENCARGOS]
    fallos = [f for f in mide(carpeta, cli, modelos, ajuste, segundos)
              if not f.get('omitida') and nota(f) < 2]
    if not fallos:
        sys.exit('No hay fallos en los encargos de ajuste.')
    resumen = '\n'.join(
        f"- {f['tarea']}: {'correcto, pero con duda: ' + '; '.join(f.get('sinProbar') or []) if f['resuelta'] else f['motivo']}"
        for f in fallos)[:3000]
    objetivo = ('Este proyecto es un agente que programa con modelos pequeños. El trabajo de cada tarea está en '
                'lib/services/code/tarea_code.dart y la carpeta tarea/, y las pruebas que escribe para comprobarse, en contraste.dart y '
                'mutantes.dart. Con estos encargos no acabó bien:\n' + resumen +
                '\nHaz un solo cambio, pequeño y general, que ayude con varios. No escribas casos especiales para '
                'estos encargos ni quites comprobaciones.')
    parche = carpeta / f'propuesta-{int(time.time())}.patch'
    with tempfile.TemporaryDirectory(prefix='mejora') as d:
        copia = Path(d) / 'a'
        subprocess.run(['git', 'clone', '-q', '--no-hardlinks', str(RAIZ), str(copia)], check=True)
        # Sin el banco ni sus soluciones: el agente vería las pruebas reservadas.
        shutil.rmtree(copia / 'tool')
        shutil.rmtree(copia / '.git')
        for o in (['git', 'init', '-q'], ['git', 'add', '-A'],
                  ['flutter', 'pub', 'get', '--offline', '--enforce-lockfile']):
            subprocess.run(o, cwd=copia, check=True, capture_output=True)
        rc, _, err = banco_code.corre(copia, [str(cli), 'task', modelo, objetivo, '--patch', str(parche)], 7200)
    parche.with_suffix('.txt').write_text(err)
    if not parche.exists() or not parche.stat().st_size:
        sys.exit(f'No ha propuesto ningún cambio (salida {rc}). Registro: {parche.with_suffix(".txt")}')
    return parche


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    s = p.add_subparsers(dest='que', required=True)
    for que in ('proponer', 'medir'):
        q = s.add_parser(que)
        q.add_argument('carpeta', type=Path)
        if que == 'medir':
            q.add_argument('cambio', type=Path)
            q.add_argument('modelos', nargs='+')
        else:
            q.add_argument('modelo')
            q.add_argument('--mide', nargs='+', help='modelos con los que se mide (por defecto, el mismo)')
        q.add_argument('--segundos', type=int, default=900)
    a = p.parse_args()
    a.carpeta = a.carpeta.resolve()
    a.carpeta.mkdir(parents=True, exist_ok=True)
    if RAIZ in a.carpeta.parents:
        sys.exit('La carpeta tiene que estar fuera del repositorio.')
    if a.que == 'medir':
        modelos, cambio = [str(Path(m).resolve()) for m in a.modelos], a.cambio
    else:
        modelo = str(Path(a.modelo).resolve())
        modelos = [str(Path(m).resolve()) for m in a.mide or [modelo]]
        cambio = proponer(a.carpeta, modelo, modelos, a.segundos)
    sys.exit(0 if medir(a.carpeta, cambio, modelos, a.segundos) else 1)


if __name__ == '__main__':
    main()
