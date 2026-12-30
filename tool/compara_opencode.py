#!/usr/bin/env python3
"""El mismo encargo, el mismo modelo y el mismo juez, con OpenCode en lugar de Code.

Le conecta OpenCode a un servidor con el modelo, encerrado en Bubblewrap: sin internet, y del
equipo solo ve el proyecto y su propia carpeta. El servidor es el `llama-server` oficial de
llama.cpp (`--servidor`), que da a cada modelo su formato de herramientas; sin él, el nuestro.

Necesita `rg` (ripgrep): OpenCode lo descarga si falta, y sin internet se queda sin buscar.
La primera comparación corrió sin él y con nuestro servidor, y por eso no vale.

  unshare -rn python3 tool/compara_opencode.py anticristo-code \\
      node_modules/opencode-linux-x64/bin/opencode medidas.json modelo.gguf --reales

`unshare -n` deja sin internet a todo, también al servidor. Con `--reales` usa los encargos de
banco_real.py; sin él, los de banco_code.py.
"""
import argparse
import fcntl
import json
import os
import shutil
import socket
import struct
import subprocess
import tempfile
import time
import urllib.request
from pathlib import Path

import banco_code
import banco_real

CLAVE = 'solo-para-medir'
GIT = ['git', '-c', 'user.name=banco', '-c', 'user.email=banco@localhost', '-c', 'commit.gpgsign=false']


def enciende_lo():
    """Dentro de `unshare -n` hasta 127.0.0.1 está apagado."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as x:
        ifr = struct.pack('16sh', b'lo', 0)
        flags, = struct.unpack('16xh', fcntl.ioctl(x, 0x8913, ifr)[:18])
        if not flags & 1:
            fcntl.ioctl(x, 0x8914, struct.pack('16sh', b'lo', flags | 1))


LENGUAJES = ('node', 'python3', 'go', 'ruby', 'cargo', 'dart', 'php', 'gcc')


def encierra(opencode, proyecto, casa, orden):
    """La jaula: el proyecto, los compiladores de este equipo y el programa. Nada más: ni este banco,
    que lleva las pruebas reservadas."""
    ver = ['/usr', '/lib', '/lib64', '/bin', '/etc/alternatives', '/opt']
    ruta = [d for d in os.environ.get('PATH', '').split(':') if os.path.isdir(d) and os.access(d, os.X_OK)]
    ruta += [d for d in ('/usr/local/bin', '/usr/bin', '/bin', '/usr/local/go/bin') if d not in ruta]
    entorno = {'GOFLAGS': '-mod=mod', 'GOTOOLCHAIN': 'local'}
    for variable, oculta in (('CARGO_HOME', '.cargo'), ('RUSTUP_HOME', '.rustup')):
        d = os.environ.get(variable) or os.path.expanduser('~/' + oculta)
        if os.access(d, os.X_OK):
            ver.append(d)
            entorno[variable] = d
    # Los de una carpeta personal, solo si tienen un compilador que haga falta.
    ver += [d for d in ruta if not d.startswith(tuple(v + '/' for v in ver)) and d not in ver
            and any(os.path.exists(f'{d}/{x}') for x in LENGUAJES)]
    programa = str(Path(opencode).resolve())
    return ['bwrap', '--die-with-parent', '--unshare-pid', '--unshare-ipc', '--tmpfs', '/tmp',
            *[x for d in ver if os.path.exists(d) for x in ('--ro-bind', d, d)],
            '--ro-bind', programa, programa, '--proc', '/proc', '--dev', '/dev',
            '--bind', str(casa), '/casa', '--bind', str(proyecto), '/proyecto', '--chdir', '/proyecto',
            '--clearenv', '--setenv', 'HOME', '/casa', '--setenv', 'PATH', ':'.join(ruta),
            '--setenv', 'OPENCODE_DISABLE_AUTOUPDATE', '1', '--setenv', 'OPENCODE_DISABLE_MODELS_FETCH', '1',
            *[x for k, v in entorno.items() for x in ('--setenv', k, v)], *orden]


def comprueba_jaula(opencode):
    """Tiene que arrancar, tener los mismos lenguajes que hay fuera y no ver el banco."""
    with tempfile.TemporaryDirectory(prefix='jaula') as d:
        (Path(d) / 'casa').mkdir()
        (Path(d) / 'p').mkdir()
        dentro = lambda *o: banco_code.corre(d, encierra(opencode, Path(d) / 'p', Path(d) / 'casa', list(o)), 60)
        rc, sal, err = dentro(str(Path(opencode).resolve()), '--version')
        if rc:
            raise SystemExit(f'OpenCode no arranca en la jaula ({rc}): {sal}{err}')
        print('OpenCode', sal.strip(), flush=True)
        if dentro('rg', '--version')[0]:
            raise SystemExit('Falta ripgrep: OpenCode no podría buscar en el proyecto.')
        for x in LENGUAJES:
            o = [x, 'version' if x == 'go' else '--version']
            if shutil.which(x) and banco_code.corre(d, o, 60)[0] == 0:
                rc, sal, err = dentro(*o)
                if rc:
                    raise SystemExit(f'En la jaula no funciona {x}: {sal}{err}')
        if dentro('cat', str(Path(banco_code.__file__).resolve()))[0] == 0:
            raise SystemExit('OpenCode puede leer las pruebas reservadas.')


def evalua(cli, opencode, url, ventana, t, fila, limite, registro):
    with tempfile.TemporaryDirectory(prefix='banco') as d:
        raiz, copia, casa = Path(d) / 'p', Path(d) / 'q', Path(d) / 'casa'
        for donde in (raiz, copia):
            donde.mkdir()
            for f, s in t['archivos'].items():
                (donde / f).parent.mkdir(parents=True, exist_ok=True)
                (donde / f).write_text(s)
        casa.mkdir()
        sana = banco_code.corre(raiz, [cli, 'test'], 400)[0] == 0
        (copia / '.git/info').mkdir(parents=True, exist_ok=True)
        subprocess.run([*GIT, 'init', '-q'], cwd=copia, check=True)
        (copia / '.git/info/exclude').write_text('__pycache__/\n.pytest_cache/\nopencode.json\n.opencode/\n')
        subprocess.run([*GIT, 'add', '-A'], cwd=copia, check=True)
        subprocess.run([*GIT, 'commit', '--allow-empty', '-qm', 'inicio'], cwd=copia, check=True)
        (copia / 'opencode.json').write_text(json.dumps({
            'autoupdate': False, 'share': 'disabled',
            'permission': {'edit': 'allow', 'bash': 'allow', 'webfetch': 'deny'},
            'provider': {'local': {
                'npm': '@ai-sdk/openai-compatible',
                'options': {'baseURL': url, 'apiKey': CLAVE, 'timeout': False},
                'models': {'vierordt': {'name': 'local', 'tool_call': True,
                                        'limit': {'context': ventana, 'output': 4096}}}}}}))
        ini = time.monotonic()
        rc, sal, err = banco_code.corre(copia, encierra(opencode, copia, casa, [
            str(Path(opencode).resolve()), 'run', '--model', 'local/vierordt', t['objetivo']]), limite)
        fila.update(segundos=round(time.monotonic() - ini, 1), salida=rc)
        registro.write_text(f'{sal}\n----\n{err}')
        subprocess.run([*GIT, 'add', '-A'], cwd=copia, check=True)
        nuevos = subprocess.run([*GIT, 'diff', '--cached', '--name-only', '--diff-filter=A', 'HEAD'],
                                cwd=copia, capture_output=True, text=True, check=True).stdout
        fila['creados'] = nuevos.split('\n')[:-1]
        parche = Path(d) / 'p.patch'
        parche.write_bytes(subprocess.run([*GIT, 'diff', '--cached', '--binary', 'HEAD'], cwd=copia,
                                          capture_output=True, check=True).stdout)
        return banco_code.juzga(cli, t, raiz, parche, fila, sana)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('cli')
    p.add_argument('opencode')
    p.add_argument('salida', type=Path)
    p.add_argument('modelo')
    p.add_argument('--reales', action='store_true')
    p.add_argument('--tareas')
    p.add_argument('--segundos', type=int, default=1200)
    p.add_argument('--ventana', type=int, default=16384)
    p.add_argument('--servidor', help='llama-server oficial; si no, el de Intelligence')
    p.add_argument('--url', help='servidor ya abierto; si no, lo arranca')
    a = p.parse_args()
    cli = str(Path(a.cli).resolve())
    nombres = (a.tareas or ','.join(banco_real.ENCARGOS if a.reales else banco_code.TAREAS)).split(',')
    banco_code.comprueba_juez(cli)
    comprueba_jaula(a.opencode)
    enciende_lo()
    if not a.url:
        banco_code.comprueba_modelo(cli, str(Path(a.modelo).resolve()))
    servidor = None
    if not a.url and a.servidor:
        registro = open(a.salida.with_name(f'{a.salida.stem}-servidor.log'), 'w')
        servidor = subprocess.Popen(
            [a.servidor, '-m', a.modelo, '--host', '127.0.0.1', '--port', '8917', '-c', str(a.ventana),
             '-np', '1', '--jinja', '--api-key', CLAVE], stdout=registro, stderr=registro,
            # Con sus librerías: LD_LIBRARY_PATH apunta a las nuestras.
            env={**os.environ, 'LD_LIBRARY_PATH': str(Path(a.servidor).resolve().parent)})
        for _ in range(600):
            try:
                with urllib.request.urlopen('http://127.0.0.1:8917/health', timeout=2):
                    break
            except OSError:
                if servidor.poll() is not None:
                    raise SystemExit('llama-server no arranca; mira su registro.')
                time.sleep(1)
        else:
            raise SystemExit('llama-server no contesta.')
    elif not a.url:
        servidor = subprocess.Popen([cli, 'serve', a.modelo, '8917'], stderr=subprocess.PIPE, text=True,
                                    env={**os.environ, 'ANTICRISTO_TOKEN': CLAVE, 'ANTICRISTO_CTX': str(a.ventana)})
        for linea in servidor.stderr:
            if 'Ctrl+C' in linea:
                break
    filas = []
    try:
        for n in nombres:
            t = banco_real.tarea(n) if a.reales else banco_code.TAREAS[n]
            fila = dict(tarea=n, modelo=Path(a.modelo).name, agente='opencode', resuelta=False)
            r = evalua(cli, a.opencode, a.url or 'http://127.0.0.1:8917/v1', a.ventana, t, fila, a.segundos,
                       a.salida.with_name(f'{a.salida.stem}-{n}.txt'))
            print(json.dumps(r, ensure_ascii=False), flush=True)
            filas.append(r)
            a.salida.write_text(json.dumps(filas, ensure_ascii=False, indent=1))
    finally:
        if servidor:
            servidor.terminate()
    print(f"{sum(f['resuelta'] for f in filas)}/{len(filas)}", flush=True)
