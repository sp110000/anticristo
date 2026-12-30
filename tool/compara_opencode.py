#!/usr/bin/env python3
"""El mismo encargo, el mismo modelo y el mismo juez, con OpenCode en lugar de Code.

Arranca `anticristo-code serve` con el modelo y le conecta OpenCode, encerrado en
Bubblewrap: sin internet, y del equipo solo ve el proyecto y su propia carpeta.

  unshare -rn python3 tool/compara_opencode.py anticristo-code \\
      node_modules/opencode-linux-x64/bin/opencode medidas.json modelo.gguf --reales

`unshare -n` deja sin internet a todo, también al servidor. Con `--reales` usa los encargos de
banco_real.py; sin él, los de banco_code.py.
"""
import argparse
import fcntl
import json
import os
import socket
import struct
import subprocess
import tempfile
import time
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


def encierra(opencode, proyecto, casa, orden):
    solo_lectura = [x for d in ('/usr', '/lib', '/lib64', '/bin', '/etc/alternatives', '/opt', '/root/.cargo')
                    if Path(d).exists() for x in ('--ro-bind', d, d)]
    modulos = Path(opencode).resolve().parent
    return ['bwrap', '--die-with-parent', '--unshare-pid', '--unshare-ipc', *solo_lectura,
            '--tmpfs', '/tmp', '--ro-bind', str(modulos), str(modulos), '--proc', '/proc', '--dev', '/dev',
            '--bind', str(casa), '/casa', '--bind', str(proyecto), '/proyecto', '--chdir', '/proyecto',
            '--clearenv', '--setenv', 'HOME', '/casa', '--setenv', 'PATH',
            '/usr/local/bin:/usr/bin:/bin:/usr/local/go/bin:/opt/node22/bin',
            '--setenv', 'OPENCODE_DISABLE_AUTOUPDATE', '1', '--setenv', 'OPENCODE_DISABLE_MODELS_FETCH', '1',
            '--setenv', 'GOFLAGS', '-mod=mod', '--setenv', 'GOTOOLCHAIN', 'local', *orden]


def evalua(cli, opencode, url, ventana, t, fila, limite, registro):
    with tempfile.TemporaryDirectory(prefix='banco') as d:
        raiz, copia, casa = Path(d) / 'p', Path(d) / 'q', Path(d) / 'casa'
        for donde in (raiz, copia):
            for f, s in t['archivos'].items():
                (donde / f).parent.mkdir(parents=True, exist_ok=True)
                (donde / f).write_text(s)
        casa.mkdir()
        sana = banco_code.corre(raiz, [cli, 'test'], 400)[0] == 0
        (copia / '.git/info').mkdir(parents=True, exist_ok=True)
        subprocess.run([*GIT, 'init', '-q'], cwd=copia, check=True)
        (copia / '.git/info/exclude').write_text('__pycache__/\n.pytest_cache/\nopencode.json\n.opencode/\n')
        subprocess.run([*GIT, 'add', '-A'], cwd=copia, check=True)
        subprocess.run([*GIT, 'commit', '-qm', 'inicio'], cwd=copia, check=True)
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
    p.add_argument('--url', help='servidor ya abierto; si no, lo arranca')
    a = p.parse_args()
    cli = str(Path(a.cli).resolve())
    nombres = (a.tareas or ','.join(banco_real.ENCARGOS if a.reales else banco_code.TAREAS)).split(',')
    banco_code.comprueba_juez(cli)
    enciende_lo()
    servidor = None
    if not a.url:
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
