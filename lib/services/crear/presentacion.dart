// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/presentacion.dart
//
// Una presentación: láminas con objetos y un tema. El modelo escribe un guion por líneas;
// aquí se reparte en láminas, y la persona sigue sobre ellas.
//
//   título: Los volcanes
//   lámina: Qué son
//   - Aberturas por las que sale magma
//   notas: Empezar con una foto del Etna.

import 'dart:math' as math;
import 'dart:typed_data';

import '../code/gramatica_code.dart';
import 'documento.dart';
import 'estilo.dart';
import 'lienzo.dart';
import 'lienzo_pdf.dart';
import 'obra.dart';
import 'pieza.dart';
import 'pptx.dart';

export 'parrafo.dart';
export 'pieza.dart';

class Lamina {
  final List<Pieza> piezas;
  final Diseno diseno;
  final String notas;

  /// `null`: el del tema.
  final Fondo? fondo;

  /// Los adornos de un archivo ajeno; `null`, los del tema.
  final List<Pieza>? decor;
  final Transicion transicion;

  /// Pasa sola a los segundos dichos.
  final double? segundos;
  final bool oculta;
  const Lamina(this.piezas,
      {this.diseno = Diseno.vacia,
      this.notas = '',
      this.fondo,
      this.decor,
      this.transicion = Transicion.ninguna,
      this.segundos,
      this.oculta = false});

  static const _no = Object();
  Lamina con(
          {List<Pieza>? piezas,
          Diseno? diseno,
          String? notas,
          Object? fondo = _no,
          Object? decor = _no,
          Transicion? transicion,
          Object? segundos = _no,
          bool? oculta}) =>
      Lamina(piezas ?? this.piezas,
          diseno: diseno ?? this.diseno,
          notas: notas ?? this.notas,
          fondo: identical(fondo, _no) ? this.fondo : fondo as Fondo?,
          decor: identical(decor, _no) ? this.decor : decor as List<Pieza>?,
          transicion: transicion ?? this.transicion,
          segundos: identical(segundos, _no)
              ? this.segundos
              : (segundos as num?)?.toDouble(),
          oculta: oculta ?? this.oculta);

  Lamina conPieza(int i, Pieza p) => con(piezas: [...piezas]..[i] = p);

  String get titulo =>
      piezas
          .where((p) => p.papel.esTitulo)
          .firstOrNull
          ?.llano
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim() ??
      '';

  List<Parrafo> get _ideas => [
        for (final p in piezas)
          if (p.papel == Papel.ideas)
            for (final x in p.texto)
              if (x.tipo.conTexto && !x.rico.esVacio) x
      ];
  List<String> get puntos =>
      [for (final x in _ideas) x.texto.replaceAll('\n', ' ')];

  /// Cuántos toques hacen falta para verla entera.
  int get pasos => _turnos.fold(0, (n, t) => n + t.length);

  /// Por cada toque, qué piezas salen y hasta qué párrafo.
  List<List<Map<int, int?>>> get _turnos {
    final orden = {
      for (final p in piezas)
        if (p.entrada != Entrada.ninguna) p.turno
    }.toList()
      ..sort();
    return [
      for (final t in orden)
        () {
          final de = [
            for (final (i, p) in piezas.indexed)
              if (p.entrada != Entrada.ninguna && p.turno == t) i
          ];
          final n = de.fold(
              1,
              (n, i) => piezas[i].porParrafos
                  ? math.max(n, piezas[i].texto.length)
                  : n);
          return [
            for (var k = 1; k <= n; k++)
              {for (final i in de) i: piezas[i].porParrafos ? k : null}
          ];
        }()
    ];
  }

  /// Lo que se ve tras [paso] toques: pieza → hasta qué párrafo (`null`, entera).
  /// Lo que no está en el mapa todavía no ha salido.
  Map<int, int?> visibles(int paso) {
    final v = <int, int?>{
      for (final (i, p) in piezas.indexed)
        if (p.entrada == Entrada.ninguna) i: null
    };
    for (final m in _turnos.expand((t) => t).take(paso)) {
      v.addAll(m);
    }
    return v;
  }
}

class Presentacion extends Obra {
  final String nombre;
  final List<Lamina> laminas;
  final Tema tema;
  final double ancho, alto;

  /// El número y un texto al pie de cada lámina, menos en la portada.
  final bool numeros;
  final String pie;
  @override
  final List<String> avisos;
  Presentacion(this.laminas,
      {this.nombre = '',
      Tema? tema,
      this.ancho = 960,
      this.alto = 540,
      this.numeros = false,
      this.pie = '',
      this.avisos = const []})
      : tema = tema ?? Tema.normal;

  factory Presentacion.vacia() => Presentacion(
      [Lamina(Diseno.portada.piezas(960, 540), diseno: Diseno.portada)]);

  Presentacion con(
          {List<Lamina>? laminas,
          Tema? tema,
          double? ancho,
          double? alto,
          bool? numeros,
          String? pie}) =>
      Presentacion(laminas ?? this.laminas,
          nombre: nombre,
          tema: tema ?? this.tema,
          ancho: ancho ?? this.ancho,
          alto: alto ?? this.alto,
          numeros: numeros ?? this.numeros,
          pie: pie ?? this.pie);

  @override
  String get titulo {
    final t = laminas.firstOrNull?.titulo ?? '';
    return t.isEmpty ? nombre : t;
  }

  // ───────────────────────────── Guion ─────────────────────────────

  static const instrucciones = '''
Escribes presentaciones. Usa el idioma de la petición. Responde solo con este formato, sin nada más:

título: <título de la presentación>
lámina: <título corto de la lámina>
- <idea en una frase corta>
- <otra idea>
notas: <lo que dirá quien presenta, una o dos frases>

Haz las láminas que se pidan; si no se dice, seis. De dos a cinco ideas por lámina, sin repetir. No inventes cifras ni fuentes.''';

  static const gramatica = '''
root ::= pienso? "título: " texto "\\n"+ lamina{2,20}
lamina ::= "lámina: " texto "\\n" punto punto punto? punto? punto? "notas: " texto "\\n"+
punto ::= "- " texto "\\n"
texto ::= [^ \\n] [^\\n]{0,240}
${GramaticaCode.pienso}
''';

  static final _marca = RegExp(
      r'^[#*\s]*(t[ií]tulo|l[aá]mina|diapositiva|notas?)(?:\s+\d+)?\s*:\s*',
      caseSensitive: false);

  static List<Pieza> _escribe(
          List<Pieza> piezas, String titulo, List<Parrafo> ideas) =>
      [
        for (final p in piezas)
          p.papel.esTitulo
              ? p.con(texto: [
                  Parrafo.rico(TipoParrafo.texto, Rico.marcado(titulo))
                ])
              : p.papel == Papel.ideas && ideas.isNotEmpty
                  ? p.con(texto: ideas)
                  : p
      ];

  /// Lee el guion, también a medio escribir. `null` si todavía no hay láminas.
  static Presentacion? leer(String guion) {
    var titulo = '';
    final laminas = <Lamina>[];
    String? actual;
    var puntos = <Parrafo>[], notas = '';
    void cierra() {
      if (actual case final t?) {
        laminas.add(Lamina(
            _escribe(Diseno.contenido.piezas(960, 540), t, puntos),
            diseno: Diseno.contenido,
            notas: notas));
      }
      puntos = [];
      notas = '';
    }

    String limpio(String s) => s.replaceAll('**', '').trim();
    for (final cruda in guion.split('\n')) {
      final l = cruda.trim();
      if (l.isEmpty || l.startsWith('```')) continue;
      final m = _marca.firstMatch(l);
      if (m != null) {
        final resto = limpio(l.substring(m.end));
        switch (m[1]!.toLowerCase()[0]) {
          case 't':
            if (titulo.isEmpty) titulo = resto;
          case 'n':
            notas = resto;
          default:
            cierra();
            actual = resto;
        }
      } else if (actual != null && RegExp(r'^[-*•]\s+').hasMatch(l)) {
        puntos.add(Parrafo.rico(TipoParrafo.punto,
            Rico.marcado(l.replaceFirst(RegExp(r'^[-*•]\s+'), '').trim()),
            nivel: cruda.length - cruda.trimLeft().length >= 2 ? 1 : 0));
      }
    }
    cierra();
    if (laminas.isEmpty) return null;
    return Presentacion([
      Lamina(
          _escribe(Diseno.portada.piezas(960, 540),
              titulo.isEmpty ? laminas.first.titulo : titulo, const []),
          diseno: Diseno.portada),
      ...laminas
    ]);
  }

  bool get _conPortada =>
      laminas.isNotEmpty &&
      laminas.first.piezas.any((p) => p.papel == Papel.titular);

  @override
  String get guion => [
        'título: $titulo',
        for (final l in laminas.skip(_conPortada ? 1 : 0)) ...[
          '',
          'lámina: ${l.titulo}',
          for (final p in l._ideas)
            '${p.nivel > 0 ? '  ' : ''}- ${p.rico.marcado.replaceAll('\n', ' ')}',
          if (l.notas.isNotEmpty)
            'notas: ${l.notas.replaceAll(RegExp(r'\s*\n\s*'), ' ')}',
        ],
      ].join('\n');

  /// Lo que ha cambiado el modelo es texto: el sitio, las imágenes y el tema siguen.
  @override
  Obra tras(Obra nueva) {
    if (nueva is! Presentacion) return nueva;
    final viejas = laminas.skip(_conPortada ? 1 : 0).toList();
    final nuevas = nueva.laminas.skip(1).toList();
    final libres = {for (var i = 0; i < viejas.length; i++) i};
    final par = <int, int>{};
    for (final (i, n) in nuevas.indexed) {
      // La del mismo sitio si se llama igual; si no, otra con ese nombre.
      final c = i < viejas.length && viejas[i].titulo == n.titulo
          ? i
          : libres.where((k) => viejas[k].titulo == n.titulo).firstOrNull;
      if (c != null && libres.remove(c)) par[i] = c;
    }
    // Con el título cambiado: la que estaba en su lugar.
    if (nuevas.length == viejas.length) {
      for (var i = 0; i < nuevas.length; i++) {
        if (!par.containsKey(i) && libres.remove(i)) par[i] = i;
      }
    }
    Lamina junta(Lamina v, Lamina n) {
      List<Parrafo> pone(List<Parrafo> antes, List<Parrafo> ahora) => [
            for (final (i, p) in ahora.indexed)
              antes.where((x) => x.texto == p.texto).firstOrNull ??
                  () {
                    final como = i < antes.length ? antes[i] : antes.lastOrNull;
                    return como == null
                        ? p
                        : como.con(
                            tipo: como.tipo,
                            nivel: p.nivel,
                            rico: Rico.de(
                                p.texto,
                                como.rico.tramos.firstOrNull?.letra ??
                                    const Letra()));
                  }()
          ];
      final cajas = v.piezas.where((p) => p.papel == Papel.ideas).length;
      var quedan = n._ideas, i = 0;
      return v.con(notas: n.notas.isEmpty ? v.notas : n.notas, piezas: [
        for (final p in v.piezas)
          if (p.papel.esTitulo && n.titulo.isNotEmpty)
            p.con(texto: pone(p.texto, [Parrafo(TipoParrafo.texto, n.titulo)]))
          else if (p.papel == Papel.ideas)
            () {
              final cuantas = ++i == cajas
                  ? quedan.length
                  : math.min(p.texto.length, quedan.length);
              final mias = quedan.take(cuantas).toList();
              quedan = quedan.skip(cuantas).toList();
              return mias.isEmpty && p.texto.isNotEmpty
                  ? p.con(texto: [p.texto.first.con(rico: Rico.vacio)])
                  : p.con(texto: pone(p.texto, mias));
            }()
          else
            p
      ]);
    }

    final portada = Lamina(nueva.laminas.first.piezas, diseno: Diseno.portada);
    return con(laminas: [
      if (_conPortada) junta(laminas.first, portada.con(notas: '')),
      for (final (i, n) in nuevas.indexed)
        par[i] == null ? _aMedida(n, 960, 540) : junta(viejas[par[i]!], n),
    ]);
  }

  // ───────────────────────────── Cambios ─────────────────────────────

  /// Una lámina hecha para otro tamaño.
  Lamina _aMedida(Lamina l, double w, double h) {
    if (w == ancho && h == alto) return l;
    final kx = ancho / w, ky = alto / h, k = math.min(kx, ky);
    Pieza de(Pieza p) => p.con(
        x: p.x * kx,
        y: p.y * ky,
        w: p.esObjeto ? p.w * k : p.w * kx,
        h: p.esObjeto ? p.h * k : p.h * ky);
    return l.con(
        piezas: [for (final p in l.piezas) de(p)],
        decor: l.decor == null ? null : [for (final p in l.decor!) de(p)]);
  }

  Presentacion conMedidas(double w, double h) {
    final n = con(ancho: w, alto: h);
    return n
        .con(laminas: [for (final l in laminas) n._aMedida(l, ancho, alto)]);
  }

  /// Otro tema: los colores que eran del viejo pasan a ser los del nuevo.
  Presentacion conTema(Tema t) {
    final de = tema.paleta, a = t.paleta;
    int color(int c) {
      final i = de.indexOf(c);
      return i < 0 ? c : a[i];
    }

    Rico rico(Rico r) => Rico([
          for (final x in r.tramos)
            Tramo(
                x.t,
                x.letra.color == null
                    ? x.letra
                    : x.letra.con(color: color(x.letra.color!)))
        ]);
    Pieza pieza(Pieza p) => p.con(
            relleno: p.relleno?.cambia(color),
            borde: p.borde == null ? null : color(p.borde!),
            texto: [
              for (final x in p.texto)
                x.tabla == null
                    ? x.con(rico: rico(x.rico))
                    : x.con(
                        tabla: x.tabla!.con(
                            borde: x.tabla!.borde == null
                                ? null
                                : color(x.tabla!.borde!),
                            filas: [
                            for (final f in x.tabla!.filas)
                              [
                                for (final c in f)
                                  c.con(
                                      rico: rico(c.rico),
                                      fondo: c.fondo == null
                                          ? null
                                          : color(c.fondo!))
                              ]
                          ]))
            ]);
    return con(tema: t, laminas: [
      for (final l in laminas)
        l.con(
            piezas: [for (final p in l.piezas) pieza(p)],
            decor: null,
            fondo: l.fondo?.imagen != null ? l.fondo : null)
    ]);
  }

  /// La misma lámina con otro diseño: lo escrito pasa a los sitios nuevos.
  Lamina conDiseno(Lamina l, Diseno d) {
    final sitios = d.piezas(ancho, alto);
    final quedan = [...l.piezas];
    final out = <Pieza>[];
    Pieza? toma(bool Function(Pieza) f) {
      final i = quedan.indexWhere(f);
      return i < 0 ? null : quedan.removeAt(i);
    }

    for (final s in sitios) {
      final p = s.papel.esTitulo
          ? toma((p) => p.papel.esTitulo)
          : toma((p) => p.papel == s.papel);
      out.add(p == null
          ? s
          : p.con(
              papel: s.papel,
              x: s.x,
              y: s.y,
              w: s.w,
              h: s.h,
              ancla: s.ancla,
              giro: 0));
    }
    // Lo que no tiene sitio se queda donde estaba; lo que estaba vacío, sobra.
    return l.con(diseno: d, decor: null, piezas: [
      ...out,
      for (final p in quedan)
        if (p.papel == Papel.libre || p.escrita) p
    ]);
  }

  // ───────────────────────────── Dibujo ─────────────────────────────

  /// [ve]: pieza → hasta qué párrafo; las que faltan no se dibujan.
  /// [sin]: una pieza que dibuja otro.
  void dibuja(Lienzo l, int i, {Map<int, int?>? ve, int? sin}) {
    dibujaFondo(l, i);
    for (final (k, p) in laminas[i].piezas.indexed) {
      if (k == sin || ve != null && !ve.containsKey(k)) continue;
      dibujaPieza(l, p, temaDe(i), hastaParrafo: ve?[k]);
    }
  }

  Tema temaDe(int i) => tema.sobre(laminas[i].fondo);

  void dibujaFondo(Lienzo l, int i) {
    final x = laminas[i], f = x.fondo ?? tema.fondo, tema_ = temaDe(i);
    if (f.imagen case final b?) {
      // Que cubra la lámina entera sin deformarse.
      final m = Ooxml.medidas(b);
      final k = m == null ? 1.0 : math.max(ancho / m.$1, alto / m.$2);
      final w = m == null ? ancho : m.$1 * k, h = m == null ? alto : m.$2 * k;
      l.recortado(0, 0, ancho, alto,
          () => l.imagen(b, (ancho - w) / 2, (alto - h) / 2, w, h));
    } else {
      f.pinta(l, [(0, 0), (ancho, 0), (ancho, alto), (0, alto)]);
    }
    for (final p in x.decor ?? tema.decor(x.diseno, ancho, alto)) {
      dibujaPieza(l, p, tema_);
    }
    if (x.diseno == Diseno.portada) return;
    final letra = Letra(cuerpo: 12, color: tema_.suave, familia: tema_.familia);
    final y = alto * .935;
    if (pie.isNotEmpty) l.texto(pie, ancho * .07 + 7.2, y, letra);
    if (numeros) {
      l.textoEn('${i + 1}', ancho * .93 - 7.2, y, letra, Alinea.derecha);
    }
  }

  /// Todas las imágenes, para llevarlas a un PDF.
  Iterable<Uint8List> get imagenes sync* {
    for (final l in laminas) {
      if (l.fondo?.imagen case final b?) yield b;
      for (final p in [...l.piezas, ...?l.decor]) {
        if (p.imagen case final i?) yield i.bytes;
        if (p.relleno?.imagen case final b?) yield b;
      }
    }
  }

  // ───────────────────────────── Archivos ─────────────────────────────

  static Presentacion abrir(Uint8List b, String nombre) => abrePptx(b, nombre);

  @override
  List<Formato> get formatos => [
        (extension: 'pptx', boton: 'Guardar', bytes: pptx),
        (extension: 'pdf', boton: 'Guardar en PDF', bytes: pdf),
        (extension: 'pdf', boton: 'Guardar las notas en PDF', bytes: pdfNotas),
      ];

  Uint8List pptx() => guardaPptx(this);

  Future<Uint8List> pdf() => hacePdf([
        for (final (i, l) in laminas.indexed)
          if (!l.oculta)
            (ancho: ancho, alto: alto, pinta: (Lienzo z) => dibuja(z, i))
      ], titulo: titulo, imagenes: imagenes);

  /// Cada lámina con sus notas debajo, para quien presenta.
  Future<Uint8List> pdfNotas() => hacePdfCon((mide) {
        const pw = 595.3, ph = 841.9, m = 56.0;
        final k = (pw - 2 * m) / ancho;
        return [
          for (final (i, l) in laminas.indexed)
            (
              ancho: pw,
              alto: ph,
              pinta: (Lienzo z) {
                dibuja(Escalado(z, k, m, m), i);
                z.rect(m, m, ancho * k, alto * k, borde: 0xBBBBBB, grueso: .6);
                const letra = Letra(cuerpo: 12);
                final y = m + alto * k + 24;
                var yy = y;
                for (final li in reparte(
                    mide, Rico.de(l.notas), pw - 2 * m, letra,
                    interlinea: 1.2)) {
                  if (yy + li.alto > ph - m) break;
                  dibujaLinea(z, li, m, yy, pw - 2 * m, Alinea.izquierda);
                  yy += li.alto;
                }
                z.textoEn('${i + 1}', pw - m, ph - 40,
                    const Letra(cuerpo: 9, color: 0x666666), Alinea.derecha);
              }
            )
        ];
      }, titulo: titulo, imagenes: imagenes);
}
