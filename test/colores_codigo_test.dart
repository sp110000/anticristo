// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Los colores del código: qué es cada palabra, en cualquier lenguaje.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:highlight/languages/all.dart' show allLanguages;
import 'package:lili/app_colors.dart';
import 'package:lili/services/code/colores_codigo.dart';
import 'package:lili/widgets/code/editor_codigo.dart';
import 'package:lili/widgets/code/lineas_codigo.dart';

const C = ClaseCodigo.values;

/// La clase de cada palabra de [codigo], la primera vez que sale.
Map<String, String> _clases(String ruta, String codigo) => {
      for (final t in ColoresCodigo.de(codigo, ColoresCodigo.deRuta(ruta)).reversed)
        for (final p in RegExp(r'[\p{L}\p{N}_$@]+', unicode: true).allMatches(codigo.substring(t.ini, t.fin)).toList().reversed)
          p[0]!: t.clase.name
    };

void main() {
  void prueba(String ruta, String codigo, Map<String, String> pide) => test('distingue cada parte: $ruta', () {
        final c = _clases(ruta, codigo);
        expect({for (final k in pide.keys) k: c[k]}, pide);
      });

  prueba('a.dart', '''
// nota
class ChatScreen extends StatefulWidget {
  final String conversationId;
  const ChatScreen({super.key, required this.conversationId});
  int suma(int a) { var total = a + 12; lista.where(filtro).length; return calcula(total, orden: MAXIMO); }
}
final t = 'hola \$nombre'; bool f = true;
''', {
    'nota': 'comentario', 'class': 'clave', 'ChatScreen': 'tipo', 'String': 'tipo', 'int': 'tipo', 'required': 'clave',
    'conversationId': 'variable', 'suma': 'funcion', 'total': 'variable', '12': 'constante', 'where': 'funcion',
    'length': 'propiedad', 'calcula': 'funcion', 'orden': 'propiedad', 'MAXIMO': 'constante', 'hola': 'cadena', 'true': 'constante',
  });
  prueba('a.py', 'import os\nclass Caja(Base):\n    def abre(self, x: int):\n        self.total = suma(x) + 3.5\n        return None  # fin\n',
      {'import': 'clave', 'os': 'variable', 'Caja': 'tipo', 'abre': 'funcion', 'total': 'propiedad', 'suma': 'funcion', 'None': 'constante', 'fin': 'comentario', 'x': 'variable'});
  prueba('a.ts', 'export async function pide(u: string): Promise<Dato> {\n  const r = await fetch(u);\n  return r.cuerpo ?? nuevo<Dato>(`a`);\n}\n',
      {'export': 'clave', 'pide': 'funcion', 'string': 'tipo', 'Promise': 'tipo', 'r': 'variable', 'await': 'clave', 'fetch': 'funcion', 'cuerpo': 'propiedad', 'nuevo': 'funcion', 'a': 'cadena'});
  prueba('a.go', 'package main\nfunc Suma(a int) error {\n\tfmt.Println(a, x.Total)\n\treturn nil\n}\n',
      {'package': 'clave', 'Suma': 'funcion', 'fmt': 'variable', 'Println': 'funcion', 'Total': 'propiedad', 'nil': 'constante', 'a': 'variable'});
  prueba('a.rs', 'fn suma(a: u32) -> Option<u32> {\n    let b = a.pow(2);\n    println!("{}", b);\n    Some(b)\n}\n',
      {'fn': 'clave', 'suma': 'funcion', 'u32': 'tipo', 'Option': 'tipo', 'b': 'variable', 'pow': 'funcion', 'println': 'funcion'});
  prueba('a.cpp', '#include <vector>\nint suma(const Caja& c) { return c.total + p->lado + std::max(1, X_MAX); }\n',
      {'int': 'tipo', 'suma': 'funcion', 'Caja': 'tipo', 'total': 'propiedad', 'lado': 'propiedad', 'max': 'funcion', 'X_MAX': 'constante', 'return': 'clave'});
  prueba('A.java', 'public class Caja { private int total; int dame() { return this.total + Math.abs(total); } }\n',
      {'public': 'clave', 'Caja': 'tipo', 'total': 'variable', 'dame': 'funcion', 'abs': 'funcion', 'Math': 'tipo'});
  prueba('a.php', '<?php\nfunction suma(\$a) { return \$a + cuenta(\$b); }\n', {'function': 'clave', 'suma': 'funcion', r'$a': 'variable', 'cuenta': 'funcion'});
  prueba('a.sql', 'SELECT nombre, COUNT(id) FROM clientes WHERE edad > 3', {'SELECT': 'clave', 'nombre': 'variable', '3': 'constante'});
  prueba('a.html', '<div class="a"><script>const x = suma(1);</script></div>',
      {'div': 'etiqueta', 'class': 'propiedad', 'const': 'clave', 'x': 'variable', 'suma': 'funcion'});
  prueba('a.css', '.caja { color: red; }', {'caja': 'funcion', 'color': 'propiedad'});
  prueba('a.json', '{"total": 3, "vale": true}', {'total': 'propiedad', '3': 'constante', 'true': 'constante'});
  // Sin gramática en el paquete.
  prueba('a.zig', 'const std = @import("std");\npub fn suma(a: i32) i32 {\n  // nota\n  return calcula(a.lado) + 7;\n}\n',
      {'const': 'clave', 'std': 'variable', '@import': 'meta', 'suma': 'funcion', 'i32': 'tipo', 'nota': 'comentario', 'calcula': 'funcion', 'lado': 'propiedad', '7': 'constante'});

  test('la prosa y lo desconocido no se pintan', () {
    expect(ColoresCodigo.deRuta('LICENSE'), isNull);
    expect(ColoresCodigo.deRuta('notas.txt'), anyOf(isNull, 'plaintext'));
    expect(ColoresCodigo.deRuta('sub/Dockerfile'), 'dockerfile');
    expect(ColoresCodigo.deRuta('CMakeLists.txt'), 'cmake');
    expect(ColoresCodigo.de('Hola mundo (sí)', null).single.clase, ClaseCodigo.texto);
  });

  test('en todos los lenguajes los tramos cubren el texto, sin tocarlo', () {
    const s = "// a\nclass Ñu { f(x) { return \"\${x.y}\" + 'z' - 1; } } /* b */\r\n# c\n<a b='1'>t</a>\n\t日本(名)\u{1F600}\n";
    for (final l in [...allLanguages.keys, 'zig', 'v', 'sol']) {
      var i = 0;
      for (final t in ColoresCodigo.de(s, l)) {
        expect(t.ini, i, reason: l);
        expect(t.fin, greaterThan(t.ini), reason: l);
        i = t.fin;
      }
      expect(i, s.length, reason: l);
    }
  });

  test('por líneas, y al escribir los colores se mueven con su texto', () {
    const a = 'int uno = 1; /* a\nb */\n\nfoo(2);';
    final l = ColoresCodigo.porLineas(a, 'dart');
    expect(l, hasLength(4));
    expect([for (final (i, x) in a.split('\n').indexed) (l[i].lastOrNull?.fin ?? 0) == x.length], everyElement(isTrue));
    expect(l[1].first.clase, ClaseCodigo.comentario);
    expect(l[2], isEmpty);
    final r = math.Random(7);
    var antes = a, tramos = ColoresCodigo.de(a, 'dart');
    for (var n = 0; n < 400; n++) {
      final i = r.nextInt(antes.length + 1), j = math.min(antes.length, i + r.nextInt(4));
      final ahora = antes.replaceRange(i, j, 'ab(\n '.substring(0, r.nextInt(6)));
      tramos = ColoresCodigo.mueve(tramos, antes, ahora);
      expect(tramos.fold(0, (x, t) => t.ini == x ? t.fin : -1), ahora.length);
      antes = ahora;
      if (antes.isEmpty) break;
    }
  });

  test('todos se leen bien sobre los fondos donde salen', () {
    double luz(Color c) => c.computeLuminance();
    addTearDown(() => AppColors.oscuro = true);
    for (final oscuro in [true, false]) {
      AppColors.oscuro = oscuro;
      for (final f in [AppColors.bg, AppColors.surfaceGrey, AppColors.fondoAnadido, AppColors.fondoQuitado]) {
        for (final c in C) {
          final a = luz(AppColors.codigo(c)), b = luz(f);
          expect((math.max(a, b) + .05) / (math.min(a, b) + .05), greaterThanOrEqualTo(4.5), reason: '$c $f oscuro=$oscuro');
        }
      }
    }
  });

  test('tiempo de leer un archivo largo', () {
    final s = File('lib/services/code/estudio.dart').readAsStringSync();
    ColoresCodigo.de(s, 'dart');
    final r = Stopwatch()..start();
    final t = ColoresCodigo.de('$s ', 'dart');
    // ignore: avoid_print
    print('${s.length} letras: ${r.elapsedMilliseconds} ms, ${t.length} tramos');
    expect(t.map((x) => x.clase).toSet(), containsAll([ClaseCodigo.funcion, ClaseCodigo.variable, ClaseCodigo.propiedad]));
  });

  testWidgets('escribir en un archivo largo no espera a volver a leerlo', (t) async {
    final s = File('lib/services/code/estudio.dart').readAsStringSync();
    final c = ControladorCodigo(text: s, lenguaje: 'dart');
    int clases() => {for (final l in c.colores) for (final x in l) x.clase}.length;
    expect(clases(), greaterThan(6));
    c.text = '/* $s';
    expect(c.lineas.join('\n'), c.text);
    expect(clases(), greaterThan(6));
    await t.pump(const Duration(milliseconds: 300));
    expect(c.linea(3).$2.single.clase, ClaseCodigo.comentario);
    c.dispose();
  });

  for (final escala in [1.0, 1.7]) {
    testWidgets('lo que se dibuja cae sobre el texto del campo, a $escala', (t) async {
      final s = '${'ancho ' * 40}\nfinal ñu = "日本 مرحبا \u{1F600}"; // fin\n\n\tint x;\r\n${'fila\n' * 80}última';
      await t.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(escala)),
              child: Scaffold(
                  body: EditorCodigo(ruta: 'a.dart', texto: s, soloLectura: false, alCambiar: (_) {}, alPedir: (_, __) {})))));
      await t.pump();
      final campo = t.state<EditableTextState>(find.byType(EditableText)).renderEditable;
      final capa = t.widgetList<LineasCodigo>(find.byType(LineasCodigo)).last;
      final origen = t.getTopLeft(find.byWidget(capa));
      var ini = 0;
      for (final (i, l) in s.split('\n').indexed) {
        final p = campo.localToGlobal(campo.getLocalRectForCaret(TextPosition(offset: ini)).topLeft) - origen;
        expect(p.dx, closeTo(0, .6), reason: 'línea $i');
        final centro = campo.localToGlobal(campo.getLocalRectForCaret(TextPosition(offset: ini)).center).dy - origen.dy;
        expect(centro, closeTo(capa.margen + (i + .5) * capa.letra.alto, 2.5), reason: 'línea $i');
        ini += l.length + 1;
      }
      // La más larga no se parte.
      expect(campo.size.height, closeTo(s.split('\n').length * capa.letra.alto + 0, 1.5));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('con saltos de línea raros, los colores van en el propio campo', (t) async {
    final c = ControladorCodigo(text: 'int a;\u2028int b;', lenguaje: 'dart');
    expect(c.aparte, isFalse);
    late BuildContext x;
    await t.pumpWidget(Builder(builder: (b) {
      x = b;
      return const SizedBox();
    }));
    expect(c.buildTextSpan(context: x, withComposing: false).children!.length, greaterThan(3));
    c.dispose();
  });
}
