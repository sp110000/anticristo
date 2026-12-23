"""Anticristo Code repara una regresión de una copia aislada de Anticristo.

  python3 tool/autorreparar.py <anticristo-code> <modelo.gguf> <salida.json>

Clona HEAD en una carpeta desechable, introduce una regresión que detectan las
pruebas existentes y pide al binario que la repare. El encargo solo dice qué
comportamiento falla. Después aplica SU parche, pasa pruebas reservadas y
comprueba que el repositorio de partida no ha cambiado. No publica nada.
Requiere Flutter en el PATH con las dependencias ya descargadas.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ARCHIVO = 'lib/services/vector_math.dart'
BUENO = 'sqrt(normA) * sqrt(normB)'
MALO = 'sqrt(normA) * normB'
OBJETIVO = ('La similitud de coseno devuelve valores incorrectos y fallan sus '
            'pruebas en test/vector_math_test.dart. Encuentra la regresión y corrígela.')
RESERVADA = """import 'package:test/test.dart';
import 'package:vierordt/services/vector_math.dart';

void main() {
  test('no depende de la escala de ninguno de los dos', () {
    double c(List<double> a, List<double> b) => VectorMath.cosineSimilarity(a, b);
    expect(c([3, 4], [30, 40]), closeTo(1, 1e-9));
    expect(c([30, 40], [3, 4]), closeTo(1, 1e-9));
    expect(c([2, 0], [-7, 0]), closeTo(-1, 1e-9));
    expect(c([0, 0], [1, 1]), 0);
  });
}
"""


def huella(raiz):
    """Estado de los archivos del repositorio, incluidos los sin confirmar."""
    h = hashlib.sha256()
    for f in sorted(subprocess.check_output(
            ['git', 'ls-files', '-z', '-co', '--exclude-standard'], cwd=raiz).split(b'\0')):
        p = Path(raiz) / f.decode()
        if f and p.is_file():
            h.update(f + b'\0' + hashlib.sha256(p.read_bytes()).digest())
    h.update(subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=raiz))
    return h.hexdigest()


def main():
    cli, modelo, salida = (str(Path(x).resolve()) for x in sys.argv[1:4])
    origen = Path(__file__).resolve().parent.parent
    antes = huella(origen)
    with tempfile.TemporaryDirectory(prefix='autorreparar') as d:
        copia = Path(d) / 'anticristo'
        subprocess.run(['git', 'clone', '-q', '--no-hardlinks', str(origen), str(copia)], check=True)
        subprocess.run(['flutter', 'pub', 'get', '--offline', '--enforce-lockfile'],
                       cwd=copia, check=True, capture_output=True)
        f = copia / ARCHIVO
        texto = f.read_text()
        assert texto.count(BUENO) == 1
        f.write_text(texto.replace(BUENO, MALO))
        # Sin historial: `git diff` enseñaría la solución.
        subprocess.run('rm -rf .git && git init -q && git add -A && '
                       'git -c user.name=copia -c user.email=copia@localhost commit -qm copia',
                       shell=True, cwd=copia, check=True)
        roto = f.read_text()
        ini = time.monotonic()
        r = subprocess.run([cli, 'task', modelo, OBJETIVO, '--patch', f'{d}/p.patch',
                            '--stats', f'{d}/s.json'], cwd=copia, capture_output=True,
                           text=True, stdin=subprocess.DEVNULL, timeout=3000, check=False)
        informe = {'modelo': Path(modelo).name, 'segundos': round(time.monotonic() - ini, 1),
                   'salida': r.returncode, 'escribio_sin_permiso': f.read_text() != roto,
                   'registro': r.stderr[-3500:]}
        if Path(f'{d}/s.json').exists():
            informe['medidas'] = json.loads(Path(f'{d}/s.json').read_text())
        if Path(f'{d}/p.patch').exists():
            informe['parche'] = Path(f'{d}/p.patch').read_text()
            subprocess.run(['git', 'apply', f'{d}/p.patch'], cwd=copia, check=True)
            (copia / 'test/reservada_test.dart').write_text(RESERVADA)
            t = subprocess.run(['flutter', 'test', '--no-pub', 'test/reservada_test.dart',
                                'test/vector_math_test.dart'], cwd=copia,
                               capture_output=True, text=True, check=False)
            informe['reservadas'] = t.returncode == 0
    informe['original_intacto'] = huella(origen) == antes
    Path(salida).write_text(json.dumps(informe, ensure_ascii=False, indent=1))
    print(json.dumps({k: v for k, v in informe.items() if k != 'registro'},
                     ensure_ascii=False, indent=1))
    sys.exit(0 if informe.get('reservadas') and informe['original_intacto'] else 1)


if __name__ == '__main__':
    main()
