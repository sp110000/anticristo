// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/gramatica_code.dart
//
// Gramáticas GBNF de Code. El motor no deja salir un token que no encaje, así
// que una respuesta solo puede fallar por quedarse corta, no por el formato.

import 'dart:convert';

abstract final class GramaticaCode {
  // Con espacios sin límite detrás, un modelo pequeño se queda ahí hasta agotar la respuesta.
  static const pienso =
      r'''pienso ::= ("<think>" ([^<] | "<" [^/])* "</think>" | "<|channel>" ([^<] | "<" [^c])* "<channel|>") [ \n]{0,8}''';

  // Un bloque termina en una línea que empieza por ```: el código no puede.
  // Tampoco empieza por {"tool": metían la acción dentro del archivo. Ni por
  // ["tool", que es lo que escribía Qwen 2.5 Coder 3B al cerrarle lo otro.
  // El razonamiento se admite antes: los modelos que piensan empeoran sin él.
  static const _comun = r'''
bloque ::= "```" [a-zA-Z0-9+#-]* "\n" primera linea* "```\n"
primera ::= ([^`{\[ \t\n] [^\n]* | [{\[] ([^" \n] [^\n]*)?) "\n"
linea ::= ([^`\n] [^\n]* | "`" [^`\n] [^\n]* | "``" [^`\n] [^\n]* | "`" | "``")? "\n"
''' '$pienso\n';

  static String _texto(String s) => jsonEncode(s);

  /// Un solo archivo de código.
  static final codigo = 'root ::= pienso? bloque\n'
      '${_comun.replaceFirst(RegExp(r'primera ::= .*'), r'primera ::= ([^`{\[ \t\n] [^\n]* | "[" ([^" \n] [^\n]*)?) "\n"')}';

  /// De uno a tres cambios: qué líneas y las que van en su lugar. Solo se escribe lo
  /// nuevo: al pedir la función entera, un modelo pequeño la copiaba igual.
  static String lineas({bool archivo = false}) => '''
root ::= pienso? causa cambio (cambio cambio?)?
causa ::= "Causa: " [^\\n]{1,300} "\\n"
cambio ::= ("Líneas " [1-9] [0-9]{0,5} "-" [1-9] [0-9]{0,5}${archivo ? ' | "Archivo nuevo " [a-zA-Z0-9_./-]+' : ''}) "\\n" codigo
codigo ::= "```" [a-zA-Z0-9+#-]* "\\n" linea* "```\\n"
linea ::= ([^`\\n] [^\\n]* | "`" [^`\\n] [^\\n]* | "``" [^`\\n] [^\\n]* | "`" | "``")? "\\n"
$pienso
''';

  /// Lista de 1 a [max] archivos nuevos con [extension]: «ruta: qué hace».
  static String archivos(String extension, {int max = 4}) => '''
root ::= pienso? fila${List.generate(max - 1, (_) => ' (fila').join()}${')?' * (max - 1)}
fila ::= [a-zA-Z] [a-zA-Z0-9_]* ${_texto('.$extension: ')} [^\\n]+ "\\n"
$_comun''';

  /// Acciones de una ronda. Solo existen los archivos que existen: con pocos,
  /// sus rutas van en la gramática. [bloque]: también vale el código suelto.
  static String acciones(Iterable<String> editables, Iterable<String> todos,
      {bool bloque = false, bool borra = false, bool mueve = false}) {
    String rutas(Iterable<String> n) => n.isEmpty || n.length > 60
        ? r'[^"\\\n]+'
        : n.map((r) => _texto(r)).join(' | ');
    return '''
root ::= pienso? causa? ${bloque ? '(bloque | acciones)' : 'acciones'}
causa ::= "Causa: " [^\\n]+ "\\n"+
acciones ::= accion (accion (accion (accion (accion accion?)?)?)?)?
accion ::= (escribe | cambia | mira | busca |${borra ? ' borra |' : ''}${mueve ? ' mueve |' : ''} acaba) "\\n"*
escribe ::= "{\\"tool\\":\\"write\\",\\"file\\":\\"" nueva "\\"}\\n" bloque
cambia ::= "{\\"tool\\":\\"replace\\",\\"file\\":\\"" editable "\\"}\\n" bloque bloque
mira ::= "{\\"tool\\":\\"read\\",\\"file\\":\\"" cualquiera "\\",\\"line\\":" [0-9]+ "}\\n"
busca ::= "{\\"tool\\":\\"" ("search" | "refs") "\\",\\"query\\":\\"" [^"\\\\\\n]+ "\\"}\\n"
acaba ::= "{\\"final\\":\\"" [^"\\\\\\n]+ "\\"}\\n"
${borra ? 'borra ::= "{\\"tool\\":\\"delete\\",\\"file\\":\\"" editable "\\"}\\n"\n' : ''}'''
'''${mueve ? 'mueve ::= "{\\"tool\\":\\"move\\",\\"file\\":\\"" editable "\\",\\"to\\":\\"" nueva "\\"}\\n"\n' : ''}'''
'''nueva ::= [a-zA-Z0-9_./-]+
editable ::= ${rutas(editables)}
cualquiera ::= ${rutas(todos)}
$_comun''';
  }
}
