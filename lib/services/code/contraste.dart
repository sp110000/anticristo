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
      out.add('$cabeza$caso${forma.$2}');
    }
    return out.take(6).toList();
  }

  /// Lo que va antes de los casos. En JavaScript, la de las pruebas del
  /// proyecto con los `require` del código que haya escrito el modelo; en los
  /// demás, la del modelo si trae sus import.
  static String _cabecera(String modelo, String suite, String lengua) {
    if (lengua != 'js') {
      return RegExp(r'\b(import|require|package)\b').hasMatch(modelo)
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

  static final _forma = RegExp(
      r'SyntaxError|ReferenceError|NameError|LoadError|ImportError|'
      r'ModuleNotFoundError|IndentationError|NoMethodError|Sin aserciones|'
      r'not a function|Módulo no disponible|undefined: |redeclared|'
      r'build failed|syntax error|Failed to load|Compilation failed|'
      r'has no attribute|imported and not used');

  /// El caso no se puede ejecutar: no dice nada del código.
  static bool malEscrito(String salida) => _forma.hasMatch(salida);

  /// El caso sin la cabecera, para enseñarlo.
  static String cuerpo(String archivo, String ruta) {
    final i = _formas[_lengua(ruta)]?.$1.firstMatch(archivo)?.start ?? 0;
    return archivo.substring(i).trim();
  }
}
