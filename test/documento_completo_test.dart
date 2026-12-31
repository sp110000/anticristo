// Documentos: escribir, dar formato, colocar en páginas e ir y volver del archivo.
// CREAR_SALIDA guarda lo hecho, para abrirlo con otro programa.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/crear/documento.dart';
import 'package:lili/services/crear/edicion.dart';
import 'package:lili/services/crear/estilo.dart';
import 'package:lili/services/crear/grafico.dart';
import 'package:lili/services/crear/lienzo.dart';
import 'package:lili/services/crear/maqueta.dart';

/// Cada letra mide medio cuerpo: las cuentas salen a mano.
class Regla extends Lienzo {
  final textos = <(String, double, double)>[];
  @override
  double ancho(String t, Letra l) => t.length * (l.cuerpo ?? 11) / 2;
  @override
  void texto(String t, double x, double y, Letra l) => textos.add((t, x, y));
  @override
  void girado(double cx, double cy, double grados, void Function() f) => f();
  @override
  void recortado(double x, double y, double w, double h, void Function() f) =>
      f();
  @override
  void imagen(Uint8List bytes, double x, double y, double w, double h,
      {double opaco = 1}) {}
  @override
  void poligono(List<Punto> p,
      {int? relleno,
      int? borde,
      double grueso = 1,
      bool cerrado = true,
      bool aRayas = false,
      double opaco = 1}) {}
}

final punto = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAQAAAACCAYAAAB/qH1jAAAAEUlEQVR4nGP8z8Dwn4GBgQEADQYB/6wM8JkAAAAASUVORK5CYII=');

Edicion e(String guion, Sitio s, [Sitio? a]) {
  final x = Edicion(Documento.leer(guion)!.parrafos, const Sitio(0, 0));
  return a == null ? x.va(s) : x.elige(s, a);
}

List<String> textos(Edicion e) => [for (final p in e.parrafos) p.texto];

void main() {
  test('escribir, partir y juntar', () {
    var x = e('# Hola\n\nuno dos', const Sitio(0, 4));
    x = x.parte();
    expect(x.parrafo.tipo, TipoParrafo.texto, reason: 'tras un título, texto');
    x = x.escribe('a').escribe('b');
    expect(textos(x), ['Hola', 'ab', 'uno dos']);
    x = x.adelante();
    expect(textos(x), ['Hola', 'abuno dos']);
    expect(x.cursor, const Sitio(1, 2));
    x = x.parte().atras();
    expect(textos(x), ['Hola', 'abuno dos']);
    x = x.elige(const Sitio(0, 2), const Sitio(1, 5));
    expect(x.textoElegido, 'la\nabuno');
    x = x.escribe('!');
    expect(textos(x), ['Ho! dos']);
    expect(x.parrafo.tipo, TipoParrafo.titulo);
    expect(x.cursor, const Sitio(0, 3));
    expect(x.atras(palabraEntera: true).parrafo.texto, ' dos');
    // Un emoji se borra entero.
    expect(textos(e('a😀', const Sitio(0, 3)).atras()), ['a']);
  });

  test('las listas: empezar con un guion, bajar de nivel y terminar', () {
    var x =
        const Edicion([Parrafo.vacio()], Sitio(0, 0)).escribe('-').escribe(' ');
    expect(x.parrafo.tipo, TipoParrafo.punto);
    x = x.escribe('uno').parte();
    expect(x.parrafo.tipo, TipoParrafo.punto);
    x = x.conParrafo((p) => p.con(nivel: 1)).parte();
    expect(x.parrafo.nivel, 0);
    x = x.parte();
    expect(x.parrafo.tipo, TipoParrafo.texto);
    expect(
        Maqueta.numeros(
            Documento.leer('1. a\n   1. b\n   2. c\n2. d\n\nx\n\n1. e')!
                .parrafos),
        [1, 1, 2, 2, 0, 1]);
    expect(Maqueta.marcaDe(1, 2), 'b.');
    expect(Maqueta.marcaDe(2, 4), 'iv.');
  });

  test('el formato llega justo a lo elegido', () {
    var x = e('uno dos\n\ntres', const Sitio(0, 4), const Sitio(1, 2));
    x = x.conLetra((l) => l.con(negrita: true, color: 0xC62828));
    expect(x.parrafos[0].rico.marcado, 'uno **dos**');
    expect(x.parrafos[1].rico.marcado, '**tr**es');
    expect(x.letra.color, 0xC62828);
    // Sin nada elegido, vale para lo siguiente que se escriba.
    x = x
        .va(const Sitio(1, 4))
        .conLetra((l) => l.con(cursiva: true))
        .escribe('!');
    expect(x.parrafos[1].rico.marcado, '**tr**es*!*');
    expect(x.escribe('?').parrafos[1].rico.marcado, '**tr**es*!?*');
    // Detrás de un enlace se sigue escribiendo texto normal.
    x = e('ve aqui', const Sitio(0, 3), const Sitio(0, 7))
        .conLetra((l) => l.con(enlace: 'https://a.es'))
        .va(const Sitio(0, 7))
        .escribe('.');
    expect(x.parrafo.rico.tramos.last.letra.enlace, isNull);
  });

  test('tablas: escribir en una celda, filas, columnas y unir', () {
    var x = e('a\n\n| 1 | 2 |\n|---|---|\n| 3 | 4 |', const Sitio(1, 1, 1, 0));
    x = x.escribe('x').parte().escribe('y');
    expect(x.celda!.rico.texto, '3x\ny');
    expect(x.siguiente(x.cursor), const Sitio(1, 0, 1, 1));
    x = x.conTabla((t) => t.ponColumna(1).ponFila(0));
    var t = x.parrafo.tabla!;
    expect((t.filas.length, t.columnas), (3, 3));
    expect(t.anchos.reduce((a, b) => a + b), closeTo(1, 1e-9));
    t = t.une(1, 0);
    expect(t.filas[1].map((c) => c.columnas), [2, 1]);
    expect(t.quitaColumna(0).filas[1].map((c) => c.columnas), [1, 1]);
    expect(t.separa(1, 0).filas[1], hasLength(3));
    // Copiar un trozo y pegarlo fuera hace otra tabla; borrar vacía las celdas.
    x = e('a\n\n| 1 | 2 |\n|---|---|\n| 3 | 4 |', const Sitio(1, 0, 0, 0),
        const Sitio(1, 1, 1, 0));
    expect(x.textoElegido, '1\n3');
    final f = x.fragmento;
    expect(f.single.tabla!.columnas, 1);
    expect(x.borra().parrafos[1].tabla!.filas[1][0].rico.esVacio, isTrue);
    expect(x.borra().parrafos[1].tabla!.filas[1][1].rico.texto, '4');
    expect(x.va(const Sitio(0, 1)).pega(f).parrafos.map((p) => p.tipo), [
      TipoParrafo.texto,
      TipoParrafo.tabla,
      TipoParrafo.texto,
      TipoParrafo.tabla
    ]);
  });

  test('pegar, insertar y borrar objetos', () {
    var x = e('hola mundo', const Sitio(0, 5));
    x = x.pegaTexto('a\nb\nc ');
    expect(textos(x), ['hola a', 'b', 'c mundo']);
    expect(x.cursor, const Sitio(2, 2));
    expect(
        e('x', const Sitio(0, 1))
            .pegaTexto('1\t2\n3\t4')
            .parrafos[1]
            .tabla!
            .columnas,
        2);
    x = e('hola mundo', const Sitio(0, 5))
        .inserta(Parrafo.imagen(Imagen.de(punto)!));
    expect(x.parrafos.map((p) => p.tipo),
        [TipoParrafo.texto, TipoParrafo.imagen, TipoParrafo.texto]);
    expect(x.cursor, const Sitio(2, 0));
    x = x.atras();
    expect(x.cursor, const Sitio(1, 1), reason: 'primero se pone al lado');
    expect(textos(x.atras()), ['hola ', 'mundo']);
    // Elegir por encima de la imagen se la lleva.
    expect(textos(x.elige(const Sitio(0, 2), const Sitio(2, 1)).borra()),
        ['houndo']);
    // Escribir al lado de una imagen abre un párrafo.
    expect(textos(x.escribe('z')), ['hola ', '', 'z', 'mundo']);
  });

  test('buscar y reemplazar conservan la letra', () {
    final x = e('**Ana** y ana\n\n| ANA |\n|---|', const Sitio(0, 0));
    final b = x.busca('ana')!;
    expect((b.a, b.b), (const Sitio(0, 0), const Sitio(0, 3)));
    expect(b.busca('ana')!.busca('ana')!.a, const Sitio(1, 0, 0, 0));
    final r = x.reemplaza('ana', 'Eva');
    expect(r.cuantas, 3);
    expect(r.edicion.parrafos[0].rico.marcado, '**Eva** y Eva');
  });

  test('las líneas: cursor, justificado y palabra más larga que la línea', () {
    final l = Regla();
    const letra = Letra(cuerpo: 10);
    final li = reparte(l, Rico.de('aaaa bbbb cccc'), 50, letra);
    expect(li.map((x) => (x.desde, x.hasta)), [(0, 10), (10, 14)]);
    expect(li[0].ancho, 45);
    expect(li[0].xDe(l, 5, 50, Alinea.izquierda), 25);
    expect(li[0].xDe(l, 5, 50, Alinea.justificado), 30,
        reason: 'el espacio se estira');
    expect(li[0].letraEn(l, 27, 50, Alinea.izquierda), 5);
    expect(li[1].xDe(l, 14, 50, Alinea.derecha), 50);
    expect(reparte(l, Rico.de('x' * 25), 50, letra), hasLength(3));
    expect(
        reparte(l, Rico.de('a\n\nb'), 50, letra).map((x) => (x.desde, x.hasta)),
        [(0, 1), (2, 2), (3, 4)]);
  });

  test('las páginas: el título va con su texto y el índice dice dónde', () {
    final l = Regla();
    final d = Documento([
      const Parrafo.vacio(TipoParrafo.indice),
      for (var i = 0; i < 60; i++) ...[
        if (i % 10 == 0) Parrafo(TipoParrafo.apartado, 'Parte $i'),
        Parrafo(TipoParrafo.texto, 'palabra ' * 40),
      ],
    ], pagina: const Pagina(pie: '{página} de {páginas}'));
    final m = d.maqueta(l);
    expect(m.paginas, greaterThan(4));
    for (final r in m.renglones) {
      expect(
          r.y + r.alto, lessThanOrEqualTo(d.pagina.alto - d.pagina.abajo + .6));
    }
    // Ningún título es lo último de su página.
    for (final (i, r) in m.renglones.indexed) {
      if (d.parrafos[r.de.p].tipo == TipoParrafo.apartado) {
        expect(m.renglones[i + 1].pagina, r.pagina);
      }
    }
    m.dibuja(l, 1);
    expect(l.textos.map((t) => t.$1), contains('2 de ${m.paginas}'));
    l.textos.clear();
    m.dibuja(l, 0);
    final titulo = m.renglones
        .lastWhere((r) => d.parrafos[r.de.p].tipo == TipoParrafo.apartado);
    expect(l.textos.map((t) => t.$1), contains('${titulo.pagina + 1}'));
  });

  test('un punto lleva a su letra y una letra a su punto', () {
    final l = Regla();
    final d = Documento.leer(
        '# T\n\n${'palabra ' * 60}\n\n- uno\n\n| a | b |\n|---|---|\n| c | d |')!;
    final m = d.maqueta(l), x = Edicion(d.parrafos, const Sitio(0, 0));
    var s = x.principioDe(0), vistos = 0;
    while (true) {
      final (p, cx, cy, h) = m.cursor(s);
      final v = m.en(p, cx, cy + h / 2);
      // Al final de una línea y al principio de la siguiente es el mismo sitio.
      expect(v == s || v.mismo(s) && m.renglonDe(s)!.linea.desde == s.i, isTrue,
          reason: '$s → $v');
      vistos++;
      final n = x.siguiente(s);
      if (n == s) break;
      s = n;
    }
    expect(vistos, greaterThan(480));
    // Bajar y subir por la misma vertical.
    final abajo = m.vecino(const Sitio(0, 0), true, 100)!;
    expect(abajo.p, 1);
    expect(m.vecino(abajo, false, 71)!.p, 0);
    expect(m.vecino(const Sitio(3, 0, 1, 1), true, 0), isNull);
  });

  test('el archivo conserva todo el formato', () {
    const letra = Letra(
        cursiva: true,
        subrayado: true,
        tachado: true,
        color: 0x1565C0,
        resalte: 0xFFF176,
        familia: 'Arial',
        cuerpo: 15);
    final d = Documento([
      const Parrafo.rico(TipoParrafo.titulo, Rico.vacio)
          .con(rico: Rico.de('Informe & <más>')),
      Parrafo(TipoParrafo.subtitulo, 'Sub'),
      const Parrafo.vacio(TipoParrafo.indice),
      Parrafo.rico(
          TipoParrafo.texto,
          Rico([
            const Tramo('normal '),
            const Tramo('raro', letra),
            const Tramo(' H'),
            const Tramo('2', Letra(altura: -1)),
            const Tramo('O\ty\notra línea '),
            const Tramo('aquí', Letra(enlace: 'https://ejemplo.es/?a=1&b=2')),
          ]),
          alinea: Alinea.justificado,
          interlinea: 1.5,
          antes: 6,
          despues: 20,
          nivel: 1,
          fondo: 0xFFF3E0),
      Parrafo(TipoParrafo.apartado, 'Uno'),
      Parrafo(TipoParrafo.menor, 'Menor'),
      Parrafo(TipoParrafo.cita, 'Cita'),
      Parrafo(TipoParrafo.numero, 'a'),
      Parrafo(TipoParrafo.numero, 'b').con(nivel: 1),
      Parrafo(TipoParrafo.punto, 'c').con(nivel: 2),
      Parrafo.imagen(Imagen.de(punto, 'Una foto')!,
          ancho: .5, alinea: Alinea.derecha),
      const Parrafo.vacio(TipoParrafo.salto),
      Parrafo.grafico(Grafico.ejemplo.con(titulo: 'Ventas'), ancho: .75),
      Parrafo.tabla(Tabla([
        [
          CeldaTexto(Rico.de('Cosa')),
          CeldaTexto(Rico.de('Precio')),
          CeldaTexto.vacia
        ],
        [
          CeldaTexto(Rico.de('Todo'), columnas: 2, fondo: 0xD6E9FB),
          CeldaTexto(Rico.marcado('**9** €'), alinea: Alinea.derecha)
        ]
      ], anchos: [
        .5, .3, .2 //
      ], borde: 0x1B5E20)),
      Parrafo(TipoParrafo.texto, 'Fin'),
    ],
        formas: aspectos['Azul']!,
        pagina: const Pagina(
            ancho: 841.9,
            alto: 595.3,
            izquierda: 50,
            cabecera: 'Informe',
            pie: 'Página {página} de {páginas}'));
    final b = d.docx();
    if (Platform.environment['CREAR_SALIDA'] case final s?) {
      File('$s/completo.docx').writeAsBytesSync(b);
    }
    final v = Documento.abrir(b, 'Informe');
    expect(v.avisos, isEmpty);
    expect(v.guion, d.guion);
    expect(v.parrafos.map((p) => p.tipo), d.parrafos.map((p) => p.tipo));
    final x = v.parrafos[3];
    expect(x.rico.tramos.map((t) => (t.t, t.letra)),
        d.parrafos[3].rico.tramos.map((t) => (t.t, t.letra)));
    expect((x.alinea, x.interlinea, x.antes, x.despues, x.nivel, x.fondo),
        (Alinea.justificado, 1.5, 6.0, 20.0, 1, 0xFFF3E0));
    expect(v.parrafos.sublist(7, 10).map((p) => p.nivel), [0, 1, 2]);
    final i = v.parrafos[10];
    expect(i.ancho, closeTo(.5, .01));
    expect((i.alinea, i.imagen!.descripcion), (Alinea.derecha, 'Una foto'));
    expect(i.imagen!.proporcion, closeTo(.5, .01));
    expect(v.parrafos[12].grafico!.titulo, 'Ventas');
    expect(v.parrafos[12].grafico!.series.single.valores, [4, 7, 5]);
    final t = v.parrafos[13].tabla!;
    expect(t.anchos.first, closeTo(.5, .01));
    expect((t.borde, t.cabecera), (0x1B5E20, true));
    expect(t.filas[1][0].columnas, 2);
    expect(t.filas[1][0].fondo, 0xD6E9FB);
    expect(t.filas[1][1].rico.marcado, '**9** €');
    expect(v.formas[TipoParrafo.apartado]!.letra.color, 0x1565C0);
    expect((v.pagina.tumbada, v.pagina.izquierda.round(), v.pagina.pie),
        (true, 50, 'Página {página} de {páginas}'));
    // Otra vuelta no cambia nada.
    expect(Documento.abrir(v.docx(), 'x').guion, d.guion);
  });

  test('un cambio del modelo conserva el formato y las imágenes', () {
    final d = Documento([
      Parrafo(TipoParrafo.titulo, 'T'),
      Parrafo.rico(
          TipoParrafo.texto, Rico.de('igual', const Letra(color: 0xC62828)),
          alinea: Alinea.centro),
      Parrafo.imagen(Imagen.de(punto)!),
      Parrafo(TipoParrafo.texto, 'cambia'),
      const Parrafo.grafico(Grafico.ejemplo),
    ], pagina: const Pagina(pie: 'p'));
    expect(d.guion, contains('![imagen 2]'));
    final n =
        d.tras(Documento.leer('# T\nnuevo\nigual\n![imagen 2]\ncambiado')!)
            as Documento;
    expect(n.parrafos.map((p) => p.tipo), [
      TipoParrafo.titulo, TipoParrafo.texto, TipoParrafo.texto,
      TipoParrafo.imagen, //
      TipoParrafo.texto, TipoParrafo.grafico
    ]);
    expect(n.parrafos[2].alinea, Alinea.centro);
    expect(n.parrafos[2].rico.tramos.single.letra.color, 0xC62828);
    expect(n.pagina.pie, 'p');
  });

  test('cuenta y otros formatos', () {
    final d =
        Documento.leer('# Uno dos\n\nTres, cuatro 5.\n\n| seis |\n|---|')!;
    expect((d.cuenta.palabras, d.cuenta.parrafos), (6, 3));
    expect(
        Documento.deTexto(latin1.encode('año\notro'), 'x').texto, 'año\notro');
    expect(Imagen.de(utf8.encode('esto no es una imagen')), isNull);
  });
}
