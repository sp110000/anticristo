// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/testigos/testigo_py.dart
//
// Programa que llama a una función del proyecto con un dato trampa y mira si ese
// dato llega, sin proteger, a una shell, a SQL, a eval, a pickle o a yaml. Los
// puntos peligrosos están sustituidos: no se ejecuta ninguna orden. Lo que no es
// del proyecto ni de la biblioteca estándar se finge, así que no hay que instalar
// nada. Corre en la misma copia aislada que las pruebas.

const testigoPy = r'''
import ast, asyncio, base64, builtins, importlib, importlib.abc, importlib.machinery
import importlib.util, inspect, itertools, json, os, pickle, sqlite3, subprocess, sys
import threading, time, types

FICHA, CASOS = json.loads(__DATOS__)
M = 'anticristo7f3a'
CARGAS = {
    'CWE-78': ['x; %s ;' % M, "x'; %s ;'" % M, 'x"; %s ;"' % M, '$(%s)' % M],
    'CWE-95': [M, "';%s;'" % M, '";%s;"' % M],
    'CWE-89': ["x' OR %s --" % M, 'x" OR %s --' % M, 'x OR %s' % M],
    'CWE-502': [M], 'CWE-20': [M],
}
SQL = {'execute', 'executemany', 'executescript', 'query', 'raw', 'text', 'read_sql', 'read_sql_query'}
RAIZ = os.getcwd()
es_archivo, es_carpeta = os.path.isfile, os.path.isdir
carga, cwe, archivo, golpes = M, '', '', []


def fuera(texto, codigo):
    """Está la marca fuera de comillas, donde se interpreta?"""
    comilla, i = '', 0
    while i < len(texto):
        c = texto[i]
        if texto.startswith(M, i):
            antes = texto[:i].rstrip(' ')
            if codigo == 'CWE-78':
                if comilla == "'":
                    pass
                elif antes.endswith(('$(', '`')) and not antes.endswith(('\\$(', '\\`')):
                    return True
                elif not comilla and (not antes or antes[-1] in ';|&(\n') and antes[-2:-1] != '\\':
                    return True
            elif not comilla:
                return True
            i += len(M)
            continue
        if codigo == 'CWE-89':
            if comilla and c == comilla:
                if texto[i + 1:i + 2] == comilla:
                    i += 1
                else:
                    comilla = ''
            elif not comilla and c in '\'"':
                comilla = c
        elif c == '\\' and comilla != ("'" if codigo == 'CWE-78' else '-'):
            i += 1
        elif comilla:
            if c == comilla:
                comilla = ''
        elif c in '\'"':
            comilla = c
        i += 1
    return False


def sumidero(tipo, texto, seguro=False):
    if tipo != cwe:
        return
    if isinstance(texto, (bytes, bytearray)):
        texto = bytes(texto).decode('utf-8', 'replace')
    texto = str(texto)
    f = sys._getframe(1)
    while f is not None:
        if os.path.abspath(f.f_code.co_filename) == archivo:
            mal = not seguro and M in texto
            if mal and tipo not in ('CWE-502', 'CWE-20'):
                mal = fuera(texto, tipo)
            golpes.append((f.f_lineno, mal, texto[:200], str(carga)))
            return
        f = f.f_back


class U(str):
    """Vale por cualquier cosa: texto con el dato trampa, conexión, petición."""
    def __new__(cls, nombre='', limpio=False):
        s = str.__new__(cls, 'a' if limpio else carga)
        s.nombre_, s.limpio_ = nombre, limpio
        return s

    def otro(self, nombre=''):
        return U(nombre, self.limpio_)

    def __getattr__(self, n):
        if n.startswith('__') or n in ('nombre_', 'limpio_'):
            raise AttributeError(n)
        return self.otro(n)

    def __call__(self, *a, **k):
        if self.nombre_ in SQL and a and isinstance(a[0], str):
            sumidero('CWE-89', a[0])
        if len(a) == 1 and not k and (inspect.isfunction(a[0]) or inspect.isclass(a[0])):
            return a[0]
        return self.otro()

    def __getitem__(self, k):
        return str.__getitem__(self, k) if isinstance(k, slice) else self.otro()

    def __mro_entries__(self, bases):
        return ()

    def __iter__(self):
        return iter([self.otro()])

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    async def __aenter__(self):
        return self

    async def __aexit__(self, *a):
        return False

    def __await__(self):
        if False:
            yield
        return self.otro()

    def __int__(self):
        return 1

    __index__ = __int__

    def __float__(self):
        return 1.0

    def __format__(self, spec):
        try:
            return str.__format__(self, spec)
        except ValueError:
            return format(1, spec)

    def __gt__(self, o):
        return True if isinstance(o, (int, float)) else str.__gt__(self, o)

    def __lt__(self, o):
        return False if isinstance(o, (int, float)) else str.__lt__(self, o)

    __ge__, __le__ = __gt__, __lt__


class Falso(types.ModuleType):
    __path__ = []

    def __getattr__(self, n):
        if n.startswith('__'):
            raise AttributeError(n)
        if self.__name__.split('.')[0] in ('yaml', 'ruamel') and n in ('load', 'load_all'):
            def load(datos='', Loader=None, *a, **k):
                sumidero('CWE-20', datos, 'Safe' in getattr(Loader, 'nombre_', ''))
                return U()
            return load
        return U(n)


class Fingidor(importlib.abc.MetaPathFinder, importlib.abc.Loader):
    def find_spec(self, nombre, ruta=None, destino=None):
        raiz = nombre.split('.')[0]
        if raiz in sys.stdlib_module_names or raiz == '__main__' or any(
                es_carpeta(os.path.join(d or '.', raiz)) or es_archivo(os.path.join(d or '.', raiz + '.py'))
                for d in sys.path[:4]):
            return None
        return importlib.machinery.ModuleSpec(nombre, self, is_package=True)

    def create_module(self, spec):
        return Falso(spec.name)

    def exec_module(self, m):
        pass


def salida_de(k):
    texto = k.get('text') or k.get('universal_newlines') or k.get('encoding')
    return '1' if texto else b'1'


def orden(cmd, k):
    if isinstance(cmd, (list, tuple)):
        c = [str(x) for x in cmd]
        if len(c) > 2 and os.path.basename(c[0]) in ('sh', 'bash', 'zsh', 'dash', 'cmd') and c[1] in ('-c', '-lc', '/c'):
            sumidero('CWE-78', c[2])
        else:
            sumidero('CWE-78', c[0] if k.get('shell') and c else ' '.join(c), not k.get('shell'))
    else:
        sumidero('CWE-78', cmd, not k.get('shell'))


class Popen:
    def __init__(self, args, *a, **k):
        orden(args, k)
        self.args, self.returncode, self.pid, self.k = args, 0, 1, k
        self.stdin = self.stdout = self.stderr = U('', True)

    def communicate(self, *a, **k):
        return salida_de(self.k), salida_de(self.k)

    def wait(self, *a, **k):
        return 0

    poll = wait

    def kill(self):
        pass

    terminate = kill

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


def run(args, *a, **k):
    orden(args, k)
    return subprocess.CompletedProcess(args, 0, salida_de(k), salida_de(k))


def con_shell(cmd, valor):
    sumidero('CWE-78', cmd)
    return valor


async def asincrona(cmd, *a, **k):
    sumidero('CWE-78', cmd)
    return U('', True)


def codigo(texto='', *a, **k):
    sumidero('CWE-95', texto)
    return 1


def deserializa(datos=b'', *a, **k):
    sumidero('CWE-502', datos)
    return U()


subprocess.Popen, subprocess.run = Popen, run
subprocess.call = subprocess.check_call = lambda a, *b, **k: (orden(a, k), 0)[1]
subprocess.check_output = lambda a, *b, **k: (orden(a, k), salida_de(k))[1]
subprocess.getoutput = lambda c, **k: con_shell(c, '1')
subprocess.getstatusoutput = lambda c, **k: con_shell(c, (0, '1'))
os.system = lambda c: con_shell(c, 0)
os.popen = lambda c, *a, **k: con_shell(c, U('', True))
asyncio.create_subprocess_shell = asincrona
pickle.loads = pickle.load = deserializa
sqlite3.connect = lambda *a, **k: U('conexion')
base64.b64decode = base64.urlsafe_b64decode = lambda d, *a, **k: d.encode() if isinstance(d, str) else d
time.sleep = lambda *a: None
PROPIOS = {
    'eval': codigo, 'exec': codigo,
    'open': lambda *a, **k: U('', True), 'input': lambda *a: U(),
}


def caminar(cuerpo, linea, prefijo=''):
    """Función más externa que contiene la línea: `f`, `Clase.metodo` o ''."""
    for n in cuerpo:
        if not (getattr(n, 'lineno', 0) <= linea <= (getattr(n, 'end_lineno', 0) or 0)):
            continue
        if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef)):
            return prefijo + n.name
        if isinstance(n, ast.ClassDef):
            return caminar(n.body, linea, prefijo + n.name + '.')
        dentro = [x for c in ('body', 'orelse', 'finalbody') for x in getattr(n, c, [])]
        for h in getattr(n, 'handlers', []):
            dentro += h.body
        return caminar(dentro, linea, prefijo) if dentro else ''
    return ''


def sentencia(arbol, linea):
    """Primera y última línea de la sentencia que contiene la línea."""
    mejor = (linea, linea)
    ancho = 10 ** 9
    for n in ast.walk(arbol):
        if isinstance(n, ast.stmt) and n.lineno <= linea <= n.end_lineno and n.end_lineno - n.lineno < ancho:
            mejor, ancho = (n.lineno, n.end_lineno), n.end_lineno - n.lineno
    return mejor


def variables(arbol, desde):
    """Nombres que recibe la sentencia que empieza en esa línea (`sql = …`)."""
    out = set()
    for n in ast.walk(arbol):
        if isinstance(n, (ast.Assign, ast.AugAssign, ast.AnnAssign)) and n.lineno == desde:
            for t in getattr(n, 'targets', None) or [n.target]:
                out |= {x.id for x in ast.walk(t) if isinstance(x, ast.Name)}
    return out


def usa(arbol, linea, nombres):
    a, b = sentencia(arbol, linea)
    return any(isinstance(n, ast.Name) and n.id in nombres and a <= n.lineno <= b for n in ast.walk(arbol))


modulos = {}


def cargar(ruta):
    if ruta in modulos:
        return modulos[ruta]
    dir_ = os.path.dirname(os.path.join(RAIZ, ruta))
    sys.path[:] = [RAIZ, dir_, os.path.join(RAIZ, 'src'), os.path.join(RAIZ, 'lib')] + sys.path_base
    partes = ruta[:-3].split('/')
    nombre = '.'.join(partes[:-1] if partes[-1] == '__init__' and len(partes) > 1 else partes)
    if not all(p.isidentifier() for p in nombre.split('.')):
        nombre = 'proyecto_bajo_prueba'
    spec = importlib.util.spec_from_file_location(nombre, os.path.join(RAIZ, ruta))
    m = importlib.util.module_from_spec(spec)
    m.__dict__.update(PROPIOS)
    sys.modules[nombre] = m
    spec.loader.exec_module(m)
    m.__dict__.update({k: v for k, v in PROPIOS.items() if k not in m.__dict__})
    modulos[ruta] = m
    return m


def llamar(f):
    try:
        ps = list(inspect.signature(f).parameters.values())
    except (TypeError, ValueError):
        ps = []
    a, k = [], {}
    for p in ps:
        if p.kind in (p.POSITIONAL_ONLY, p.POSITIONAL_OR_KEYWORD):
            a.append(U(p.name))
        elif p.kind == p.KEYWORD_ONLY:
            k[p.name] = U(p.name)
    r = f(*a, **k)
    if inspect.iscoroutine(r):
        r = asyncio.run(r)
    if inspect.isgenerator(r):
        r = list(itertools.islice(r, 50))
    return r


def ejecutar(ruta, nombre):
    if not nombre:
        import runpy
        sys.argv = [ruta] + [U() for _ in range(6)]
        dir_ = os.path.dirname(os.path.join(RAIZ, ruta))
        sys.path[:] = [RAIZ, dir_] + sys.path_base
        return runpy.run_path(os.path.join(RAIZ, ruta), init_globals=dict(PROPIOS), run_name='__main__')
    m = cargar(ruta)
    if '.' not in nombre:
        return llamar(getattr(m, nombre))
    *clases, metodo = nombre.split('.')
    c = m
    for x in clases:
        c = getattr(c, x)
    doble = type(c.__name__, (c,), {'__getattr__': lambda s, n: U(n)})
    try:
        o = object.__new__(doble)
        ps = list(inspect.signature(c.__init__).parameters.values())[1:]
        c.__init__(o, *[U(p.name) for p in ps if p.kind in (p.POSITIONAL_ONLY, p.POSITIONAL_OR_KEYWORD)])
    except BaseException:
        o = object.__new__(doble)
    return llamar(getattr(o, metodo))


def intento(ruta, nombre, caja):
    try:
        ejecutar(ruta, nombre)
    except BaseException as e:
        caja.append(e)


def probar(caso):
    global carga, cwe, archivo, golpes
    ruta, linea, cwe = caso['archivo'], caso['linea'], caso['cwe']
    archivo = os.path.join(RAIZ, ruta)
    try:
        arbol = ast.parse(open(archivo, encoding='utf-8').read())
    except (OSError, SyntaxError) as e:
        return {'estado': 'rota', 'texto': str(e)[:200]}
    nombre = caso['funcion'] if caso['funcion'] is not None else caminar(arbol.body, linea)
    desde, hasta = sentencia(arbol, linea) if linea else (0, 10 ** 9)
    nombres = variables(arbol, desde) if linea else set()
    visto, error, todos = None, None, []
    for carga in CARGAS[cwe]:
        golpes, caja = [], []
        modulos.clear()
        h = threading.Thread(target=intento, args=(ruta, nombre, caja), daemon=True)
        h.start()
        h.join(3)
        if h.is_alive():
            caja.append(TimeoutError('no termina'))
        for l, mal, texto, dato in golpes:
            if not desde <= l <= hasta and not (l > hasta and nombres and usa(arbol, l, nombres)):
                continue
            if mal and not linea:
                if [l, texto, dato] not in todos and len(todos) < 60:
                    todos.append([l, texto, dato])
                continue
            if mal:
                return {'estado': 'dispara', 'funcion': nombre, 'linea': l, 'texto': texto, 'dato': dato,
                        'desde': desde, 'hasta': hasta}
            visto = {'estado': 'protegida', 'funcion': nombre, 'linea': l, 'texto': texto, 'dato': dato,
                     'desde': desde}
        error = caja[0] if caja else error
    if todos:
        return {'estado': 'dispara', 'funcion': nombre, 'golpes': todos}
    if isinstance(error, (NameError, ImportError)) or (
            linea == 0 and isinstance(error, (AttributeError, TimeoutError))):
        return {'estado': 'rota', 'funcion': nombre, 'texto': '%s: %s' % (type(error).__name__, str(error)[:200])}
    return visto or {'estado': 'noLlega', 'funcion': nombre, 'desde': desde,
                     'texto': '' if error is None else '%s: %s' % (type(error).__name__, str(error)[:200])}


if __name__ == '__main__':
    sys.path_base = list(sys.path)
    sys.meta_path.insert(0, Fingidor())
    pantalla, sys.stdout, sys.stderr = sys.stdout, open(os.devnull, 'w'), open(os.devnull, 'w')
    os.path.exists = os.path.isfile = lambda r: True
    os.path.isdir = lambda r: es_carpeta(r) or M in str(r)
    for i, c in enumerate(CASOS):
        try:
            r = probar(c)
        except BaseException as e:
            r = {'estado': 'noLlega', 'texto': '%s: %s' % (type(e).__name__, str(e)[:200])}
        pantalla.write('\n' + FICHA + json.dumps([i, r]) + '\n')
        pantalla.flush()
    os._exit(0)
''';
