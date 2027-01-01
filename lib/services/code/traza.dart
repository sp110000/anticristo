// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/traza.dart
//
// Dónde está lo que hay que cambiar, preguntando al programa y no a las palabras: «los
// microsegundos» pueden llamarse `u` en el código. Se ejecutan las pruebas del proyecto
// y las llamadas que escribe la persona en el encargo, y se mira por qué líneas pasa
// cada una. Una línea cuenta más cuanto más pasan por ella las que se parecen al encargo
// y menos las demás (Ochiai, de localización de fallos).
//
// El guion corre aislado, como las pruebas, y solo devuelve líneas con su nota.
import 'dart:convert';

/// [calor]: archivo → texto de la línea → nota de 0 a 1. [dan]: qué da hoy cada llamada
/// del encargo, con la línea en la que falla si falla.
typedef ResultadoTraza = ({Map<String, Map<String, double>> calor, List<String> dan});

abstract final class Traza {
  static final _llamada = RegExp(r'(?<![\w.])([A-Za-z_]\w*)\(');
  static final _literales = RegExp(
      r'''^(?:\s|,|=|[A-Za-z_]\w*\s*=(?!=)|"[^"\n]*"|'[^'\n]*'|[-+]?\d[\d._]*(?:e[-+]?\d+)?|True|False|None|[()\[\]{}:])*$''');

  /// Llamadas del encargo con los datos escritos: `parse('{:ti}', '2023…')`.
  static List<String> llamadas(String encargo) {
    final out = <String>{};
    for (final m in _llamada.allMatches(encargo)) {
      var i = m.end, nivel = 1;
      String? q;
      for (; i < encargo.length && nivel > 0 && encargo[i] != '\n'; i++) {
        final c = encargo[i];
        if (q != null) {
          if (c == q) q = null;
        } else if (c == '"' || c == "'") {
          q = c;
        } else if (c == '(') {
          nivel++;
        } else if (c == ')') {
          nivel--;
        }
      }
      if (nivel > 0) continue;
      final dentro = encargo.substring(m.end, i - 1);
      if (dentro.trim().isNotEmpty && _literales.hasMatch(dentro)) out.add(encargo.substring(m.start, i));
    }
    return out.take(8).toList();
  }

  static const _marca = '§LILI§';

  /// Para `LocalRepo.guionPython`. No escribe nada en el proyecto.
  static String guion(String encargo) => _guion
      .replaceFirst('__ENCARGO__', jsonEncode(jsonEncode(encargo)))
      .replaceFirst('__LLAMADAS__', jsonEncode(jsonEncode(llamadas(encargo))))
      .replaceFirst('__MARCA__', _marca);

  /// Lo que ha salido de [guion]; `null` si no ha llegado a terminar.
  static ResultadoTraza? leer(String salida, String? Function(String ruta) texto) {
    final i = salida.lastIndexOf(_marca);
    if (i < 0) return null;
    final Object? d;
    try {
      d = jsonDecode(salida.substring(i + _marca.length).split('\n').first);
    } on FormatException {
      return null;
    }
    if (d is! Map) return null;
    String? linea(String ruta, int n) {
      final l = texto(ruta)?.split('\n');
      return l == null || n < 1 || n > l.length ? null : l[n - 1].trim();
    }

    final calor = <String, Map<String, double>>{}, dan = <String>[];
    for (final x in d['lineas'] as List? ?? const []) {
      if (x case [final String ruta, final int n, final num nota]) {
        final t = linea(ruta, n);
        if (t == null || t.length < 2) continue;
        final m = calor[ruta] ??= {};
        if ((m[t] ?? 0) < nota) m[t] = nota.toDouble();
      }
    }
    for (final x in d['dan'] as List? ?? const []) {
      if (x case [final String llama, final String da, final String ruta, final int n]) {
        final t = linea(ruta, n);
        dan.add('$llama → $da${t == null ? '' : ' (en $ruta, línea $n: $t)'}');
      }
    }
    return (calor: calor, dan: dan);
  }

  static const _guion = r'''
import importlib, inspect, io, json, math, os, re, sys, time
R = os.path.realpath(os.getcwd())
for d in ('tests', 'test', 'src', '.'):
    if os.path.isdir(d):
        sys.path.insert(0, os.path.join(R, d) if d != '.' else R)
ENCARGO = json.loads(__ENCARGO__)
LLAMADAS = json.loads(__LLAMADAS__)
FIN = time.time() + 20
VISTO = {}
PRUEBA = re.compile(r'(^|/)(tests?/|test_|conftest)|_test\.py$')
ruta = {}

def mia(n):
    if n not in ruta:
        r = os.path.realpath(n)
        r = r[len(R) + 1:] if r.startswith(R + os.sep) else ''
        ruta[n] = '' if PRUEBA.search(r) or r.startswith('lili_testigo') or 'site-packages' in r else r
    return ruta[n]

class Mira:
    def __init__(self, nombre, texto):
        self.n, self.t, self.v = nombre, texto, set()
    def __enter__(self):
        v = self.v
        def linea(f, e, a):
            if e == 'line':
                v.add((mia(f.f_code.co_filename), f.f_lineno))
            return linea
        def entra(f, e, a):
            return linea if mia(f.f_code.co_filename) else None
        if time.time() < FIN:
            sys.settrace(entra)
    def __exit__(self, *_):
        sys.settrace(None)
        if self.v:
            VISTO[self.n] = (self.t, self.v)

def fuente(f):
    try:
        return inspect.getsource(f)
    except Exception:
        return ''

real, sys.stdout = sys.stdout, io.StringIO()
err, sys.stderr = sys.stderr, io.StringIO()
try:
    try:
        import pytest
    except ImportError:
        pytest = None
    if pytest:
        class Oye:
            @pytest.hookimpl(hookwrapper=True)
            def pytest_runtest_call(self, item):
                f = getattr(item, 'function', None)
                p = getattr(getattr(item, 'callspec', None), 'params', '')
                with Mira(item.nodeid, fuente(f) + ' ' + repr(p)):
                    yield
            def pytest_runtest_setup(self, item):
                if time.time() > FIN:
                    pytest.exit('tiempo')
        pytest.main(['-q', '-p', 'no:cacheprovider'], plugins=[Oye()])
    else:
        import unittest
        def todas(s):
            for t in s:
                if isinstance(t, unittest.TestSuite):
                    yield from todas(t)
                else:
                    yield t
        s = unittest.defaultTestLoader.discover('tests' if os.path.isdir('tests') else '.')
        for t in todas(s):
            if time.time() > FIN:
                break
            with Mira(t.id(), fuente(getattr(t, getattr(t, '_testMethodName', ''), None))):
                t.run(unittest.TestResult())
except BaseException:
    sys.settrace(None)

PROPIAS, DAN = [], []
try:
    modulos = []
    for d, ds, fs in os.walk(R):
        ds[:] = [x for x in ds if not x.startswith(('.', '__')) and x not in ('node_modules', 'site-packages', 'venv')]
        for f in fs:
            r = os.path.join(d, f)[len(R) + 1:]
            if f.endswith('.py') and not PRUEBA.search(r) and not r.startswith(('lili_testigo', 'setup.py')):
                modulos.append(r)
    for c in LLAMADAS:
        n = c.split('(')[0]
        for r in modulos[:400]:
            if not re.search(r'^(?:async )?(?:def|class) ' + n + r'\b', open(r, encoding='utf-8', errors='replace').read(), re.M):
                continue
            m = re.sub(r'^src/', '', r)[:-3].replace('/', '.')
            m = re.sub(r'\.__init__$', '', m)
            try:
                mod = importlib.import_module(m)
                with Mira('§' + c, c):
                    da = repr(eval(c, vars(mod).copy()))
                DAN.append([c, da[:200], '', 0])
            except BaseException as e:
                sys.settrace(None)
                f, sitio = e.__traceback__, ('', 0)
                while f:
                    if mia(f.tb_frame.f_code.co_filename):
                        sitio = (mia(f.tb_frame.f_code.co_filename), f.tb_lineno)
                    f = f.tb_next
                DAN.append([c, (type(e).__name__ + ': ' + str(e))[:200], *sitio])
            if '§' + c in VISTO:
                PROPIAS.append('§' + c)
            break
except BaseException:
    sys.settrace(None)
sys.stdout, sys.stderr = real, err

pal = lambda s: re.findall(r'%[A-Za-z]|\{:?[^{}\s]{1,12}\}|[a-z0-9]{3,}|\b[a-zA-Z]\b(?=\W)', s)
q = set(pal(ENCARGO))
T = {k: pal(k + ' ' + t) for k, (t, _) in VISTO.items() if k not in PROPIAS}
N = len(T)
C = {k: set(v) for k, v in T.items()}
idf = {a: math.log(1 + (N - d + .5) / (d + .5)) for a in q for d in [sum(a in c for c in C.values())]}
W = {k: sum(idf[a] for a in q if a in C[k]) / (1 + .25 * math.log(1 + len(T[k]) / 50)) for k in T}
mejores = sorted((k for k in W if W[k] > 0), key=lambda k: -W[k])[:6]
alto = max([W[k] for k in mejores], default=1.0)
peso = {k: W[k] for k in mejores}
peso.update({k: 2 * alto for k in PROPIAS})
pasan, suma = {}, {}
for k, (_, v) in VISTO.items():
    for l in v:
        pasan[l] = pasan.get(l, 0) + 1
        if k in peso:
            suma[l] = suma.get(l, 0) + peso[k]
total = sum(peso.values()) or 1
nota = {l: s / math.sqrt(total * pasan[l]) for l, s in suma.items()}
tope = max(nota.values(), default=1)
print('\n__MARCA__' + json.dumps({'dan': DAN, 'lineas': [[r, l, round(n / tope, 3)] for (r, l), n in
      sorted(nota.items(), key=lambda x: -x[1])[:400]]}))
''';
}
