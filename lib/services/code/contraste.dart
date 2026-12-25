// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/contraste.dart
//
// Pruebas de contraste: las escribe el modelo a partir del encargo, SIN ver la
// solución, y se ejecutan aparte. Que pasen las pruebas del proyecto no dice
// nada de lo que esas pruebas no cubren (medido: 8 de 36 «verificados» falsos).
//
// Un modelo pequeño acierta los casos pero falla en la forma: olvida imports,
// no cierra el bloque o deja el último a medias. Por eso aquí se separan los
// casos, se repone la cabecera y se descarta el que no se puede ejecutar.

class Contraste {
  static const sistema =
      'Escribes pruebas a partir de un encargo, sin ver la solución. '
      'Tus pruebas sirven para descubrir lo que la solución se haya dejado.';

  /// Dónde empieza cada caso y con qué se cierra un archivo de uno solo.
  static final _formas = <String, (RegExp, String)>{
    'js': (RegExp(r'^(?:test|it)\(', multiLine: true), ''),
    'py': (RegExp(r'^ *def test_', multiLine: true), ''),
    'rb': (RegExp(r'^  def test_', multiLine: true), 'end\n'),
    'go': (RegExp(r'^func Test\w+\(', multiLine: true), ''),
    'dart': (RegExp(r'^  test\(', multiLine: true), '}\n'),
    'rs': (RegExp(r'^#\[test\]', multiLine: true), ''),
  };
  static const _alias = {'mjs': 'js', 'cjs': 'js', 'ts': 'js'};

  static String _lengua(String ruta) {
    final e = ruta.split('.').last;
    return _alias[e] ?? e;
  }

  /// ¿Se sabe separar en casos esta suite, que sirve de modelo?
  static bool admite(String ruta, String suite) =>
      _formas[_lengua(ruta)]?.$1.hasMatch(suite) ?? false;

  static String peticion({
    required String objetivo,
    required String rutaSuite,
    required String suite,
    required Map<String, String> codigoAntes,
    required String destino,
  }) =>
      'Encargo: $objetivo\n\n'
      'Pruebas que ya existen ($rutaSuite):\n```\n$suite\n```\n\n'
      '${[
        for (final e in codigoAntes.entries)
          'Código ANTES del encargo (${e.key}):\n```\n${e.value}\n```\n'
      ].join('\n')}\n'
      'Escribe el archivo $destino completo, con el mismo estilo y los mismos '
      'import que las pruebas existentes. Una prueba corta por cada cosa que '
      'exige el encargo y que las existentes no comprueban, incluidos los '
      'límites que menciona. Usa datos que una solución incompleta resolvería '
      'mal: desordenados, repetidos, vacíos o justo en el límite. Un solo valor '
      'esperado por prueba, calculado a mano. Máximo 5 pruebas, todas distintas. '
      'Responde solo con un bloque ```.';

  /// Las exigencias del encargo, con sus propias palabras. Las separa el código:
  /// un modelo pequeño inventa pasos que nadie ha pedido y se deja otros, y lo
  /// que falte aquí no lo comprobaría nadie.
  static List<String> requisitos(String objetivo) {
    // Los textos entre comillas y los ejemplos entre corchetes no se parten.
    final fijos = <String>[];
    var t = objetivo.replaceAllMapped(
        RegExp(r"'[^'\n]*'|`[^`\n]*`|«[^»\n]*»|" r'"[^"\n]*"' r'|\[[^\]\n]*\]|\w+\([^)\n]*\)'),
        (m) {
      fijos.add(m[0]!);
      return '\u0001${fijos.length - 1}\u0002';
    });
    String entero(String x) => x
        .replaceAllMapped(RegExp('\u0001(\\d+)\u0002'), (m) => fijos[int.parse(m[1]!)])
        .trim();
    final out = <String>[];
    for (final frase in t.split(RegExp(r'[.;:!?](?:\s+|$)|\n+'))) {
      if (frase.trim().isEmpty) continue;
      final trozos = frase
          .split(RegExp(r',\s+(?:y\s+|e\s+|o\s+)?|\s+(?:y|e|ni)\s+|\s+o\s+(?=si\b|que\b|cuando\b)'))
          .map((x) => x.trim())
          .where((x) => x.isNotEmpty && !_tramite.hasMatch(x))
          .toList();
      // Una condición sola, o un verbo suelto, va con lo que sigue.
      for (var i = trozos.length - 2; i >= 0; i--) {
        if (_incompleto.hasMatch(trozos[i])) {
          trozos[i] = '${trozos[i]}, ${trozos.removeAt(i + 1)}';
        }
      }
      for (final x in trozos) {
        // Un ejemplo («'ana ruiz' da 'AR'») aclara la exigencia de antes.
        // «cima() devuelve…» no es un ejemplo: es otra exigencia.
        if (x.startsWith('\u0001') && !RegExp(r'^\w').hasMatch(entero(x)) && out.isNotEmpty) {
          out.last = '${out.last}: ${entero(x)}';
          continue;
        }
        final parte = entero(x), todo = entero(frase);
        // Un trozo suelto («tildes») solo se entiende con su frase.
        out.add(trozos.length == 1 || parte.split(' ').length > 5
            ? parte
            : '$parte» (en «$todo');
      }
    }
    // «Corrige la suma» es el encargo si no dice más, y un título si sigue.
    if (out.length > 1) {
      out.removeWhere(RegExp(r'^(?:corrige|arregla|revisa) \S+ \S+$',
              caseSensitive: false).hasMatch);
      // «Devuelve los elementos en el orden equivocado» cuenta lo que pasa hoy. Lo que se
      // pide va en las demás frases; si dice en qué caso pasa, sí añade algo.
      final sobra = out.where((x) => _sintoma.hasMatch(x) && !_condicion.hasMatch(x)).toList();
      if (sobra.length < out.length) out.removeWhere(sobra.contains);
    }
    return out.take(8).toList();
  }

  /// Los valores de ejemplo que da la propia exigencia («forman un rango:
  /// '1-2'»): su prueba tiene que usarlos. Un texto sin cifras puede ser solo un
  /// formato ('h:mm') o una clave ('anulada').
  static List<String> ejemplos(String exigencia) => [
        for (final m in RegExp(r'''(?<!\w)(['"`])([^'"`\n]*\d[^'"`\n]*)\1''')
            .allMatches(exigencia.split('» (en «').first))
          m[2]!
      ];

  /// Los datos de un caso, sin el nombre ni los espacios: dos casos con los
  /// mismos datos son el mismo.
  static String datos(String archivo, String ruta) {
    final c = cuerpo(archivo, ruta);
    final i = c.indexOf(_lengua(ruta) == 'go'
        ? '\n' : RegExp(r'\b(?:assert|expect|equal|deepEqual)'));
    // Los espacios de dentro de un texto sí son datos.
    return (i < 0 ? c : c.substring(i)).replaceAllMapped(
        RegExp(r'''('(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*")|\s+(?:end\b)?'''), (m) => m[1] ?? '');
  }

  static final _sintoma =
      RegExp(r'\b(?:equivocad|incorrect|err[oó]ne)\w*$', caseSensitive: false);
  static final _condicion = RegExp(
      r'\b(?:con|sin|si|cuando|al|para|donde|cada|solo|hay)\b|\d', caseSensitive: false);

  static final _incompleto =
      RegExp(r'^(?:con|cuando|para|en caso)\b|^\S+$', caseSensitive: false);

  /// Lo que se le pide al agente, no al programa.
  static final _tramite = RegExp(
      r'\b(?:pruebas?|tests?|diff|ejecútal[ao]s)\b|^(?:corrige|arregla|revisa)\s+'
      r'(?:el código|los errores|los fallos)$',
      caseSensitive: false);

  /// Una sola prueba para una sola exigencia. [incompleto] es el programa al que
  /// le falta: a ciegas, el modelo prueba «tildes» con un nombre sin tildes.
  static String peticionCaso({
    required String objetivo,
    required String requisito,
    required String rutaSuite,
    required String suite,
    required String ruta,
    required String incompleto,
    required String destino,
  }) =>
      'Encargo: $objetivo\n\n'
      'Pruebas que ya existen ($rutaSuite):\n```\n$suite\n```\n\n'
      'Programa incompleto ($ruta):\n```\n$incompleto\n```\n\n'
      'A ese programa le falta una parte del encargo: «$requisito»\n'
      'Escribe el archivo $destino con UNA sola prueba corta, con el mismo estilo y '
      'los mismos import, que falle con ese programa justo por lo que le falta y pase '
      'cuando se complete. Los datos tienen que contener eso que falta. Un solo valor '
      'esperado, el que exige el encargo. Sin comentarios. Responde solo con un '
      'bloque ```.';

  /// Dos diccionarios con las claves en otro orden son iguales para las pruebas:
  /// si la exigencia habla del orden, se comparan como listas de pares.
  static String conOrden(String archivo, String ruta, String requisito) {
    if (!RegExp(r'\borden|\bsort', caseSensitive: false).hasMatch(requisito)) return archivo;
    final h = huecoEsperado(archivo, ruta);
    final (abre, nueva, cierra) = switch (_lengua(ruta)) {
      'py' => (
          'self.assertEqual(',
          'self.assertEqual(*[list(v.items()) if isinstance(v, dict) else v for v in (',
          ')]'
        ),
      'js' => (
          RegExp(r'assert\.\w+\(').allMatches(h?.$1 ?? '').lastOrNull?[0] ?? '\u0000',
          'assert.deepEqual(...[',
          '].map((v) => v instanceof Map ? [...v] : v && typeof v === "object" && '
              '!Array.isArray(v) ? Object.entries(v) : v)'
        ),
      _ => ('\u0000', '', ''),
    };
    final i = h?.$1.lastIndexOf(abre) ?? -1;
    if (h == null || i < 0) return archivo;
    return '${h.$1.replaceRange(i, i + abre.length, nueva)}${h.$2}$cierra${h.$3}';
  }

  static const sistemaOlvido =
      'Eres un programador que hace exactamente lo que se le pide y nada más.';

  /// El mismo programa sin una de las exigencias, para cuando el modelo la
  /// cumple aunque no se la pidan.
  static String peticionDefecto({
    required String objetivo,
    required String requisito,
    required String ruta,
    required String codigo,
  }) =>
      'Encargo: $objetivo\n\nPrograma ($ruta):\n```\n$codigo\n```\n\n'
      'Reescribe el archivo completo con UN solo fallo: que ya no cumpla esto: '
      '«$requisito»\nTodo lo demás debe seguir funcionando igual y el programa debe '
      'poder ejecutarse. Sin comentarios. Responde solo con un bloque ```.';

  /// ¿Espera el caso una clase de valor que el programa nunca devuelve, como
  /// textos donde da objetos? [salida] es la de un programa que falla.
  static bool otraForma(String salida) {
    final m = RegExp(r'expected (.+), got (.+)').firstMatch(salida) ??
        RegExp(r'AssertionError: (?:[A-Z]\w+ differ: )?(.+) != (.+)').firstMatch(salida) ??
        RegExp(r'Expected: (.+)\n\s*Actual: (.+)').firstMatch(salida);
    if (m == null) return false;
    String forma(String v) {
      var t = v
          .replaceAll(RegExp(r'"(?:[^"\\]|\\.)*"' r"|'(?:[^'\\]|\\.)*'"), 's')
          .replaceAll(RegExp(r'\s'), '')
          .replaceAll(RegExp(r'-?\d+(?:\.\d+)?'), 'n');
      for (var antes = ''; antes != t;) {
        antes = t;
        t = t.replaceAllMapped(
            RegExp(r'(\{[^{}\[\]]*\}|\[[^{}\[\]]*\]|[sn]),\1(?=[,\]])'), (x) => x[1]!);
      }
      return t;
    }

    final a = forma(m[1]!), b = forma(m[2]!);
    bool compuesto(String x) => x.startsWith('[') || x.startsWith('{');
    // Una lista vacía o cortada no dice qué contiene.
    if (!compuesto(a) || !compuesto(b)) return compuesto(a) != compuesto(b);
    if (a.length < 3 || b.length < 3 || '$a$b'.contains(RegExp('…|chars\\]'))) {
      return false;
    }
    return a.substring(0, 2) != b.substring(0, 2);
  }

  /// El encargo con una exigencia borrada; vacío si no pedía otra cosa.
  static String sinRequisito(String objetivo, String requisito) {
    var parte = requisito.split('» (en «').first;
    var i = objetivo.indexOf(parte);
    if (i < 0) i = objetivo.indexOf(parte = parte.split(': ').first);
    if (i < 0) return '';
    var t = objetivo.replaceRange(i, i + parte.length, ' ');
    t = t
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\by (?=y\b|ni\b)'), '')
        .replaceAll(RegExp(r'\s+(?:y|e|ni|o|que)(?=\s*(?:[.,;]|$))'), '')
        .replaceAll(RegExp(r'(?:^|(?<=[.;:]))\s*(?:[.,;:]|y\b|ni\b)+'), '')
        .replaceAllMapped(RegExp(r'\s*([.,;:])(?:\s*[.,;:])+'), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'\s+([.,;:])'), (m) => m[1]!)
        .trim();
    return requisitos(t).isEmpty ? '' : t;
  }

  /// El programa que saldría de olvidar una exigencia. Una prueba que no
  /// distingue ese olvido no demuestra que la exigencia se cumpla. Pedir un fallo
  /// a propósito fue peor: el modelo devuelve el programa correcto (medido).
  static String peticionOlvido({
    required String objetivo,
    required String ruta,
    required String codigo,
  }) =>
      'Encargo: $objetivo\n\nPrograma ($ruta):\n```\n$codigo\n```\n\n'
      'Reescribe el archivo completo con el encargo hecho. No añadas nada que el '
      'encargo no diga. Sin comentarios. Responde solo con un bloque ```.';

  /// Pide otro caso diciendo qué tenía de malo el anterior.
  static String peticionOtra(String caso, String motivo,
          [String consejo = 'Escribe otra con datos más sencillos.']) =>
      '\n\nEsta prueba no sirve, porque $motivo:\n```\n$caso\n```\n$consejo';

  /// Dónde falla el programa que se enseña y la prueba que no lo nota: sin esto,
  /// un modelo pequeño repite la misma (medido).
  static String peticionLinea(String linea, String? previa) =>
      '\n\nEl fallo está en esta línea:\n`$linea`\n'
      '${previa == null ? '' : 'Esta prueba no lo nota:\n```\n$previa\n```\n'}'
      'Escribe otra distinta, con unos datos que pasen por esa línea y den un '
      'resultado equivocado.';

  /// [salida] es la del programa incompleto: enseña la forma del resultado sin
  /// decir cuál es el bueno.
  static String consejoForma(String salida) {
    final l = salida.split('\n').where((l) => RegExp(
        r'expected .+ got|AssertionError: .+ != |Expected:|Actual:').hasMatch(l)).take(2);
    return 'Con el programa incompleto da: ${l.join(' ').trim()}\n'
        'Escribe otra que compare con un valor de la misma forma que devuelve el programa.';
  }

  /// Iguales salvo espacios y tipo de comillas.
  static bool mismoValor(String a, String b) {
    String n(String s) => s.replaceAll(RegExp('[\\s"\'`]'), '');
    return n(a) == n(b);
  }

  /// El primer bloque de código de la respuesta, si está cerrado.
  static String? bloque(String respuesta) =>
      RegExp(r'```\w*[ \t]*\n([\s\S]*?)\n```').firstMatch(respuesta)?[1];

  /// Archivos de un solo caso, listos para ejecutar.
  static List<String> casos(String respuesta, String ruta, String suite) {
    final lengua = _lengua(ruta);
    final forma = _formas[lengua];
    if (forma == null) return const [];
    var c = respuesta;
    final abre = RegExp(r'```\w*[ \t]*\n').firstMatch(c);
    if (abre != null) c = c.substring(abre.end);
    final fin = c.indexOf('\n```');
    final entera = fin >= 0;
    if (entera) c = '${c.substring(0, fin)}\n';
    if (lengua == 'go') {
      c = c.replaceAllMapped(RegExp(r'^func Test(\w+)\(', multiLine: true),
          (m) => 'func TestContraste${m[1]}(');
    }
    final inicios = [for (final m in forma.$1.allMatches(c)) m.start];
    if (inicios.isEmpty) return const [];
    final cabeza = _cabecera(c.substring(0, inicios.first),
        suite.substring(0, forma.$1.firstMatch(suite)?.start ?? 0), lengua);
    final out = <String>{};
    for (var i = 0; i < inicios.length; i++) {
      final ultimo = i == inicios.length - 1;
      if (ultimo && !entera) break; // cortado a medias
      var caso = c.substring(inicios[i], ultimo ? c.length : inicios[i + 1]);
      caso = caso.replaceFirst(RegExp(r'\n(?=if __name__)[\s\S]*'), '\n');
      if (ultimo && forma.$2.isNotEmpty) {
        // El cierre de la clase o de main() se vuelve a poner después.
        final cierre = '\n${forma.$2.trim()}';
        final t = caso.trimRight();
        if (t.endsWith(cierre)) {
          caso = '${t.substring(0, t.length - cierre.length)}\n';
        }
      }
      // equal() compara listas y objetos por identidad: fallaría siempre.
      if (lengua == 'js') {
        caso = caso.replaceAllMapped(RegExp(r'\bassert\.(?:strictE|e)qual\('),
            (_) => 'assert.deepEqual(');
      }
      // Solo el método, sin su clase: se coloca dentro de la de la cabecera.
      if (lengua == 'py' && RegExp(r'^def \w+\(self\b').hasMatch(caso)) {
        caso = caso.replaceAll(RegExp(r'^(?=[^\n])', multiLine: true), '    ');
      }
      out.add('$cabeza$caso${forma.$2}');
    }
    return out.take(6).toList();
  }

  /// Lo que va antes de los casos. En JavaScript, la de las pruebas del
  /// proyecto con los `require` del código que haya escrito el modelo; en los
  /// demás, la del modelo si trae sus import.
  static String _cabecera(String modelo, String suite, String lengua) {
    if (lengua != 'js') {
      return RegExp(r'\b(import|require|package)\b|^use ', multiLine: true).hasMatch(modelo)
          ? modelo
          : suite;
    }
    final local = RegExp(r'''(require\(|from )\s*['"]\.{1,2}/''');
    final suyas = modelo.split('\n').where(local.hasMatch).toList();
    if (suyas.isEmpty) return suite;
    return '${[
      ...suite.split('\n').where((l) => !local.hasMatch(l) && l.trim().isNotEmpty),
      ...suyas
    ].join('\n')}\n';
  }

  /// El mismo caso con otros datos: al revés, repetidos, vacíos, con espacios…
  static List<String> variantes(String archivo, String ruta,
      {Set<int> limites = const {}}) {
    final h = huecoEsperado(archivo, ruta);
    if (h == null) return const [];
    final ini = _formas[_lengua(ruta)]!.$1.firstMatch(archivo)?.start ?? 0;
    // El nombre de la prueba no es un dato.
    final nombre = _lengua(ruta) == 'js' || _lengua(ruta) == 'dart'
        ? archivo.indexOf(RegExp(r'''['"`]\s*,'''), ini) + 1
        : archivo.indexOf('\n', ini);
    // En Ruby lo esperado va delante, y lo demás detrás.
    final detras = _lengua(ruta) == 'rb';
    final t = detras ? h.$3 : h.$1;
    final desde = detras ? 0 : nombre;
    if (desde < 0 || desde > t.length) return const [];
    final out = <String>{};
    void pon(int a, int b, String x) {
      if (t.substring(a, b) == x) return;
      final n = t.replaceRange(a, b, x);
      out.add(detras ? '${h.$1}${h.$2}$n' : '$n${h.$2}${h.$3}');
    }

    for (final m in RegExp(r'''(['"])((?:(?!\1)[^\\\n]|\\.)*)\1''').allMatches(t, desde)) {
      final x = m[2]!, q = m[1]!;
      // Las claves de un diccionario no se tocan.
      if (RegExp(r'^\s*(?::|=>|\])').hasMatch(t.substring(m.end))) continue;
      for (final n in {
        x.replaceFirst(' ', '   '), '  $x  ', ' $x', if (!x.contains(r'\')) x.toUpperCase(), '-$x', '$x-', '',
        x.replaceFirst(r'\n', r'\n\n'), x.replaceFirst(r'\n', r'\n   \n'), '$x\\n',
        x.replaceAll(',', ' , '), x.split(':').first, ':${x.split(':').last}',
        x.replaceFirstMapped(RegExp(r':(\d+)'), (_) => ':60'),
        x.replaceFirstMapped(RegExp(r':(\d+)'), (_) => ':-5'),
        x.replaceFirst(RegExp(r'\s+\S+$'), ''),
      }) {
        pon(m.start, m.end, '$q$n$q');
      }
      // Los números de dentro del texto, en los límites: '1:30' → '0:30', '1:59'
      for (final d in RegExp(r'\d+').allMatches(x)) {
        for (final n in limites) {
          final t = '$n'.padLeft(d[0]!.startsWith('0') || d.start > 0 && n >= 0 ? d[0]!.length : 1, '0');
          pon(m.start, m.end, '$q${x.replaceRange(d.start, d.end, t)}$q');
        }
      }
    }
    for (var i = t.indexOf('[', desde); i >= 0; i = t.indexOf('[', i + 1)) {
      if (i > 0 && RegExp(r'[\w)\]]').hasMatch(t[i - 1])) continue;
      final (fin, partes) = _elementos(t, i);
      if (fin < 0 || partes.isEmpty) continue;
      for (final n in [
        partes.reversed, [...partes, partes.first], [...partes, ...partes.reversed],
        partes.skip(1), partes.take(partes.length - 1), const <String>[],
        [...partes.skip(1), partes.first],
      ]) {
        pon(i, fin + 1, '[${n.join(', ')}]');
      }
    }
    for (final m in RegExp(r'(?<![\w.\u0027"-])\d+(?![\w.\u0027"-])').allMatches(t, desde)) {
      final v = int.tryParse(m[0]!);
      if (v == null || v > 1 << 40) continue;
      // Primero los que casi siempre tienen sentido: la página 0 o la -1 no existen, y lo
      // que deba pasar ahí no lo dice el encargo.
      for (final n in {v + 1, v + 2, ...limites.where((n) => n > 0), v - 1, ...limites, 0, 1, -v, v * 10, v * 1000 + 5}) {
        pon(m.start, m.end, '$n');
      }
    }
    for (final m in RegExp(r'(?<!\w)(?:true|false|True|False)(?!\w)').allMatches(t, desde)) {
      pon(m.start, m.end,
          const {'true': 'false', 'false': 'true', 'True': 'False', 'False': 'True'}[m[0]]!);
    }
    return out.take(60 + limites.length * 4).toList();
  }

  /// Los números que recibe cada función en un caso: su sitio («pagina#1»), su
  /// valor y el mismo caso con otros valores ahí.
  static List<({String sitio, String valor, List<String> otros})> numeros(
      String archivo, String ruta) {
    final h = huecoEsperado(archivo, ruta);
    if (h == null) return const [];
    final lengua = _lengua(ruta);
    final ini = _formas[lengua]!.$1.firstMatch(archivo)?.start ?? 0;
    final detras = lengua == 'rb';
    final t = detras ? h.$3 : h.$1;
    final out = <({String sitio, String valor, List<String> otros})>[];
    final pila = <({String abre, String nombre})>[];
    final cuentas = <int>[];
    String? comilla;
    final entero = RegExp(r'-?\d+(?![\w.])');
    for (var i = detras ? 0 : ini; i < t.length; i++) {
      final c = t[i];
      if (comilla != null) {
        if (c == r'\') {
          i++;
        } else if (c == comilla) {
          comilla = null;
        }
      } else if (c == '"' || c == "'" || c == '`') {
        comilla = c;
      } else if ('([{'.contains(c)) {
        pila.add((
          abre: c,
          nombre: RegExp(r'(\w+[?!]?)$').firstMatch(t.substring(0, i))?[1] ?? ''
        ));
        cuentas.add(0);
      } else if (')]}'.contains(c) && pila.isNotEmpty) {
        pila.removeLast();
        cuentas.removeLast();
      } else if (c == ',' && cuentas.isNotEmpty) {
        cuentas.last++;
      } else if (pila.isNotEmpty &&
          pila.last.abre == '(' &&
          pila.last.nombre.isNotEmpty &&
          !RegExp(r'^(?:test|it|expect|assert\w*!?|\w*[eE]qual\w*)$').hasMatch(pila.last.nombre) &&
          (i == 0 || !RegExp(r'[\w.]').hasMatch(t[i - 1]))) {
        final m = entero.matchAsPrefix(t, i);
        final v = m == null ? null : int.tryParse(m[0]!);
        if (m == null || v == null || v.abs() > 1 << 40) continue;
        out.add((
          sitio: '${pila.last.nombre}#${cuentas.last}',
          valor: m[0]!,
          otros: [
            for (final n in {v + 1, v + 2, v - 1, v * 2, v * 10})
              if (n != v)
                detras
                    ? '${h.$1}${h.$2}${t.replaceRange(m.start, m.end, '$n')}'
                    : '${t.replaceRange(m.start, m.end, '$n')}${h.$2}${h.$3}'
          ]
        ));
        i = m.end - 1;
      }
    }
    return out;
  }

  /// Dónde acaba la lista que empieza en [i] y sus elementos.
  static (int, List<String>) _elementos(String t, int i) {
    final out = <String>[];
    var nivel = 0, a = i + 1;
    String? comilla;
    for (var j = i; j < t.length; j++) {
      final c = t[j];
      if (comilla != null) {
        if (c == r'\') {
          j++;
        } else if (c == comilla) {
          comilla = null;
        }
      } else if (c == '"' || c == "'" || c == '`') {
        comilla = c;
      } else if ('([{'.contains(c)) {
        nivel++;
      } else if (')]}'.contains(c)) {
        if (--nivel == 0) {
          if (t.substring(a, j).trim().isNotEmpty) out.add(t.substring(a, j).trim());
          return (j, out);
        }
      } else if (c == ',' && nivel == 1) {
        out.add(t.substring(a, j).trim());
        a = j + 1;
      }
    }
    return (-1, const []);
  }

  /// ¿Acabó en el error del que habla el encargo? `null` si no habla de errores.
  static bool? daError(String objetivo, String salida) {
    final nombres = RegExp(r'\b[A-Z]\w*(?:Error|Exception)\b')
        .allMatches(objetivo)
        .map((m) => m[0]!)
        .toSet();
    if (nombres.isNotEmpty) return nombres.any(salida.contains);
    return RegExp(r'\b(?:error|excepci[oó]n|lanz\w+|throws?|raises?)\b', caseSensitive: false)
            .hasMatch(objetivo)
        ? obtenido(salida) == null
        : null;
  }

  /// Lo que devolvió el programa, según la salida de una prueba que falla.
  static String? obtenido(String salida) =>
      (RegExp(r'expected .+?, got (.+)').firstMatch(salida)?[1] ??
              RegExp(r"AssertionError: (.+) != '\u00a7'").firstMatch(salida)?[1] ??
              RegExp(r'Actual: (.+)').firstMatch(salida)?[1] ??
              RegExp(r'^\s*left: (.+)$', multiLine: true).firstMatch(salida)?[1])
          ?.trim();

  static final _forma = RegExp(
      r'SyntaxError|ReferenceError|NameError|LoadError|ImportError|'
      r'ModuleNotFoundError|IndentationError|NoMethodError|Sin aserciones|'
      r'not a function|Módulo no disponible|undefined: |redeclared|'
      r'build failed|syntax error|Failed to load|Compilation failed|'
      r'has no attribute|imported and not used|could not compile');

  /// El caso no se puede ejecutar: no dice nada del código.
  static bool malEscrito(String salida) => _forma.hasMatch(salida);

  /// El caso sin la cabecera, para enseñarlo.
  static String cuerpo(String archivo, String ruta) {
    final i = _formas[_lengua(ruta)]?.$1.firstMatch(archivo)?.start ?? 0;
    return archivo.substring(i).trim();
  }

  static const sistemaCuenta =
      'Calculas a mano qué debe devolver un programa según su encargo.';

  /// Afirmaciones con valor esperado: el esperado va detrás (o delante en Ruby).
  static final _afirma = <String, (RegExp, bool)>{
    'js': (
      RegExp(r'\bassert\.(?:equal|strictEqual|deepEqual|deepStrictEqual)\('),
      false
    ),
    'py': (RegExp(r'\bself\.assertEqual\('), false),
    'dart': (RegExp(r'\bexpect\('), false),
    'rb': (RegExp(r'\bassert_equal[ (]'), true),
    'rs': (RegExp(r'\bassert_eq!\('), false),
  };

  /// El [archivo] antes del valor esperado, ese valor y lo que sigue; `null` si el caso
  /// no tiene exactamente una afirmación de igualdad.
  static (String, String, String)? huecoEsperado(String archivo, String ruta) {
    if (_lengua(ruta) == 'go') {
      final g = _afirmaGo.allMatches(archivo).toList();
      if (g.length != 1 || RegExp(r'\bt\.(?:Fatal|Error)').allMatches(archivo).length != 1) {
        return null;
      }
      final b = g.single.end - 3, a = b - g.single[3]!.length;
      return (archivo.substring(0, a), g.single[3]!, archivo.substring(b));
    }
    final forma = _afirma[_lengua(ruta)];
    if (forma == null) return null;
    final m = forma.$1.allMatches(archivo).toList();
    if (m.length != 1) return null;
    // Límites de los argumentos, sin contar lo que hay en paréntesis y textos.
    final ini = m.single.end;
    final parentesis = archivo[ini - 1] == '(';
    final cortes = <int>[];
    var nivel = 0, fin = archivo.length;
    String? comilla;
    for (var i = ini; i < archivo.length; i++) {
      final c = archivo[i];
      if (comilla != null) {
        if (c == r'\') {
          i++;
        } else if (c == comilla) {
          comilla = null;
        }
      } else if (c == '"' || c == "'" || c == '`') {
        comilla = c;
      } else if ('([{'.contains(c)) {
        nivel++;
      } else if (')]}'.contains(c)) {
        if (--nivel < 0) {
          fin = i;
          break;
        }
      } else if (c == ',' && nivel == 0) {
        cortes.add(i);
      } else if (c == '\n' && nivel == 0 && !parentesis) {
        fin = i;
        break;
      }
    }
    if (cortes.isEmpty || comilla != null) return null;
    final (a, b) = forma.$2
        ? (ini, cortes.first)
        : (cortes.first + 1, cortes.length > 1 ? cortes[1] : fin);
    if (archivo.substring(a, b).trim().isEmpty) return null;
    return (
      '${archivo.substring(0, a)}${forma.$2 ? '' : ' '}',
      archivo.substring(a, b).trim(),
      archivo.substring(b)
    );
  }

  static final _sinTocar = RegExp(
      r'\b(?:no|sin|nunca)\s+(?:se\s+)?(?:modifi|muta|alter|cambi)\w*[^.;]*'
      r'\b(?:recib|entrada|original|argument|par[aá]metro|lista|objeto|array|diccionario)|'
      r"\b(?:without|not|never|n't)\s+(?:modif|mutat|alter|chang)\w*",
      caseSensitive: false);

  /// ¿Pide que el programa no cambie lo que recibe?
  static bool pideNoTocar(String exigencia) => _sinTocar.hasMatch(exigencia);

  /// Un caso que mira solo si la llamada de [archivo] cambia sus argumentos. No hace falta
  /// saber qué devuelve: se comparan antes y después. `null` si no recibe listas ni objetos.
  static String? sinTocar(String archivo, String ruta) {
    final lengua = _lengua(ruta), h = huecoEsperado(archivo, ruta);
    if (h == null || lengua != 'py' && lengua != 'js') return null;
    final abre = _afirma[lengua]!.$1.allMatches(h.$1).last;
    final m = RegExp(r'\s*([\w.]+)\(').matchAsPrefix(h.$1, abre.end);
    if (m == null) return null;
    final (fin, partes) = _elementos(h.$1, m.end - 1);
    if (fin < 0 || !partes.any((x) => x.startsWith('[') || x.startsWith('{'))) return null;
    if (partes.any((x) => RegExp(r'^(?:\*|\.\.\.|\w+\s*=)').hasMatch(x))) return null;
    final f = m[1]!, datos = '[${partes.join(', ')}]';
    // Lo que sigue al valor esperado: el paréntesis de la afirmación y el resto.
    final resto = h.$3.substring(h.$3.indexOf(')') + 1);
    final antes = h.$1.substring(0, abre.start);
    if (lengua == 'js') {
      return '$antes(() => { const entrada = $datos; const copia = typeof structuredClone === '
          "'function' ? structuredClone(entrada) : JSON.parse(JSON.stringify(entrada)); "
          'try { $f(...entrada); } catch {} assert.deepEqual(entrada, copia); })()$resto';
    }
    final s = antes.substring(antes.lastIndexOf('\n') + 1);
    if (s.trim().isNotEmpty) return null;
    return '${antes}entrada = $datos\n${s}copia = __import__("copy").deepcopy(entrada)\n'
        '${s}try:\n$s    $f(*entrada)\n${s}except Exception:\n$s    pass\n'
        '${s}self.assertEqual(entrada, copia)$resto';
  }

  /// `if d := f(); d != 4 {`: así afirma Go, sin una función para ello.
  static final _afirmaGo = RegExp(r'\bif (\w+) := ([^\n]+?); \1 != ([^\n]+?) \{\n');

  /// El caso con un valor imposible en el [hueco], para leer en la salida qué da el
  /// programa. Rust no compara cosas de tipos distintos: ahí se escribe el valor.
  static String sonda((String, String, String) hueco, String ruta) {
    final (antes, _, despues) = hueco;
    if (_lengua(ruta) == 'go') {
      final d = RegExp(r'(\w+) != $').firstMatch(antes)!;
      return '${antes.substring(0, d.start)}true {\n\t\tt.Fatalf("\\nActual: %#v", ${d[1]})\n'
          '${despues.replaceFirst(RegExp(r'^ \{\n'), '')}';
    }
    if (_lengua(ruta) != 'rs') return '$antes"\u00a7"$despues';
    const abre = 'assert_eq!(';
    final i = antes.lastIndexOf(abre);
    final dado = antes.substring(i + abre.length).trimRight();
    return '${antes.substring(0, i)}panic!("\\n  left: {:?}", '
        '${dado.substring(0, dado.length - 1)}$despues';
  }

  static final _firma = RegExp(
      r'^\s*(?:(?:export|async|static|public|pub|const|final)\s+)*'
      r'(?:(?:function|class|def|func|fn)\b.*|\w[\w<>?\[\] ]*\([^;{}]*\)\s*(?:\{|=>).*'
      r'|(?:exports\.)?\w+\s*=.*=>.*)$',
      multiLine: true);
  static final _control =
      RegExp(r'^\s*(?:if|for|while|switch|catch|return|else|constructor)\b');

  /// Solo los nombres y los parámetros: con el cuerpo delante, un modelo pequeño
  /// repite el fallo del código en vez de calcular lo que pide el encargo.
  static String firmas(Iterable<String> codigo) => [
        for (final c in codigo)
          for (final m in _firma.allMatches(c))
            if (!_control.hasMatch(m[0]!))
              m[0]!.replaceFirst(RegExp(r'\s*(?:=>|\{).*$'), '').trimRight()
      ].join('\n');

  /// El caso con un nombre neutro. Al cambiar los datos, el suyo ya no vale: con «la
  /// primera página es la 1», el modelo calcula mal la segunda (medido).
  static String sinNombre(String caso) => caso
      .replaceFirstMapped(RegExp(r'''\b(test|it)\((['"`])(?:(?!\2).)*\2'''), (m) => '${m[1]}(${m[2]}caso${m[2]}')
      .replaceFirst(RegExp(r'\bdef test_\w+'), 'def test_caso')
      .replaceFirst(RegExp(r'\bfunc Test\w+'), 'func TestCaso')
      .replaceFirst(RegExp(r'\bfn \w+'), 'fn caso');

  /// Pide el valor sin enseñar ni el esperado ni lo que da el código nuevo.
  static String peticionCuenta({
    required String objetivo,
    required String suite,
    required Map<String, String> codigoAntes,
    required String caso,
  }) =>
      'Encargo: $objetivo\n\n'
      'Funciones del código:\n```\n${firmas(codigoAntes.values)}\n```\n\n'
      'Ejemplos ya comprobados, no los repases:\n```\n$suite\n```\n\n'
      // Los comentarios suelen llevar escrita la cuenta que se quiere comprobar.
      'Caso con un hueco:\n```\n${sinNombre(caso.replaceAll(RegExp(r'^\s*(?://|#(?!\[)).*\n', multiLine: true), ''))}\n```\n\n'
      '¿Qué valor va en ____ cuando el código ya cumple el encargo? Haz la cuenta '
      'solo del hueco, en 5 líneas como mucho, sin escribir código ni títulos, y '
      'termina con una línea «VALOR: » seguida solo del valor, escrito como en el código.';

  /// El valor de la respuesta. De [esperado] solo se mira si es un texto, para
  /// poner las comillas que el modelo suele olvidar.
  static String? valorCalculado(String salida, String esperado) {
    final m = RegExp(r'VALOR:?\**:?[ \t]*(.+)').allMatches(salida).lastOrNull;
    final v = m?[1]
        ?.replaceAll(RegExp(r'^[`*«\s]+|[`*»\s;]+$'), '')
        .trim();
    if (v == null || v.isEmpty || v.contains('____')) return null;
    final texto = RegExp(r'''^(['"]).*\1$''').hasMatch(esperado);
    return texto && !RegExp(r'''^['"`]''').hasMatch(v)
        ? '"${v.replaceAll('"', r'\"')}"'
        : v;
  }
}
