// Diapositivas: colocar, cambiar de tema y de diseño, animar, e ir y volver del archivo.
// CREAR_SALIDA guarda lo hecho; CREAR_AJENOS, una carpeta con .pptx de otros programas.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/crear/edicion.dart';
import 'package:lili/services/crear/estilo.dart';
import 'package:lili/services/crear/grafico.dart';
import 'package:lili/services/crear/lienzo.dart';
import 'package:lili/services/crear/presentacion.dart';

class Regla extends Lienzo {
  final textos = <(String, double, double, double?)>[];
  var formas = 0;
  @override
  double ancho(String t, Letra l) => t.length * (l.cuerpo ?? 11) / 2;
  @override
  void texto(String t, double x, double y, Letra l) =>
      textos.add((t, x, y, l.cuerpo));
  @override
  void girado(double cx, double cy, double grados, void Function() f) => f();
  @override
  void recortado(double x, double y, double w, double h, void Function() f) =>
      f();
  @override
  void imagen(Uint8List bytes, double x, double y, double w, double h,
          {double opaco = 1}) =>
      formas++;
  @override
  void poligono(List<Punto> p,
          {int? relleno,
          int? borde,
          double grueso = 1,
          bool cerrado = true,
          bool aRayas = false,
          double opaco = 1}) =>
      formas++;
}

final punto = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAQAAAACCAYAAAB/qH1jAAAAEUlEQVR4nGP8z8Dwn4GBgQEADQYB/6wM8JkAAAAASUVORK5CYII=');

Presentacion completa() {
  final p = Presentacion.leer(
      'título: Los volcanes\nlámina: Qué son & <más>\n- **Salida** de magma\n  - Dentro\nnotas: Saludar.\nlámina: Datos\n- a\n- b')!;
  final img = Imagen.de(punto, 'Un volcán')!;
  return p.con(numeros: true, pie: 'Curso', laminas: [
    p.laminas[0],
    p.laminas[1].con(
        transicion: Transicion.empuje,
        segundos: 12,
        notas: 'Saludar.\nPreguntar.',
        piezas: [
          p.laminas[1].piezas[0],
          p.laminas[1].piezas[1]
              .con(entrada: Entrada.funde, turno: 1, porParrafos: true),
          Pieza(600, 200, 200, 90,
              forma: FormaPieza.derecha,
              relleno: const Fondo(0xF47230),
              borde: 0x123456,
              grueso: 3,
              giro: 30,
              sombra: true,
              opaco: .8,
              entrada: Entrada.sube,
              turno: 2,
              ancla: Ancla.medio,
              texto: [Parrafo(TipoParrafo.texto, 'Sube')]),
          const Pieza(500, 400, 200, 60,
              forma: FormaPieza.linea,
              borde: 0x257DE0,
              grueso: 2,
              rayas: true,
              espejoV: true,
              puntaFin: true,
              entrada: Entrada.aparece,
              turno: 2),
          const Pieza(700, 350, 100, 80,
              forma: FormaPieza.libre,
              borde: 0x111111,
              trazo: [(0, 0), (.5, 1), (1, .25)]),
        ]),
    p.laminas[2].con(
        fondo: const Fondo(0xFFF3E0, hasta: 0xFFCC80, grados: 45),
        oculta: true,
        piezas: [
          p.laminas[2].piezas[0],
          Pieza(80, 160, 300, 150, imagen: img, recorte: (
            i: .1, a: 0, d: .2, b: 0 //
          )),
          Pieza(420, 160, 460, 200,
              grafico: Grafico.ejemplo.con(titulo: 'Ventas')),
          Pieza.tabla(
              80,
              380,
              500,
              Tabla([
                [CeldaTexto(Rico.de('Cosa')), CeldaTexto(Rico.de('Precio'))],
                [
                  CeldaTexto(Rico.de('uno\ndos'), fondo: 0xD6E9FB),
                  CeldaTexto(Rico.marcado('**9** €'), alinea: Alinea.derecha)
                ],
                [CeldaTexto(Rico.de('junta'), columnas: 2)]
              ], anchos: [
                .7,
                .3
              ])),
          Pieza.texto(620, 400, 250, 'Suelto',
              letra: const Letra(
                  cuerpo: 28,
                  color: 0xC62828,
                  cursiva: true,
                  familia: 'Courier New',
                  enlace: 'https://ejemplo.es/?a=1&b=2')),
        ]),
  ]);
}

void main() {
  final salida = Platform.environment['CREAR_SALIDA'];

  test('el archivo conserva los objetos, el texto y las animaciones', () {
    for (final (n, t) in Tema.todos.indexed) {
      var p = completa().conTema(t);
      p = p.con(laminas: [
        ...p.laminas.take(2),
        p.laminas[2]
            .con(fondo: const Fondo(0xFFF3E0, hasta: 0xFFCC80, grados: 45))
      ]);
      final b = p.pptx();
      if (salida != null) {
        File('$salida/pase-$n.pptx').writeAsBytesSync(p.con(
            laminas: [for (final l in p.laminas) l.con(oculta: false)]).pptx());
      }
      final v = Presentacion.abrir(b, 'x');
      expect(v.avisos, isEmpty);
      expect(v.guion, p.guion);
      expect(identical(v.tema, t), isTrue, reason: t.nombre);
      expect((v.ancho, v.alto, v.numeros, v.pie), (960, 540, true, 'Curso'));
      for (final (i, l) in p.laminas.indexed) {
        final o = v.laminas[i];
        expect((o.diseno, o.notas, o.transicion, o.segundos, o.oculta, o.decor),
            (l.diseno, l.notas, l.transicion, l.segundos, l.oculta, null));
        // Un hueco vacío no estorba, pero sigue ahí.
        expect(o.piezas.length, l.piezas.length, reason: '${t.nombre} $i');
        for (final (k, a) in l.piezas.indexed) {
          final c = o.piezas[k], donde = '${t.nombre} $i/$k';
          expect(
              [
                c.x,
                c.y,
                c.w,
                c.h,
                c.giro,
                a.borde == null ? a.grueso : c.grueso
              ].indexed.every((e) =>
                  (e.$2 - [a.x, a.y, a.w, a.h, a.giro, a.grueso][e.$1]).abs() <
                  .01),
              isTrue,
              reason: donde);
          expect((
            c.forma, c.papel, c.borde, c.relleno?.color, c.opaco, c.sombra, //
            c.rayas, c.espejoV, c.puntaFin, c.ancla, c.entrada, c.turno,
            c.porParrafos, c.recorte
          ), (
            a.forma, a.papel, a.borde, a.relleno?.color, a.opaco, a.sombra, //
            a.rayas, a.espejoV, a.puntaFin, a.ancla, a.entrada, a.turno,
            a.porParrafos, a.recorte
          ), reason: donde);
          expect(c.llano, a.llano);
          if (a.tabla == null) {
            expect([
              for (final q in c.texto)
                for (final r in q.rico.tramos) (r.t, r.letra)
            ], [
              for (final q in a.texto)
                for (final r in q.rico.tramos) (r.t, r.letra)
            ], reason: donde);
            expect(
                c.texto.map(
                    (q) => (q.tipo, q.nivel, q.alinea, q.antes, q.despues)),
                a.texto.map(
                    (q) => (q.tipo, q.nivel, q.alinea, q.antes, q.despues)));
          }
        }
      }
      final ultima = v.laminas.last;
      expect((ultima.fondo!.hasta, ultima.fondo!.grados), (0xFFCC80, 45));
      expect(ultima.piezas[1].imagen!.descripcion, 'Un volcán');
      expect(ultima.piezas[2].grafico!.titulo, 'Ventas');
      final tb = ultima.piezas[3].tabla!;
      expect(tb.anchos.first, closeTo(.7, .001));
      expect(tb.filas[1][0].fondo, 0xD6E9FB);
      expect(tb.filas[1][1].rico.marcado, '**9** €');
      expect(tb.filas[1][1].alinea, Alinea.derecha);
      expect(tb.filas[2].single.columnas, 2);
      expect(v.laminas[1].piezas[4].trazo, hasLength(3));
      // Otra vuelta no cambia nada.
      expect(Presentacion.abrir(v.pptx(), 'x').guion, p.guion);
    }
  });

  test('las animaciones: qué se ve tras cada toque', () {
    final l = completa().laminas[1];
    expect(l.pasos, 3, reason: 'dos ideas y, juntas, la flecha y la línea');
    expect(l.visibles(0).keys, [0, 4]);
    expect(l.visibles(1)[1], 1);
    expect(l.visibles(2)[1], 2);
    expect(l.visibles(3).keys.toSet(), {0, 1, 2, 3, 4});
  });

  test('un texto largo se encoge hasta caber y una caja suelta no', () {
    final p = Pieza(0, 0, 200, 100,
        relleno: const Fondo(0xFFFFFF),
        texto: [Parrafo(TipoParrafo.texto, 'palabra ' * 40)]);
    final l = Regla(), a = Acomodo(l, p, Tema.normal);
    expect(a.k, lessThan(.7));
    expect(a.m.fin * a.k, lessThanOrEqualTo(100 - 7.2 + .6));
    expect(Acomodo(l, p.con(relleno: null), Tema.normal).k, 1);
    // Un punto lleva a su letra.
    for (final i in [0, 7, 100, 300]) {
      final (x, y, h) = a.cursor(Sitio(0, i));
      expect(a.en(x + .1, y + h / 2).i, i);
    }
  });

  test('tocar un objeto girado y una línea', () {
    const p = Pieza(100, 100, 200, 20, giro: 90);
    expect(p.contiene(200, 30), isTrue);
    expect(p.contiene(120, 110), isFalse);
    const l = Pieza(0, 0, 100, 100, forma: FormaPieza.linea);
    expect(l.contiene(50, 52), isTrue);
    expect(l.contiene(80, 20), isFalse);
    expect(l.con(espejoV: true).contiene(80, 20), isTrue);
  });

  test('todas las formas caben en su caja y vuelven iguales', () {
    for (final f in FormaPieza.values) {
      for (final (w, h) in [(200.0, 100.0), (60.0, 150.0)]) {
        for (final (x, y) in f.puntos(10, 20, w, h)) {
          expect(x, inInclusiveRange(9.5, 10 + w + .5), reason: '$f');
          // El pico del bocadillo sale por debajo.
          expect(y, inInclusiveRange(19.5, 20 + h * 1.13), reason: '$f');
        }
      }
    }
  });

  test('cambiar de tema, de diseño y de medidas', () {
    final p = completa();
    final t = Tema.todos.firstWhere((t) => t.nombre == 'Noche');
    final n = p.conTema(t);
    expect(n.laminas[1].piezas[2].relleno!.color, t.acentos[0]);
    expect(n.laminas[1].piezas[2].borde, 0x123456, reason: 'no era del tema');
    final d = p.conDiseno(p.laminas[1], Diseno.columnas);
    expect(d.piezas.where((x) => x.papel == Papel.ideas), hasLength(2));
    expect(d.puntos, p.laminas[1].puntos);
    expect(d.piezas.length, 6);
    // Al volver, la columna vacía desaparece.
    expect(p.conDiseno(d, Diseno.contenido).piezas.length, 5);
    final c = p.conMedidas(720, 540);
    expect(c.laminas[1].piezas[0].w, closeTo(960 * .86 * .75, .1));
    final (w, h) = (c.laminas[2].piezas[1].w, c.laminas[2].piezas[1].h);
    expect(w / h, closeTo(2, .01), reason: 'una foto no se deforma');
  });

  test('un cambio del modelo conserva los objetos y el sitio', () {
    final p = completa();
    final n = p.tras(Presentacion.leer(
            'título: Los volcanes\nlámina: Nueva\n- x\nlámina: Qué son & <más>\n- Salida de magma\n- Otra\nnotas: Hola')!)
        as Presentacion;
    expect(n.laminas.map((l) => l.titulo),
        ['Los volcanes', 'Nueva', 'Qué son & <más>']);
    expect(n.laminas[2].piezas.length, 5);
    expect(n.laminas[2].puntos, ['Salida de magma', 'Otra']);
    expect(
        n.laminas[2].piezas[1].texto.first.rico.marcado, '**Salida** de magma');
    expect(n.laminas[2].notas, 'Hola');
    expect(n.pie, 'Curso');
  });

  test('se dibuja: número y pie, menos en la portada', () {
    final p = completa(), l = Regla();
    p.dibuja(l, 0);
    expect(l.textos.map((t) => t.$1), isNot(contains('Curso')));
    p.dibuja(l, 1);
    expect(l.textos.map((t) => t.$1), containsAll(['Curso', '2']));
    expect(p.laminas[1].pasos, 3);
  });

  final ajenos = Platform.environment['CREAR_AJENOS'];
  test('archivos de otros programas', () {
    for (final f in Directory(ajenos!).listSync().whereType<File>()) {
      if (!f.path.endsWith('.pptx')) continue;
      final p = Presentacion.abrir(f.readAsBytesSync(), 'x');
      stdout.writeln('${f.uri.pathSegments.last}: ${p.laminas.length} láminas, '
          '${p.laminas.map((l) => '${l.titulo}|${l.piezas.map((p) => p.nombre).join(',')}').join(' ; ')} ${p.avisos}');
      final v = Presentacion.abrir(p.pptx(), 'x');
      expect(v.guion, p.guion);
      if (salida != null) {
        File('$salida/ajeno-${f.uri.pathSegments.last}')
            .writeAsBytesSync(p.pptx());
      }
    }
  }, skip: ajenos == null);
}
