// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/mini_jinja.dart
//
// Intérprete del subconjunto de Jinja2 que usan las plantillas de chat de los
// GGUF. Sin dependencias, sin acceso a archivos y sin forma de ejecutar nada:
// recibe datos y devuelve texto. Se compara con Jinja2 sobre las plantillas
// que trae llama.cpp (`test/plantilla_jinja_test.dart`).

import 'dart:convert';

class JinjaError implements Exception {
  final String mensaje;
  const JinjaError(this.mensaje);
  @override
  String toString() => 'JinjaError: $mensaje';
}

/// Variable no definida: se imprime vacía y es falsa.
class _Nada {
  const _Nada();
}

const _nada = _Nada();

class _Corte implements Exception {
  final bool sigue;
  const _Corte(this.sigue);
}

typedef _Expr = Object? Function(_Ambito);
typedef _Nodo = void Function(_Ambito, StringBuffer);
typedef _Fn = Object? Function(List<Object?> args, Map<String, Object?> kw);

class _Ambito {
  final _Ambito? padre;
  final Map<String, Object?> v = {};
  _Ambito([this.padre]);
  _Ambito get raiz => padre?.raiz ?? this;

  Object? leer(String n) {
    for (_Ambito? a = this; a != null; a = a.padre) {
      if (a.v.containsKey(n)) return a.v[n];
    }
    return _globales[n] ?? _nada;
  }
}

class _Tok {
  final String tipo, valor; // tipo: texto, ini, fin, nombre, cadena, num, op
  const _Tok(this.tipo, this.valor);
}

class MiniJinja {
  final _Nodo _raiz;
  MiniJinja._(this._raiz);

  factory MiniJinja(String fuente) => MiniJinja._(_Parser(_lexer(fuente)).todo());

  /// Tope de pasos: una plantilla maliciosa no puede colgar la app.
  static const _maxPasos = 2000000;
  static int _pasos = 0;
  static void _paso() {
    if (++_pasos > _maxPasos) throw const JinjaError('plantilla demasiado larga');
  }

  String render(Map<String, Object?> datos) {
    _pasos = 0;
    final b = StringBuffer();
    _raiz(_Ambito()..v.addAll(datos), b);
    return b.toString();
  }

  // ─────────────────────────────── Léxico ────────────────────────────────

  static final _token = RegExp(
      r"""\s*(?:([A-Za-z_]\w*)|(\d+\.\d+|\d+)|('(?:[^'\\]|\\[\s\S])*'|"(?:[^"\\]|\\[\s\S])*")|(\*\*|//|==|!=|<=|>=|[-+*/%~<>=()\[\]{},.:|]))""");

  static List<_Tok> _lexer(String f) {
    f = f.replaceAll('\r\n', '\n');
    if (f.endsWith('\n')) f = f.substring(0, f.length - 1);
    final out = <_Tok>[];
    final marca = RegExp(r'\{%|\{\{|\{#');
    var i = 0;
    var recorta = false; // «-» del cierre anterior
    var quitaSalto = false; // trim_blocks
    while (i < f.length) {
      final m = marca.firstMatch(f.substring(i));
      final fin = m == null ? f.length : i + m.start;
      var texto = f.substring(i, fin);
      if (recorta) {
        texto = texto.trimLeft();
      } else if (quitaSalto && texto.startsWith('\n')) {
        texto = texto.substring(1);
      }
      if (m == null) {
        out.add(_Tok('texto', texto));
        break;
      }
      final abre = m[0]!;
      var p = fin + 2;
      final signo = p < f.length ? f[p] : '';
      if (signo == '-') {
        texto = texto.trimRight();
        p++;
      } else if (signo == '+' && abre != '{{') {
        p++;
      } else if (abre != '{{') {
        // lstrip_blocks: espacios desde el principio de la línea.
        final salto = texto.lastIndexOf('\n');
        final cola = texto.substring(salto + 1);
        if (cola.trim().isEmpty && (salto >= 0 || i == 0 || quitaSalto && f[i] == '\n')) {
          texto = texto.substring(0, salto + 1);
        }
      }
      if (texto.isNotEmpty) out.add(_Tok('texto', texto));
      if (abre == '{#') {
        final c = f.indexOf('#}', p);
        if (c < 0) throw const JinjaError('comentario sin cerrar');
        recorta = f[c - 1] == '-' && c - 1 >= p;
        quitaSalto = true;
        i = c + 2;
        continue;
      }
      out.add(_Tok('ini', abre));
      final cierre = abre == '{%' ? '%}' : '}}';
      var nivel = 0;
      while (true) {
        final r = RegExp(r'\s*').matchAsPrefix(f, p)!;
        p = r.end;
        if (nivel == 0) {
          if (f.startsWith('-$cierre', p)) {
            recorta = true;
            p += 3;
            break;
          }
          if (f.startsWith(cierre, p)) {
            recorta = false;
            p += 2;
            break;
          }
          if (f.startsWith('+$cierre', p)) {
            recorta = false;
            p += 3;
            break;
          }
        }
        final t = _token.matchAsPrefix(f, p);
        if (t == null) {
          throw JinjaError('símbolo inesperado: '
              '${f.substring(p, p + 12 > f.length ? f.length : p + 12)}');
        }
        if (t[1] != null) {
          out.add(_Tok('nombre', t[1]!));
        } else if (t[2] != null) {
          out.add(_Tok('num', t[2]!));
        } else if (t[3] != null) {
          out.add(_Tok('cadena', _escapes(t[3]!)));
        } else {
          final o = t[4]!;
          if ('([{'.contains(o)) nivel++;
          if (')]}'.contains(o)) nivel--;
          out.add(_Tok('op', o));
        }
        p = t.end;
      }
      out.add(_Tok('fin', abre));
      quitaSalto = abre == '{%';
      i = p;
    }
    return out;
  }

  static String _escapes(String s) => s
      .substring(1, s.length - 1)
      .replaceAllMapped(
          RegExp(r'\\(?:u([0-9a-fA-F]{4})|x([0-9a-fA-F]{2})|([\s\S]))'), (m) {
        final h = m[1] ?? m[2];
        if (h != null) return String.fromCharCode(int.parse(h, radix: 16));
        return switch (m[3]) {
          'n' => '\n',
          't' => '\t',
          'r' => '\r',
          '0' => '\x00',
          '\n' => '',
          "'" || '"' || r'\' => m[3]!,
          _ => m[0]!,
        };
      });
}

// ─────────────────────────────── Sintaxis ────────────────────────────────

class _Parser {
  final List<_Tok> t;
  int i = 0;
  _Parser(this.t);

  _Tok get _ya => i < t.length ? t[i] : const _Tok('eof', '');
  bool _es(String tipo, [String? v]) =>
      _ya.tipo == tipo && (v == null || _ya.valor == v);
  bool _come(String tipo, String v) {
    if (!_es(tipo, v)) return false;
    i++;
    return true;
  }

  String _pide(String tipo, [String? v]) {
    if (!_es(tipo, v)) {
      throw JinjaError('se esperaba ${v ?? tipo} y hay «${_ya.valor}»');
    }
    return t[i++].valor;
  }

  bool _op(String v) => _come('op', v);
  bool _pal(String v) => _come('nombre', v);

  _Nodo todo() {
    final n = _bloque(const {});
    if (_ya.tipo != 'eof') throw JinjaError('sobra «${_ya.valor}»');
    return n;
  }

  /// Nodos hasta una etiqueta de [fines], que queda sin consumir.
  _Nodo _bloque(Set<String> fines) {
    final l = <_Nodo>[];
    while (_ya.tipo != 'eof') {
      if (_es('texto')) {
        final s = t[i++].valor;
        l.add((_, b) => b.write(s));
      } else if (_es('ini', '{{')) {
        i++;
        final e = _tuplaOExpr();
        _pide('fin');
        l.add((a, b) => b.write(_texto(e(a))));
      } else {
        if (i + 1 < t.length && fines.contains(t[i + 1].valor)) break;
        i++;
        l.add(_sentencia(_pide('nombre')));
      }
    }
    return (a, b) {
      for (final n in l) {
        MiniJinja._paso();
        n(a, b);
      }
    };
  }

  void _cierra(String nombre) {
    _pide('ini');
    _pide('nombre', nombre);
    if (_es('nombre')) i++; // {% endblock nombre %}
    _pide('fin');
  }

  _Nodo _sentencia(String s) {
    switch (s) {
      case 'if':
        final ramas = <(_Expr, _Nodo)>[];
        _Nodo? sino;
        var c = _tuplaOExpr();
        _pide('fin');
        while (true) {
          ramas.add((c, _bloque(const {'elif', 'else', 'endif'})));
          _pide('ini');
          final k = _pide('nombre');
          if (k == 'elif') {
            c = _tuplaOExpr();
            _pide('fin');
            continue;
          }
          _pide('fin');
          if (k == 'else') {
            sino = _bloque(const {'endif'});
            _cierra('endif');
          }
          break;
        }
        return (a, b) {
          for (final (c, n) in ramas) {
            if (_verdad(c(a))) return n(a, b);
          }
          sino?.call(a, b);
        };
      case 'for':
        return _para();
      case 'set':
        return _asigna();
      case 'macro':
        final nombre = _pide('nombre');
        final fn = _macro('endmacro');
        return (a, _) => a.v[nombre] = fn(a);
      case 'call':
        _Expr? params;
        if (_es('op', '(')) params = null;
        final conArgs = _es('op', '(');
        final guarda = i;
        if (conArgs) {
          // {% call(x) macro() %}: los parámetros se leen con el cuerpo.
          var n = 0;
          do {
            if (_es('op', '(')) n++;
            if (_es('op', ')')) n--;
            i++;
          } while (n > 0);
        }
        final llamada = _expr();
        final fin = i;
        _pide('fin');
        final cuerpo = _bloque(const {'endcall'});
        _cierra('endcall');
        final tras = i;
        List<(String, _Expr?)> ps = const [];
        if (conArgs) {
          i = guarda;
          ps = _parametros();
          i = tras;
        }
        assert(fin <= tras && params == null);
        return (a, b) {
          final h = _Ambito(a);
          h.v['caller'] = _hazMacro(ps, cuerpo, a);
          b.write(_texto(llamada(h)));
        };
      case 'filter':
        // El valor de entrada es el bloque.
        Object? dentro;
        final e = _filtros((_) => dentro, primero: true);
        _pide('fin');
        final cuerpo = _bloque(const {'endfilter'});
        _cierra('endfilter');
        return (a, b) {
          final x = StringBuffer();
          cuerpo(a, x);
          dentro = x.toString();
          b.write(_texto(e(a)));
        };
      case 'break':
      case 'continue':
        _pide('fin');
        return (_, __) => throw _Corte(s == 'continue');
      case 'generation':
      case 'endgeneration':
        _pide('fin');
        return (_, __) {};
      case 'do':
        final e = _expr();
        _pide('fin');
        return (a, _) => e(a);
      default:
        throw JinjaError('etiqueta no admitida: $s');
    }
  }

  List<(String, _Expr?)> _parametros() {
    final ps = <(String, _Expr?)>[];
    _pide('op', '(');
    while (!_op(')')) {
      final n = _pide('nombre');
      ps.add((n, _op('=') ? _expr() : null));
      _op(',');
    }
    return ps;
  }

  _Fn Function(_Ambito) _macro(String fin) {
    final ps = _parametros();
    _pide('fin');
    final cuerpo = _bloque({fin});
    _cierra(fin);
    return (a) => _hazMacro(ps, cuerpo, a);
  }

  static _Fn _hazMacro(List<(String, _Expr?)> ps, _Nodo cuerpo, _Ambito def) =>
      (args, kw) {
        MiniJinja._paso();
        final a = _Ambito(def);
        for (var k = 0; k < ps.length; k++) {
          final (n, d) = ps[k];
          a.v[n] = k < args.length
              ? args[k]
              : kw.containsKey(n)
                  ? kw[n]
                  : d == null
                      ? _nada
                      : d(a);
        }
        if (kw.containsKey('caller')) a.v['caller'] = kw['caller'];
        final b = StringBuffer();
        cuerpo(a, b);
        return b.toString();
      };

  List<String> _nombres() {
    final par = _op('(');
    final l = [_pide('nombre')];
    while (_op(',')) {
      l.add(_pide('nombre'));
    }
    if (par) _pide('op', ')');
    return l;
  }

  static void _reparte(_Ambito a, List<String> n, Object? v) {
    if (n.length == 1) {
      a.v[n[0]] = v;
      return;
    }
    final l = _lista(v);
    if (l.length != n.length) throw const JinjaError('reparto desigual');
    for (var k = 0; k < n.length; k++) {
      a.v[n[k]] = l[k];
    }
  }

  _Nodo _para() {
    final nombres = _nombres();
    _pide('nombre', 'in');
    final de = _tuplaOExpr(sinSi: true);
    final si = _pal('if') ? _expr() : null;
    _pal('recursive');
    _pide('fin');
    final cuerpo = _bloque(const {'endfor', 'else'});
    _Nodo? sino;
    _pide('ini');
    if (_pide('nombre') == 'else') {
      _pide('fin');
      sino = _bloque(const {'endfor'});
      _cierra('endfor');
    } else {
      _pide('fin');
    }
    return (a, b) {
      var l = _lista(de(a));
      if (si != null) {
        l = [
          for (final x in l)
            if (_verdad(si(_Ambito(a)..v.addAll(() {
              final h = _Ambito();
              _reparte(h, nombres, x);
              return h.v;
            }()))))
              x
        ];
      }
      if (l.isEmpty) return sino?.call(a, b);
      final n = l.length;
      for (var k = 0; k < n; k++) {
        final h = _Ambito(a);
        _reparte(h, nombres, l[k]);
        h.v['loop'] = <String, Object?>{
          'index': k + 1,
          'index0': k,
          'revindex': n - k,
          'revindex0': n - k - 1,
          'first': k == 0,
          'last': k == n - 1,
          'length': n,
          'previtem': k == 0 ? _nada : l[k - 1],
          'nextitem': k == n - 1 ? _nada : l[k + 1],
          'cycle': (List<Object?> x, Map<String, Object?> _) => x[k % x.length],
        };
        try {
          cuerpo(h, b);
        } on _Corte catch (c) {
          if (!c.sigue) break;
        }
      }
    };
  }

  _Nodo _asigna() {
    final primero = _pide('nombre');
    if (_op('.')) {
      final campo = _pide('nombre');
      _pide('op', '=');
      final e = _tuplaOExpr();
      _pide('fin');
      return (a, _) {
        final o = a.leer(primero);
        if (o is! Map) throw JinjaError('$primero no es un espacio de nombres');
        o[campo] = e(a);
      };
    }
    final nombres = [primero];
    while (_op(',')) {
      nombres.add(_pide('nombre'));
    }
    if (_op('=')) {
      final e = _tuplaOExpr();
      _pide('fin');
      return (a, _) => _reparte(a, nombres, e(a));
    }
    // {% set x %}…{% endset %}
    Object? dentro;
    final filtro = _es('op', '|') ? _filtros((_) => dentro) : null;
    _pide('fin');
    final cuerpo = _bloque(const {'endset'});
    _cierra('endset');
    return (a, _) {
      final x = StringBuffer();
      cuerpo(_Ambito(a), x);
      dentro = x.toString();
      a.v[primero] = filtro == null ? dentro : filtro(a);
    };
  }

  // ───────────────────────────── Expresiones ─────────────────────────────

  _Expr _tuplaOExpr({bool sinSi = false}) {
    final e = sinSi ? _o() : _expr();
    if (!_es('op', ',')) return e;
    final l = [e];
    while (_op(',')) {
      if (_es('fin')) break;
      l.add(sinSi ? _o() : _expr());
    }
    return (a) => [for (final x in l) x(a)];
  }

  _Expr _expr() {
    var e = _o();
    while (_pal('if')) {
      final si = e;
      final c = _o();
      final no = _pal('else') ? _expr() : null;
      e = (a) => _verdad(c(a)) ? si(a) : no == null ? _nada : no(a);
    }
    return e;
  }

  _Expr _o() {
    var e = _y();
    while (_pal('or')) {
      final x = e, y = _y();
      e = (a) {
        final v = x(a);
        return _verdad(v) ? v : y(a);
      };
    }
    return e;
  }

  _Expr _y() {
    var e = _no();
    while (_pal('and')) {
      final x = e, y = _no();
      e = (a) {
        final v = x(a);
        return _verdad(v) ? y(a) : v;
      };
    }
    return e;
  }

  _Expr _no() {
    if (_pal('not')) {
      final e = _no();
      return (a) => !_verdad(e(a));
    }
    return _compara();
  }

  _Expr _compara() {
    final primero = _suma();
    final resto = <(String, _Expr)>[];
    while (true) {
      String? op;
      for (final o in const ['==', '!=', '<=', '>=', '<', '>']) {
        if (_op(o)) {
          op = o;
          break;
        }
      }
      if (op == null && _pal('in')) op = 'in';
      if (op == null && _es('nombre', 'not') && t[i + 1].valor == 'in') {
        i += 2;
        op = 'no-in';
      }
      if (op == null) break;
      resto.add((op, _suma()));
    }
    if (resto.isEmpty) return primero;
    return (a) {
      var izq = primero(a);
      for (final (op, e) in resto) {
        final der = e(a);
        final ok = switch (op) {
          '==' => _igual(izq, der),
          '!=' => !_igual(izq, der),
          'in' => _dentro(izq, der),
          'no-in' => !_dentro(izq, der),
          _ => _orden(op, izq, der),
        };
        if (!ok) return false;
        izq = der;
      }
      return true;
    };
  }

  _Expr _suma() {
    var e = _une();
    while (_es('op', '+') || _es('op', '-')) {
      final op = t[i++].valor;
      final x = e, y = _une();
      e = (a) {
        final p = x(a), q = y(a);
        if (op == '+') {
          if (p is String && q is String) return p + q;
          if (p is List && q is List) return [...p, ...q];
        }
        if (p is num && q is num) return op == '+' ? p + q : p - q;
        throw JinjaError('no se puede operar $op');
      };
    }
    return e;
  }

  _Expr _une() {
    var e = _producto();
    while (_op('~')) {
      final x = e, y = _producto();
      e = (a) => _texto(x(a)) + _texto(y(a));
    }
    return e;
  }

  _Expr _producto() {
    var e = _signo();
    while (const ['*', '/', '//', '%'].any((o) => _es('op', o))) {
      final op = t[i++].valor;
      final x = e, y = _signo();
      e = (a) {
        final p = x(a), q = y(a);
        if (op == '*' && p is String && q is int) return p * q;
        if (p is! num || q is! num) throw JinjaError('no se puede operar $op');
        return switch (op) {
          '*' => p * q,
          '/' => p / q,
          '//' => (p / q).floor(),
          _ => p % q,
        };
      };
    }
    return e;
  }

  _Expr _signo() {
    if (_op('-')) {
      final e = _signo();
      return (a) => -(e(a) as num);
    }
    if (_op('+')) return _signo();
    return _filtros(_sufijos(_primario()));
  }

  _Expr _primario() {
    final k = _ya;
    if (_come('op', '(')) {
      if (_op(')')) return (_) => <Object?>[];
      final l = [_expr()];
      var tupla = false;
      while (_op(',')) {
        tupla = true;
        if (_es('op', ')')) break;
        l.add(_expr());
      }
      _pide('op', ')');
      return tupla ? (a) => [for (final x in l) x(a)] : l[0];
    }
    if (_come('op', '[')) {
      final l = <_Expr>[];
      while (!_op(']')) {
        l.add(_expr());
        if (!_op(',')) {
          _pide('op', ']');
          break;
        }
      }
      return (a) => [for (final x in l) x(a)];
    }
    if (_come('op', '{')) {
      final l = <(_Expr, _Expr)>[];
      while (!_op('}')) {
        final c = _expr();
        _pide('op', ':');
        l.add((c, _expr()));
        if (!_op(',')) {
          _pide('op', '}');
          break;
        }
      }
      return (a) => <Object?, Object?>{for (final (c, v) in l) c(a): v(a)};
    }
    i++;
    switch (k.tipo) {
      case 'cadena':
        var s = k.valor;
        while (_es('cadena')) {
          s += t[i++].valor;
        }
        return (_) => s;
      case 'num':
        final n = num.parse(k.valor);
        return (_) => n;
      case 'nombre':
        return switch (k.valor) {
          'true' || 'True' => (_) => true,
          'false' || 'False' => (_) => false,
          'none' || 'None' => (_) => null,
          _ => (a) => a.leer(k.valor),
        };
    }
    throw JinjaError('expresión inesperada: «${k.valor}»');
  }

  (List<_Expr>, Map<String, _Expr>) _argumentos() {
    final l = <_Expr>[];
    final kw = <String, _Expr>{};
    while (!_op(')')) {
      if (_es('nombre') && t[i + 1].tipo == 'op' && t[i + 1].valor == '=') {
        final n = _pide('nombre');
        i++;
        kw[n] = _expr();
      } else {
        l.add(_expr());
      }
      if (!_op(',')) {
        _pide('op', ')');
        break;
      }
    }
    return (l, kw);
  }

  _Expr _sufijos(_Expr e) {
    while (true) {
      final x = e;
      if (_op('.')) {
        final n = t[i++].valor;
        e = (a) => _campo(x(a), int.tryParse(n) ?? n, metodo: true);
      } else if (_op('[')) {
        _Expr? ini, fin, paso;
        var rodaja = false;
        if (!_es('op', ':')) ini = _expr();
        if (_op(':')) {
          rodaja = true;
          if (!_es('op', ':') && !_es('op', ']')) fin = _expr();
          if (_op(':') && !_es('op', ']')) paso = _expr();
        }
        _pide('op', ']');
        e = rodaja
            ? (a) => _rodaja(x(a), ini?.call(a) as int?, fin?.call(a) as int?,
                paso?.call(a) as int?)
            : (a) => _campo(x(a), ini!(a));
      } else if (_op('(')) {
        final (l, kw) = _argumentos();
        e = (a) {
          final f = x(a);
          if (f is! _Fn) throw const JinjaError('no es una función');
          final k = {for (final p in kw.entries) p.key: p.value(a)};
          final c = a.leer('caller');
          if (c is _Fn) k['caller'] = c;
          return f([for (final p in l) p(a)], k);
        };
      } else {
        return e;
      }
    }
  }

  _Expr _filtros(_Expr e, {bool primero = false}) {
    while (true) {
      final x = e;
      if (primero || _op('|')) {
        primero = false;
        final n = _pide('nombre');
        final (l, kw) = _op('(') ? _argumentos() : (<_Expr>[], <String, _Expr>{});
        final f = _filtrosDe[n];
        if (f == null) throw JinjaError('filtro no admitido: $n');
        e = (a) => f(x(a), [for (final p in l) p(a)],
            {for (final p in kw.entries) p.key: p.value(a)});
        e = _sufijos(e);
      } else if (_pal('is')) {
        final niega = _pal('not');
        final n = _pide('nombre');
        var args = <_Expr>[];
        if (_op('(')) {
          args = _argumentos().$1;
        } else if (_es('cadena') || _es('num') || _es('op', '[') ||
            (_es('nombre') &&
                !const {'else', 'or', 'and', 'is', 'if', 'not', 'in'}
                    .contains(_ya.valor))) {
          args = [_sufijos(_primario())];
        }
        e = (a) =>
            _comprueba(n, x(a), [for (final p in args) p(a)]) != niega;
      } else {
        return e;
      }
    }
  }
}

// ─────────────────────────────── Valores ─────────────────────────────────

bool _verdad(Object? v) => switch (v) {
      null || _Nada() => false,
      bool b => b,
      num n => n != 0,
      String s => s.isNotEmpty,
      List l => l.isNotEmpty,
      Map m => m.isNotEmpty,
      _ => true,
    };

String _texto(Object? v) => switch (v) {
      _Nada() => '',
      null => 'None',
      true => 'True',
      false => 'False',
      double d when d == d.roundToDouble() && d.abs() < 1e15 =>
        '${d.toInt()}.0',
      List() || Map() => _repr(v),
      _ => '$v',
    };

String _repr(Object? v) => switch (v) {
      String s => s.contains("'") && !s.contains('"')
          ? '"${s.replaceAll('\n', r'\n')}"'
          : "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll('\n', r'\n')}'",
      List l => '[${l.map(_repr).join(', ')}]',
      Map m => '{${m.entries.map((e) => '${_repr(e.key)}: ${_repr(e.value)}').join(', ')}}',
      _ => _texto(v),
    };

List<Object?> _lista(Object? v) => switch (v) {
      List l => l.cast<Object?>(),
      Map m => m.keys.toList().cast<Object?>(),
      String s => [for (final r in s.runes) String.fromCharCode(r)],
      _Nada() => const [],
      _ => throw const JinjaError('no se puede recorrer'),
    };

bool _igual(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_igual(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && _igual(a[k], b[k]));
  }
  if (a is bool && b is num) return (a ? 1 : 0) == b;
  if (b is bool && a is num) return _igual(b, a);
  return a == b;
}

bool _dentro(Object? x, Object? l) => switch (l) {
      String s => x is String && s.contains(x),
      Map m => m.containsKey(x),
      List v => v.any((e) => _igual(e, x)),
      _Nada() => false,
      _ => throw const JinjaError('«in» sobre un valor sin elementos'),
    };

bool _orden(String op, Object? a, Object? b) {
  final int c;
  if (a is num && b is num) {
    c = a.compareTo(b);
  } else if (a is String && b is String) {
    c = a.compareTo(b);
  } else {
    throw const JinjaError('valores no comparables');
  }
  return switch (op) { '<' => c < 0, '>' => c > 0, '<=' => c <= 0, _ => c >= 0 };
}

Object? _rodaja(Object? v, int? ini, int? fin, int? paso) {
  final l = _lista(v), n = l.length, p = paso ?? 1;
  if (p == 0) throw const JinjaError('paso cero');
  int lim(int x, int min, int max) => (x < 0 ? x + n : x).clamp(min, max);
  final out = <Object?>[];
  if (p > 0) {
    final b = fin == null ? n : lim(fin, 0, n);
    for (var i = ini == null ? 0 : lim(ini, 0, n); i < b; i += p) {
      out.add(l[i]);
    }
  } else {
    final b = fin == null ? -1 : lim(fin, -1, n - 1);
    for (var i = ini == null ? n - 1 : lim(ini, -1, n - 1); i > b; i += p) {
      out.add(l[i]);
    }
  }
  return v is String ? out.join() : out;
}

Object? _campo(Object? o, Object? n, {bool metodo = false}) {
  if (o is _Nada) throw JinjaError('«$n» de un valor no definido');
  if (n is int && (o is List || o is String)) {
    final l = _lista(o);
    final i = n < 0 ? n + l.length : n;
    return i >= 0 && i < l.length ? l[i] : _nada;
  }
  if (metodo && n is String) {
    final m = _metodo(o, n);
    if (m != null) return m;
  }
  return o is Map && o.containsKey(n) ? o[n] : _nada;
}

String _quitar(String s, Object? c, bool ini, bool fin) {
  bool es(String x) => c is String ? c.contains(x) : x.trim().isEmpty;
  var a = 0, b = s.length;
  while (ini && a < b && es(s[a])) {
    a++;
  }
  while (fin && b > a && es(s[b - 1])) {
    b--;
  }
  return s.substring(a, b);
}

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();
String _titulo(String s) =>
    s.replaceAllMapped(RegExp(r'[^\W\d_]+'), (m) => _capital(m[0]!));

_Fn? _metodo(Object? o, String n) {
  Object? arg(List<Object?> a, int i) => i < a.length ? a[i] : null;
  if (o is String) {
    bool alguno(Object? x, bool Function(String) f) =>
        x is List ? x.any((e) => f('$e')) : f('$x');
    return switch (n) {
      'strip' => (a, _) => _quitar(o, arg(a, 0), true, true),
      'lstrip' => (a, _) => _quitar(o, arg(a, 0), true, false),
      'rstrip' => (a, _) => _quitar(o, arg(a, 0), false, true),
      'split' => (a, k) => _partir(o, arg(a, 0), arg(a, 1) ?? k['maxsplit']),
      'rsplit' => (a, k) => _partir(o, arg(a, 0), arg(a, 1) ?? k['maxsplit'], fin: true),
      'splitlines' => (_, __) => const LineSplitter().convert(o),
      'startswith' => (a, _) => alguno(arg(a, 0), o.startsWith),
      'endswith' => (a, _) => alguno(arg(a, 0), o.endsWith),
      'upper' => (_, __) => o.toUpperCase(),
      'lower' => (_, __) => o.toLowerCase(),
      'title' => (_, __) => _titulo(o),
      'capitalize' => (_, __) => _capital(o),
      'replace' => (a, _) => _reemplaza(o, '${a[0]}', '${a[1]}', arg(a, 2)),
      'find' => (a, _) => o.indexOf('${a[0]}'),
      'rfind' => (a, _) => o.lastIndexOf('${a[0]}'),
      'count' => (a, _) => '${a[0]}'.allMatches(o).length,
      'join' => (a, _) => _lista(arg(a, 0)).map(_texto).join(o),
      'isdigit' => (_, __) => RegExp(r'^\d+$').hasMatch(o),
      'format' => (a, _) {
          var i = 0;
          return o.replaceAllMapped('{}', (_) => _texto(a[i++]));
        },
      _ => null,
    };
  }
  if (o is Map) {
    return switch (n) {
      'items' when !o.containsKey(n) => (_, __) => [
            for (final e in o.entries) [e.key, e.value]
          ],
      'keys' when !o.containsKey(n) => (_, __) => o.keys.toList(),
      'values' when !o.containsKey(n) => (_, __) => o.values.toList(),
      'get' when !o.containsKey(n) => (a, _) =>
          o.containsKey(a[0]) ? o[a[0]] : arg(a, 1),
      'update' when !o.containsKey(n) => (a, k) {
          if (a.isNotEmpty) o.addAll((a[0] as Map).cast());
          o.addAll(k);
          return null;
        },
      _ => null,
    };
  }
  if (o is List) {
    return switch (n) {
      'append' => (a, _) {
          o.add(a[0]);
          return null;
        },
      'extend' => (a, _) {
          o.addAll(_lista(a[0]));
          return null;
        },
      'pop' => (a, _) => o.removeAt(((arg(a, 0) as int?) ?? -1) % o.length),
      'index' => (a, _) => o.indexWhere((e) => _igual(e, a[0])),
      _ => null,
    };
  }
  return null;
}

String _reemplaza(String s, String a, String b, Object? max) {
  if (max is! int) return s.replaceAll(a, b);
  for (var k = 0, desde = 0; k < max; k++) {
    final i = s.indexOf(a, desde);
    if (i < 0) break;
    s = s.replaceRange(i, i + a.length, b);
    desde = i + b.length;
  }
  return s;
}

List<Object?> _partir(String s, Object? sep, Object? max, {bool fin = false}) {
  if (sep is! String) {
    final t = s.trim();
    return t.isEmpty ? [] : t.split(RegExp(r'\s+'));
  }
  final p = s.split(sep);
  final n = max is int ? max : -1;
  if (n < 0 || p.length <= n + 1) return p;
  final corte = p.length - n;
  return fin
      ? [p.take(corte).join(sep), ...p.skip(corte)]
      : [...p.take(n), p.skip(n).join(sep)];
}

String _json(Object? v, [int? sangria, int nivel = 0]) {
  final sep = sangria == null ? ', ' : ',\n${' ' * (sangria * (nivel + 1))}';
  final ini = sangria == null ? '' : '\n${' ' * (sangria * (nivel + 1))}';
  final fin = sangria == null ? '' : '\n${' ' * (sangria * nivel)}';
  return switch (v) {
    _Nada() => throw const JinjaError('valor no definido en tojson'),
    Map m when m.isEmpty => '{}',
    List l when l.isEmpty => '[]',
    Map m =>
      '{$ini${m.entries.map((e) => '${jsonEncode('${e.key}')}: ${_json(e.value, sangria, nivel + 1)}').join(sep)}$fin}',
    List l => '[$ini${l.map((e) => _json(e, sangria, nivel + 1)).join(sep)}$fin]',
    _ => jsonEncode(v),
  };
}

bool _comprueba(String n, Object? v, List<Object?> a) => switch (n) {
      'defined' => v is! _Nada,
      'undefined' => v is _Nada,
      'none' => v == null,
      'string' => v is String,
      'mapping' => v is Map,
      'number' => v is num,
      'integer' => v is int,
      'float' => v is double,
      'boolean' => v is bool,
      'iterable' || 'sequence' => v is String || v is List || v is Map,
      'callable' => v is _Fn,
      'true' => v == true,
      'false' => v == false,
      'odd' => (v as int).isOdd,
      'even' => (v as int).isEven,
      'divisibleby' => (v as int) % (a[0] as int) == 0,
      'equalto' || 'eq' || 'sameas' => _igual(v, a[0]),
      'ne' => !_igual(v, a[0]),
      'in' => _dentro(v, a[0]),
      'lower' => v is String && v == v.toLowerCase(),
      'upper' => v is String && v == v.toUpperCase(),
      'gt' || 'greaterthan' => _orden('>', v, a[0]),
      'ge' => _orden('>=', v, a[0]),
      'lt' || 'lessthan' => _orden('<', v, a[0]),
      'le' => _orden('<=', v, a[0]),
      _ => throw JinjaError('comprobación no admitida: $n'),
    };

typedef _Filtro = Object? Function(
    Object? v, List<Object?> a, Map<String, Object?> kw);

Iterable<Object?> _elige(Object? v, List<Object?> a, bool quiere, {bool campo = false}) {
  Object? de(Object? x) => campo ? _ruta(x, a[0]) : x;
  final r = campo ? a.skip(1).toList() : a;
  return _lista(v).where((x) => (r.isEmpty
          ? _verdad(de(x))
          : _comprueba('${r[0]}', de(x), r.skip(1).toList())) ==
      quiere);
}

Object? _ruta(Object? x, Object? r) {
  if (r is int) return _campo(x, r);
  for (final p in '$r'.split('.')) {
    x = _campo(x, int.tryParse(p) ?? p);
  }
  return x;
}

final Map<String, _Filtro> _filtrosDe = {
  'trim': (v, a, _) => _quitar(_texto(v), a.isEmpty ? null : a[0], true, true),
  'upper': (v, _, __) => _texto(v).toUpperCase(),
  'lower': (v, _, __) => _texto(v).toLowerCase(),
  'title': (v, _, __) => _titulo(_texto(v)),
  'capitalize': (v, _, __) => _capital(_texto(v)),
  'length': (v, _, __) => _lista(v).length,
  'count': (v, _, __) => _lista(v).length,
  'string': (v, _, __) => _texto(v),
  'safe': (v, _, __) => v,
  'e': (v, _, __) => _html(_texto(v)),
  'escape': (v, _, __) => _html(_texto(v)),
  'int': (v, a, _) => v is num
      ? v.toInt()
      : int.tryParse('$v') ?? double.tryParse('$v')?.toInt() ?? (a.isEmpty ? 0 : a[0]),
  'float': (v, _, __) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0.0,
  'abs': (v, _, __) => (v as num).abs(),
  'round': (v, _, __) => (v as num).roundToDouble(),
  'list': (v, _, __) => [..._lista(v)],
  'first': (v, _, __) => _lista(v).firstOrNull ?? _nada,
  'last': (v, _, __) => _lista(v).lastOrNull ?? _nada,
  'reverse': (v, _, __) =>
      v is String ? _rodaja(v, null, null, -1) : _lista(v).reversed.toList(),
  'sum': (v, _, __) => _lista(v).fold<num>(0, (s, x) => s + (x as num)),
  'max': (v, _, __) => _lista(v).reduce((a, b) => _orden('>', a, b) ? a : b),
  'min': (v, _, __) => _lista(v).reduce((a, b) => _orden('<', a, b) ? a : b),
  'join': (v, a, k) => _lista(v)
      .map((x) => _texto(k['attribute'] == null ? x : _ruta(x, k['attribute'])))
      .join(a.isEmpty ? '${k['d'] ?? ''}' : '${a[0]}'),
  'replace': (v, a, _) =>
      _reemplaza(_texto(v), '${a[0]}', '${a[1]}', a.length > 2 ? a[2] : null),
  'split': (v, a, _) => _partir(_texto(v), a.isEmpty ? null : a[0], a.length > 1 ? a[1] : null),
  'default': (v, a, k) {
    final d = a.isEmpty ? (k['default_value'] ?? '') : a[0];
    final b = a.length > 1 ? _verdad(a[1]) : _verdad(k['boolean']);
    return v is _Nada || (b && !_verdad(v)) ? d : v;
  },
  'd': (v, a, k) => _filtrosDe['default']!(v, a, k),
  'tojson': (v, a, k) =>
      _json(v, (a.isNotEmpty ? a[0] : k['indent']) as int?),
  'from_json': (v, _, __) => jsonDecode(_texto(v)),
  'indent': (v, a, k) {
    final n = (a.isNotEmpty ? a[0] : k['width'] ?? 4);
    final pre = n is String ? n : ' ' * (n as int);
    final primera = _verdad(a.length > 1 ? a[1] : k['first']);
    final l = _texto(v).split('\n');
    return [
      for (var i = 0; i < l.length; i++)
        (i == 0 ? primera : l[i].isNotEmpty) ? '$pre${l[i]}' : l[i]
    ].join('\n');
  },
  'items': (v, _, __) => [
        for (final e in (v as Map).entries) [e.key, e.value]
      ],
  'dictsort': (v, _, __) => ([
        for (final e in (v as Map).entries) [e.key, e.value]
      ]..sort((a, b) => '${a[0]}'.toLowerCase().compareTo('${b[0]}'.toLowerCase()))),
  'sort': (v, _, k) {
    Object? de(Object? x) => k['attribute'] == null ? x : _ruta(x, k['attribute']);
    final l = [..._lista(v)]..sort((a, b) => _igual(de(a), de(b))
        ? 0
        : _orden('<', de(a), de(b)) ? -1 : 1);
    return _verdad(k['reverse']) ? l.reversed.toList() : l;
  },
  'unique': (v, _, __) {
    final out = <Object?>[];
    for (final x in _lista(v)) {
      if (!out.any((y) => _igual(x, y))) out.add(x);
    }
    return out;
  },
  'map': (v, a, k) {
    if (k['attribute'] != null) {
      return [
        for (final x in _lista(v))
          switch (_ruta(x, k['attribute'])) {
            _Nada() when k.containsKey('default') => k['default'],
            final r => r
          }
      ];
    }
    final f = _filtrosDe['${a[0]}'];
    if (f == null) throw JinjaError('filtro no admitido: ${a[0]}');
    return [for (final x in _lista(v)) f(x, a.skip(1).toList(), k)];
  },
  'select': (v, a, _) => _elige(v, a, true).toList(),
  'reject': (v, a, _) => _elige(v, a, false).toList(),
  'selectattr': (v, a, _) => _elige(v, a, true, campo: true).toList(),
  'rejectattr': (v, a, _) => _elige(v, a, false, campo: true).toList(),
};

String _html(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll("'", '&#39;')
    .replaceAll('"', '&#34;');

final Map<String, _Fn> _globales = {
  'namespace': (a, k) => <Object?, Object?>{
        if (a.isNotEmpty) ...(a[0] as Map),
        ...k,
      },
  'dict': (a, k) => <Object?, Object?>{
        if (a.isNotEmpty) ...(a[0] as Map),
        ...k,
      },
  'range': (a, _) {
    final n = a.cast<int>();
    final ini = n.length > 1 ? n[0] : 0;
    final fin = n.length > 1 ? n[1] : n[0];
    final paso = n.length > 2 ? n[2] : 1;
    if (paso == 0 || ((fin - ini) / paso) > 100000) {
      throw const JinjaError('range no válido');
    }
    return [
      for (var i = ini; paso > 0 ? i < fin : i > fin; i += paso) i
    ];
  },
  'raise_exception': (a, _) => throw JinjaError('${a.firstOrNull}'),
  'strftime_now': (a, _) => _fecha('${a[0]}'),
};

String _fecha(String f) {
  final d = DateTime.now();
  String dos(int n) => n.toString().padLeft(2, '0');
  const meses = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December'
  ];
  const dias = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
    'Sunday'
  ];
  return f.replaceAllMapped(
      RegExp('%([YmdBbAaHMS])'),
      (m) => switch (m[1]) {
            'Y' => '${d.year}',
            'm' => dos(d.month),
            'd' => dos(d.day),
            'B' => meses[d.month - 1],
            'b' => meses[d.month - 1].substring(0, 3),
            'A' => dias[d.weekday - 1],
            'a' => dias[d.weekday - 1].substring(0, 3),
            'H' => dos(d.hour),
            'M' => dos(d.minute),
            _ => dos(d.second),
          });
}
