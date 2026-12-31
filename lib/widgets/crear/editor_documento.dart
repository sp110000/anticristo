// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/editor_documento.dart
//
// El documento se escribe sobre sus páginas, tal como se imprimirá. En una pantalla
// estrecha las páginas se ven como una tira con la letra grande.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/crear/docx.dart' show enlaceSeguro;
import '../../services/crear/documento.dart';
import '../../services/crear/edicion.dart';
import '../../services/crear/estilo.dart';
import '../../services/crear/formula.dart';
import '../../services/crear/grafico.dart';
import '../../services/crear/lienzo_pdf.dart' show aPng;
import '../../services/crear/maqueta.dart';
import '../../services/crear/obra.dart';
import '../../services/ruta_local.dart';
import '../icono_lili.dart';
import '../pedir_texto.dart';
import 'barra.dart';
import 'dialogo_grafico.dart';
import 'escritura.dart';
import 'lienzo_pantalla.dart';

const _marca = 0x257DE0;

/// Pide una imagen y la deja en un formato que abre cualquier programa.
Future<Imagen?> elegirImagen(BuildContext context) async {
  final r = await elegirOEscribir<Uint8List>(context,
      selector: () async => (await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'],
              withData: true))
          ?.files
          .single
          .bytes,
      porRuta: leerRuta,
      titulo: 'Imagen',
      pista: '/home/usuario/foto.jpg');
  if (r == null) return null;
  final i = Imagen.de(Ooxml.extension(r) == 'webp' ? await aPng(r) : r);
  if (i == null) {
    throw const FormatException('no es una imagen que se pueda abrir');
  }
  return i;
}

/// Buscar y cambiar en cualquier texto. [siguiente] devuelve si lo ha encontrado.
Future<void> buscarYReemplazar(BuildContext context,
    {required bool Function(String) siguiente,
    int Function(String, String)? cambia}) {
  final que = TextEditingController(), por = TextEditingController();
  var nota = '';
  return showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(builder: (ctx, pon) {
            void busca() =>
                pon(() => nota = siguiente(que.text) ? '' : 'No está.');
            return AlertDialog(
                alignment: Alignment.topRight,
                title: const Text('Buscar y reemplazar'),
                content: SizedBox(
                    width: 320,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: que,
                          autofocus: true,
                          decoration: InputDecoration(
                              labelText: 'Buscar', helperText: nota),
                          onSubmitted: (_) => busca()),
                      if (cambia != null)
                        TextField(
                            controller: por,
                            decoration: const InputDecoration(
                                labelText: 'Cambiar por')),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cerrar')),
                  if (cambia != null)
                    TextButton(
                        onPressed: () => pon(() {
                              final n = cambia(que.text, por.text);
                              nota = n == 0 ? 'No está.' : 'Cambiado $n veces.';
                            }),
                        child: const Text('Cambiar todo')),
                  FilledButton(
                      onPressed: busca, child: const Text('Siguiente')),
                ]);
          }));
}

class EditorDocumento extends StatefulWidget {
  final Documento documento;

  /// `null` mientras escribe el modelo.
  final void Function(Documento d, {bool tecleo})? alCambiar;
  final VoidCallback? deshacer, rehacer;
  const EditorDocumento(
      {super.key,
      required this.documento,
      this.alCambiar,
      this.deshacer,
      this.rehacer});

  @override
  State<EditorDocumento> createState() => EditorDocumentoState();
}

class EditorDocumentoState extends State<EditorDocumento> {
  final _foco = FocusNode(debugLabel: 'documento');
  final _alto = ScrollController(), _ancho = ScrollController();
  final _parpadeo = Parpadeo();
  final _lienzo = GlobalKey();
  late Edicion _e = Edicion(widget.documento.parrafos, const Sitio(0, 0));

  /// `null`: el que quepa.
  double? _zoom;

  /// `null`: según el ancho de la pantalla.
  bool? _paginas;
  Size _hueco = Size.zero;
  Maqueta? _m;
  Object? _claveM;

  Documento get _d => widget.documento;
  bool get _edita => widget.alCambiar != null;
  @visibleForTesting
  Edicion get edicion => _e;
  static bool get _tactil =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _e = _e.va(_e.finDe(0));
    _foco.addListener(() {
      _foco.hasFocus ? _parpadeo.empieza() : _parpadeo.para();
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(EditorDocumento oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(_d.parrafos, _e.parrafos)) return;
    // Lo que no se ha escrito aquí: el modelo, deshacer o un archivo abierto.
    final e = Edicion(_d.parrafos, const Sitio(0, 0));
    _e = e.elige(_e.ancla, _e.cursor);
  }

  @override
  void dispose() {
    _foco.dispose();
    _alto.dispose();
    _ancho.dispose();
    _parpadeo.dispose();
    super.dispose();
  }

  // ─────────────────────────────── Cambios ───────────────────────────────

  void _da(Edicion e, {bool tecleo = false}) {
    if (!_edita) return;
    final cambia = !identical(e.parrafos, _e.parrafos);
    setState(() => _e = e);
    if (_foco.hasFocus) _parpadeo.empieza();
    if (cambia) widget.alCambiar!(_d.con(parrafos: e.parrafos), tecleo: tecleo);
    WidgetsBinding.instance.addPostFrameCallback((_) => _alaVista());
  }

  void _con(Edicion Function(Edicion) f) {
    _da(f(_e));
    if (!_tactil || _foco.hasFocus) _foco.requestFocus();
  }

  void _documento(Documento d) => widget.alCambiar?.call(d);

  void _alaVista() {
    if (!mounted || !_alto.hasClients) return;
    final r = _enVista(_e.cursor);
    final p = _alto.position;
    if (r.top < 8) {
      _alto.jumpTo(math.max(0, p.pixels + r.top - 24));
    } else if (r.bottom > _hueco.height - 8) {
      _alto.jumpTo(math.min(p.maxScrollExtent,
          p.pixels + math.min(r.bottom - _hueco.height + 24, r.top - 24)));
    }
    if (_ancho.hasClients && _ancho.position.maxScrollExtent > 0) {
      final q = _ancho.position;
      if (r.left < 8 || r.left > _hueco.width - 8) {
        _ancho.jumpTo(
            (q.pixels + r.left - _hueco.width / 2).clamp(0, q.maxScrollExtent));
      }
    }
  }

  // ─────────────────────────────── Medidas ───────────────────────────────

  static const _entre = 18.0, _borde = 18.0;
  bool get _conPaginas => _paginas ?? _hueco.width >= 640;
  double get _z =>
      _zoom ??
      (_conPaginas
          ? math.min(1.35, math.max(.3, (_hueco.width - 36) / _d.pagina.ancho))
          : 1.45);
  double get _tira => math.max(120, (_hueco.width - 2 * _borde) / _z);
  double get _anchoTotal => _conPaginas
      ? math.max(_hueco.width, _d.pagina.ancho * _z + 36)
      : _hueco.width;
  double get _izq =>
      _conPaginas ? (_anchoTotal - _d.pagina.ancho * _z) / 2 : _borde;
  double _arriba(int pag) =>
      _conPaginas ? _entre + pag * (_d.pagina.alto * _z + _entre) : _borde;
  double get _dx => _ancho.hasClients ? _ancho.offset : 0;
  double get _dy => _alto.hasClients ? _alto.offset : 0;

  Maqueta _maqueta() {
    final k = (_d.formas, _d.pagina, _conPaginas ? null : _tira, _version);
    if (_m == null || _claveM != k || !identical(_m!.parrafos, _e.parrafos)) {
      _claveM = k;
      _m = Maqueta(_medidor, _e.parrafos,
          formas: _d.formas,
          pagina: _d.pagina,
          tira: _conPaginas ? null : _tira,
          titulo: _d.titulo);
    }
    return _m!;
  }

  /// Cambia al llegar las letras: lo medido con otra no vale.
  int get _version => LienzoPantalla.version;
  static final _medidor = LienzoPantalla(Canvas(ui.PictureRecorder()));

  (int, double, double) _enPagina(Offset p) {
    final x = (p.dx + _dx - _izq) / _z, y = p.dy + _dy;
    if (!_conPaginas) return (0, x, (y - _borde) / _z);
    final paso = _d.pagina.alto * _z + _entre;
    final pag =
        ((y - _entre / 2) / paso).floor().clamp(0, _maqueta().paginas - 1);
    return (pag, x, (y - _arriba(pag)) / _z);
  }

  Rect _enVista(Sitio s) {
    final (p, x, y, h) = _maqueta().cursor(s);
    return Rect.fromLTWH(
        _izq + x * _z - _dx, _arriba(p) + y * _z - _dy, 1, h * _z);
  }

  @visibleForTesting
  Offset puntoDe(Sitio s) =>
      (_lienzo.currentContext!.findRenderObject()! as RenderBox)
          .localToGlobal(_enVista(s).center);

  // ─────────────────────────────── Ratón y dedo ───────────────────────────────

  int _toques = 0, _hora = 0;
  Offset _desde = Offset.zero;
  bool _arrastra = false;
  (int, int)? _columna;
  Tabla? _tablaAntes;
  double? _tamanoAntes;

  Sitio _en(Offset p) {
    final (pag, x, y) = _enPagina(p);
    return _maqueta().en(pag, x, y);
  }

  void _baja(Offset p,
      {bool extiende = false, bool raton = true, int hora = 0}) {
    if (!_edita) return;
    _toques = hora - _hora < 400 && (p - _desde).distance < 8 ? _toques + 1 : 1;
    _hora = hora;
    _desde = p;
    final m = _maqueta();
    final (pag, x, y) = _enPagina(p);
    _columna = raton ? m.columnaEn(pag, x, y, 4 / _z) : null;
    if (_columna case (final q, _)?) {
      _tablaAntes = _e.parrafos[q].tabla;
      return;
    }
    if (_tiradorDe() case final t? when (t - p).distance < 14) {
      _tamanoAntes = _e.parrafos[_e.a.p].ancho;
      return;
    }
    final o = m.objetoEn(pag, x, y);
    if (o != null && !extiende) {
      _da(_e.elige(Sitio(o.p, 0), Sitio(o.p, 1)));
      if (_toques == 2) unawaited(_abreObjeto());
    } else {
      final s = m.en(pag, x, y);
      if (_toques == 2) {
        final (a, b) = _e.palabraEn(s);
        _da(_e.elige(a, b));
      } else if (_toques >= 3) {
        _da(_e.elige(s.en(0), s.en(1 << 30)));
      } else {
        _da(_e.va(s, extiende: extiende));
        _arrastra = raton;
      }
    }
    // Con Ctrl, un enlace se copia en vez de abrirse: aquí no se sale a internet.
    _foco.requestFocus();
  }

  void _mueve(Offset p) {
    if (_columna case (final q, final c)?) {
      final m = _maqueta(), t = _tablaAntes!;
      final d = (p.dx - _desde.dx) / _z / m.anchoTabla(q);
      final par = t.anchos[c] + t.anchos[c + 1];
      final double a = (t.anchos[c] + d)
          .clamp(math.min(.04, par / 2), par - math.min(.04, par / 2));
      _da(
          Edicion(
              [..._e.parrafos]..[q] = _e.parrafos[q].con(
                  tabla: t.con(
                      anchos: [...t.anchos]
                        ..[c] = a
                        ..[c + 1] = par - a)),
              _e.cursor,
              _e.ancla),
          tecleo: true);
      return;
    }
    if (_tamanoAntes case final w?) {
      final dentro = _maqueta().anchoTabla(_e.a.p) * _z;
      final centrada = (_e.parrafo.alinea ?? Alinea.centro) == Alinea.centro;
      _da(
          _e.conParrafo((x) => x.con(
              ancho: (w + (p.dx - _desde.dx) * (centrada ? 2 : 1) / dentro)
                  .clamp(.05, 1)
                  .toDouble())),
          tecleo: true);
      return;
    }
    if (!_arrastra) return;
    if (p.dy < 16 && _dy > 0) _alto.jumpTo(math.max(0, _dy - 14));
    if (p.dy > _hueco.height - 16) {
      _alto.jumpTo(math.min(_alto.position.maxScrollExtent, _dy + 14));
    }
    final s = _en(p);
    if (s != _e.cursor) setState(() => _e = _e.va(s, extiende: true));
  }

  void _suelta() {
    _arrastra = false;
    _columna = null;
    _tamanoAntes = null;
  }

  /// La esquina de la imagen o el gráfico elegido.
  Offset? _tiradorDe() {
    final p = _objeto;
    if (p == null || p.imagen == null && p.grafico == null) return null;
    final c =
        _maqueta().cuadros.where((c) => c.p == _e.a.p && c.objeto).firstOrNull;
    return c == null
        ? null
        : Offset(_izq + (c.x + c.ancho) * _z - _dx,
            _arriba(c.pagina) + (c.y + c.alto) * _z - _dy);
  }

  Parrafo? get _objeto =>
      _e.a.p == _e.b.p && !_e.a.enCelda && !_e.parrafo.tipo.conTexto
          ? _e.parrafo
          : null;

  Future<void> _abreObjeto() async {
    final p = _objeto;
    if (p?.grafico case final g?) {
      final n = await editarGrafico(context, g);
      if (n != null) _con((e) => e.conParrafo((x) => x.con(grafico: n)));
    } else if (p?.imagen case final i?) {
      final r = await pedirVarios(
          context, 'Imagen', [('Qué se ve en ella', i.descripcion)],
          nota: 'Lo lee quien no puede verla.');
      if (r != null) {
        _con((e) => e.conParrafo(
            (x) => x.con(imagen: Imagen(i.bytes, i.proporcion, r[0].trim()))));
      }
    }
  }

  Future<void> _menu(Offset global) async {
    if (!_edita) return;
    final caja = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final f = await showMenu<VoidCallback>(
        context: context,
        position:
            RelativeRect.fromRect(global & Size.zero, Offset.zero & caja.size),
        items: [
          for (final o in [
            if (!_e.vacia) ...[
              Orden('Cortar', _corta),
              Orden('Copiar', _copia)
            ],
            Orden('Pegar', _pega),
            Orden('Pegar sin formato', () => _pega(solo: true)),
            Orden('Elegir todo', () => _con((e) => e.todo)),
            if (_objeto?.grafico != null)
              Orden('Cambiar el gráfico…', _abreObjeto),
            if (_objeto?.imagen != null)
              Orden('Describir la imagen…', _abreObjeto),
            if (_e.cursor.enCelda) ..._ordenesTabla.take(6),
            if (!_e.vacia || _objeto != null)
              Orden(
                  'Borrar',
                  () => _con(
                      (e) => _objeto != null ? e.quitaParrafo() : e.borra())),
          ])
            PopupMenuItem(value: o.alTocar, height: 40, child: Text(o.texto))
        ]);
    f?.call();
  }

  void _copia() => Portapapeles.pon(_e);
  void _corta() {
    _copia();
    _con((e) => e.borra());
  }

  Future<void> _pega({bool solo = false}) async {
    final e = await Portapapeles.pega(() => _e, solo: solo);
    if (e != null && mounted) _con((_) => e);
  }

  // ─────────────────────────────── Órdenes ───────────────────────────────

  void _aviso(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  Future<void> _imagen() async {
    try {
      final i = await elegirImagen(context);
      if (i == null || !mounted) return;
      final m = Ooxml.medidas(i.bytes)!;
      // A su tamaño si es pequeña; si no, a lo ancho.
      _con((e) => e.inserta(Parrafo.imagen(i,
          ancho: (m.$1 * .75 / _d.pagina.util).clamp(.1, 1.0))));
    } catch (e) {
      if (mounted) _aviso('No se pudo poner la imagen: $e');
    }
  }

  Future<void> _tabla() async {
    final r = await pedirVarios(
        context, 'Tabla', [('Filas', '3'), ('Columnas', '3')]);
    if (r == null) return;
    final f = int.tryParse(r[0].trim()) ?? 3,
        c = int.tryParse(r[1].trim()) ?? 3;
    _con((e) =>
        e.inserta(Parrafo.tabla(Tabla.nueva(f.clamp(1, 200), c.clamp(1, 20)))));
  }

  Future<void> _enlace() async {
    final antes = _e.letra.enlace;
    final elegido = _e.vacia ? '' : _e.textoElegido;
    final r = await pedirVarios(context, 'Enlace', [
      if (_e.vacia) ('Texto', ''),
      ('Dirección', antes ?? (enlaceSeguro(elegido) ? elegido : 'https://'))
    ]);
    if (r == null) return;
    var u = r.last.trim();
    if (u.contains('@') && !u.contains('/')) {
      u = 'mailto:${u.replaceFirst('mailto:', '')}';
    }
    if (u.isEmpty || u == 'https://') {
      return _con((e) => e.conLetra((l) => l.con(enlace: null)));
    }
    if (!enlaceSeguro(u)) u = 'https://$u';
    _con((e) {
      if (!e.vacia) return e.conLetra((l) => l.con(enlace: u));
      final t = r.first.trim().isEmpty ? u : r.first.trim(), s = e.cursor;
      final n = e.escribe(t);
      final x = n
          .elige(n.cursor.en(n.cursor.i - t.length), n.cursor)
          .conLetra((l) => l.con(enlace: u));
      return x.va(s.en(n.cursor.i));
    });
  }

  Future<void> _grafico() async {
    // Con una tabla a mano, sus números.
    final t = _e.parrafo.tabla;
    final g = await editarGrafico(
        context,
        t == null
            ? Grafico.ejemplo
            : Grafico.ejemplo.conTabla([
                for (final f in t.filas) [for (final c in f) c.rico.texto]
              ]));
    if (g != null) _con((e) => e.inserta(Parrafo.grafico(g, ancho: .9)));
  }

  Future<void> _repetido() async {
    final p = _d.pagina;
    final r = await pedirVarios(context, 'Encabezado y pie',
        [('Encabezado', p.cabecera), ('Pie', p.pie)],
        nota:
            'Se repiten en todas las páginas. {página} es su número, {páginas} cuántas hay y {título} el del documento.');
    if (r != null) {
      _documento(
          _d.con(pagina: p.con(cabecera: r[0].trim(), pie: r[1].trim())));
    }
  }

  Future<void> _margenes() async {
    String cm(double p) =>
        (p / 28.3465).toStringAsFixed(1).replaceAll('.', ',');
    final p = _d.pagina;
    final r = await pedirVarios(context, 'Márgenes, en centímetros', [
      ('Arriba', cm(p.arriba)), ('Abajo', cm(p.abajo)),
      ('Izquierda', cm(p.izquierda)), ('Derecha', cm(p.derecha)) //
    ]);
    if (r == null) return;
    double v(String t, double si) =>
        ((leerNumero(t)?.valor ?? si / 28.3465) * 28.3465)
            .clamp(0, 280)
            .toDouble();
    final n = Pagina(
        ancho: p.ancho,
        alto: p.alto,
        arriba: v(r[0], p.arriba),
        abajo: v(r[1], p.abajo),
        izquierda: v(r[2], p.izquierda),
        derecha: v(r[3], p.derecha),
        cabecera: p.cabecera,
        pie: p.pie,
        alineaCabecera: p.alineaCabecera,
        alineaPie: p.alineaPie);
    if (n.util < 60 || n.alto - n.arriba - n.abajo < 60) {
      return _aviso('Con esos márgenes no queda sitio para escribir.');
    }
    _documento(_d.con(pagina: n));
  }

  Future<void> _espacios() async {
    final p = _e.parrafo, f = _d.formas[p.tipo] ?? const Forma(Letra());
    String n(double v) => escribirNumero(v);
    final r = await pedirVarios(context, 'Espacios del párrafo', [
      ('Entre líneas (1 = sencillo)', n(p.interlinea ?? f.interlinea)),
      ('Antes, en puntos', n(p.antes ?? f.antes)),
      ('Después, en puntos', n(p.despues ?? f.despues)),
    ]);
    if (r == null) return;
    final v = [for (final t in r) leerNumero(t)?.valor];
    _con((e) => e.conParrafo((x) => x.con(
        interlinea: v[0]?.clamp(.7, 5).toDouble(),
        antes: v[1]?.clamp(0, 200).toDouble(),
        despues: v[2]?.clamp(0, 200).toDouble())));
  }

  void _busca() => unawaited(buscarYReemplazar(context, siguiente: (q) {
        final e = _e.busca(q);
        if (e != null) _da(e);
        return e != null;
      },
          cambia: !_edita
              ? null
              : (q, p) {
                  final r = _e.reemplaza(q, p);
                  if (r.cuantas > 0) _da(r.edicion);
                  return r.cuantas;
                }));

  List<Orden> get _ordenesTabla {
    final s = _e.cursor, t = _e.parrafo.tabla!;
    final col = t.columnaDe(s.f, s.c), z = t.filas[s.f][s.c];
    void f(Tabla? Function(Tabla) g, [Sitio? a]) => _con((e) {
          final n = e.conTabla(g);
          return a == null ? n : n.va(a);
        });
    return [
      Orden('Fila encima',
          () => f((t) => t.ponFila(s.f), Sitio(s.p, 0, s.f, s.c))),
      Orden('Fila debajo',
          () => f((t) => t.ponFila(s.f + 1), Sitio(s.p, 0, s.f + 1, s.c))),
      Orden('Columna a la izquierda', () => f((t) => t.ponColumna(col))),
      Orden('Columna a la derecha',
          () => f((t) => t.ponColumna(col + z.columnas))),
      Orden('Borrar la fila',
          () => f((t) => t.filas.length == 1 ? null : t.quitaFila(s.f))),
      Orden('Borrar la columna',
          () => f((t) => t.columnas == 1 ? null : t.quitaColumna(col))),
      const Orden.raya(),
      if (s.c + 1 < t.filas[s.f].length)
        Orden('Unir con la de la derecha', () => f((t) => t.une(s.f, s.c))),
      if (z.columnas > 1)
        Orden('Separar la celda', () => f((t) => t.separa(s.f, s.c))),
      Orden(
          'Columnas iguales',
          () =>
              f((t) => t.con(anchos: List.filled(t.columnas, 1 / t.columnas)))),
      Orden('Color de las celdas…', () async {
        final c = await elegirColor(context, 'Color de las celdas', z.fondo,
            ninguno: 'Sin color');
        if (c != null) _con((e) => e.conCeldas((x) => x.con(fondo: c.$1)));
      }),
      Orden('Color de las líneas…', () async {
        final c = await elegirColor(context, 'Color de las líneas', t.borde,
            ninguno: 'Sin líneas');
        if (c != null) f((t) => t.con(borde: c.$1));
      }),
      Orden('La primera fila es la cabecera',
          () => f((t) => t.con(cabecera: !t.cabecera)),
          activa: t.cabecera),
      const Orden.raya(),
      Orden('Borrar la tabla', () => f((_) => null)),
    ];
  }

  List<(String, List<Orden>)> get _menus {
    SingleActivator ctrl(LogicalKeyboardKey k, {bool may = false}) =>
        SingleActivator(k, control: true, shift: may);
    final p = _d.pagina, x = _e.parrafo;
    return [
      (
        'Editar',
        [
          Orden('Deshacer', widget.deshacer,
              atajo: ctrl(LogicalKeyboardKey.keyZ)),
          Orden('Rehacer', widget.rehacer,
              atajo: ctrl(LogicalKeyboardKey.keyY)),
          const Orden.raya(),
          Orden('Cortar', _e.vacia ? null : _corta,
              atajo: ctrl(LogicalKeyboardKey.keyX)),
          Orden('Copiar', _e.vacia ? null : _copia,
              atajo: ctrl(LogicalKeyboardKey.keyC)),
          Orden('Pegar', _pega, atajo: ctrl(LogicalKeyboardKey.keyV)),
          Orden('Pegar sin formato', () => _pega(solo: true),
              atajo: ctrl(LogicalKeyboardKey.keyV, may: true)),
          const Orden.raya(),
          Orden('Buscar y reemplazar…', _busca,
              atajo: ctrl(LogicalKeyboardKey.keyF)),
          Orden('Elegir todo', () => _con((e) => e.todo),
              atajo: ctrl(LogicalKeyboardKey.keyA)),
          const Orden.raya(),
          Orden('Subir el párrafo', () => _con((e) => e.mueve(-1))),
          Orden('Bajar el párrafo', () => _con((e) => e.mueve(1))),
          Orden('Borrar el párrafo', () => _con((e) => e.quitaParrafo())),
        ]
      ),
      (
        'Insertar',
        [
          Orden('Imagen…', _imagen),
          Orden('Tabla…', _tabla),
          Orden('Gráfico…', _grafico),
          Orden('Enlace…', _enlace),
          const Orden.raya(),
          Orden(
              'Salto de página',
              () => _con(
                  (e) => e.inserta(const Parrafo.vacio(TipoParrafo.salto))),
              atajo: ctrl(LogicalKeyboardKey.enter)),
          Orden(
              'Índice',
              () => _con(
                  (e) => e.inserta(const Parrafo.vacio(TipoParrafo.indice)))),
          Orden('Encabezado y pie…', _repetido),
          Orden(
              'Número de página',
              () => _documento(_d.con(
                  pagina: p.con(
                      pie: p.pie.contains('{página}') ? '' : '{página}'))),
              activa: p.pie.contains('{página}')),
          const Orden.raya(),
          Orden('Fecha de hoy', () {
            final d = DateTime.now();
            const meses = [
              'enero',
              'febrero',
              'marzo',
              'abril',
              'mayo',
              'junio',
              'julio',
              'agosto',
              'septiembre',
              'octubre',
              'noviembre',
              'diciembre'
            ];
            _con((e) =>
                e.escribe('${d.day} de ${meses[d.month - 1]} de ${d.year}'));
          }),
          Orden('Signo…', _signo),
        ]
      ),
      (
        'Formato',
        [
          Orden('Aspecto del documento', null, dentro: [
            for (final a in aspectos.entries)
              Orden(a.key, () => _documento(_d.con(formas: a.value)),
                  activa: identical(_d.formas, a.value)),
          ]),
          const Orden.raya(),
          Orden(
              'Superíndice',
              () => _con((e) =>
                  e.conLetra((l) => l.con(altura: l.altura == 1 ? 0 : 1))),
              activa: _e.letra.altura == 1),
          Orden(
              'Subíndice',
              () => _con((e) =>
                  e.conLetra((l) => l.con(altura: l.altura == -1 ? 0 : -1))),
              activa: _e.letra.altura == -1),
          Orden('En mayúsculas',
              () => _con((e) => _cambiaTexto(e, (t) => t.toUpperCase()))),
          Orden('En minúsculas',
              () => _con((e) => _cambiaTexto(e, (t) => t.toLowerCase()))),
          const Orden.raya(),
          Orden('Alinear', null, dentro: [
            for (final a in Alinea.values)
              Orden(a.nombre, () => _con((e) => e.conAlinea(a))),
          ]),
          Orden('Espacios del párrafo…', _espacios),
          Orden('Color de fondo del párrafo…', () async {
            final c = await elegirColor(context, 'Fondo del párrafo', x.fondo,
                ninguno: 'Sin color');
            if (c != null) _con((e) => e.conParrafo((x) => x.con(fondo: c.$1)));
          }),
          const Orden.raya(),
          Orden(
              'Quitar el formato',
              () => _con((e) => e
                  .conLetra((l) => Letra(enlace: l.enlace))
                  .conParrafo((x) => x.con(
                      alinea: null,
                      interlinea: null,
                      antes: null,
                      despues: null,
                      fondo: null)))),
        ]
      ),
      if (_e.cursor.enCelda) ('Tabla', _ordenesTabla),
      (
        'Página',
        [
          Orden('Tamaño', null, dentro: [
            for (final t in Pagina.tamanos.entries)
              Orden(
                  t.key,
                  () => _documento(_d.con(
                      pagina: p.tumbada
                          ? p.con(ancho: t.value.$2, alto: t.value.$1)
                          : p.con(ancho: t.value.$1, alto: t.value.$2))),
                  activa: (math.min(p.ancho, p.alto) - t.value.$1).abs() < 2 &&
                      (math.max(p.ancho, p.alto) - t.value.$2).abs() < 2),
          ]),
          Orden(
              'De pie',
              () => _documento(_d.con(
                  pagina: p.con(
                      ancho: math.min(p.ancho, p.alto),
                      alto: math.max(p.ancho, p.alto)))),
              activa: !p.tumbada),
          Orden(
              'Tumbada',
              () => _documento(_d.con(
                  pagina: p.con(
                      ancho: math.max(p.ancho, p.alto),
                      alto: math.min(p.ancho, p.alto)))),
              activa: p.tumbada),
          const Orden.raya(),
          for (final m in Pagina.margenes.entries)
            Orden('Márgenes ${m.key.toLowerCase()}',
                () => _documento(_d.con(pagina: p.con(margen: m.value)))),
          Orden('Otros márgenes…', _margenes),
        ]
      ),
      (
        'Ver',
        [
          Orden(
              'Páginas',
              () => setState(() {
                    _paginas = true;
                    _zoom = null;
                  }),
              activa: _conPaginas),
          Orden(
              'Una tira, sin páginas',
              () => setState(() {
                    _paginas = false;
                    _zoom = null;
                  }),
              activa: !_conPaginas),
          const Orden.raya(),
          Orden('El ancho justo', () => setState(() => _zoom = null),
              activa: _zoom == null),
          for (final z in const [.75, 1.0, 1.5, 2.0])
            Orden('${(z * 100).round()} %',
                () => setState(() => _zoom = z * 4 / 3),
                activa: _zoom == z * 4 / 3),
        ]
      ),
    ];
  }

  static Edicion _cambiaTexto(Edicion e, String Function(String) f) {
    var x = e;
    for (final (s, a, b) in e.trozos) {
      if (!s.enCelda && !e.parrafos[s.p].tipo.conTexto) continue;
      final r = Edicion.ricoEn(e.parrafos, s).corta(a, b);
      final n = Rico([for (final t in r.tramos) Tramo(f(t.t), t.letra)]);
      final t = Edicion.ricoEn(x.parrafos, s).cambia(a, b, n),
          p = x.parrafos[s.p];
      x = Edicion(
          [...x.parrafos]..[s.p] = s.enCelda
              ? p.con(
                  tabla: p.tabla!.conCelda(
                      s.f, s.c, p.tabla!.filas[s.f][s.c].con(rico: t)))
              : p.con(rico: t),
          const Sitio(0, 0));
    }
    return x.elige(e.ancla, e.cursor);
  }

  Future<void> _signo() async {
    const signos =
        '€£¥¢§©®™°±×÷≈≠≤≥∞√∑∏∫∂∆πΩµαβγδεθλσφ←↑→↓↔⇒⇔•◦▪■□●○★☆✓✗♥♦♣♠«»“”‘’–—…¿¡ªº¹²³½¼¾‰';
    final r = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
            title: const Text('Signo'),
            content: SizedBox(
                width: 360,
                child: SingleChildScrollView(
                    child: Wrap(children: [
                  for (final s in signos.runes.map(String.fromCharCode))
                    InkWell(
                        onTap: () => Navigator.pop(ctx, s),
                        child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Center(
                                child: Text(s,
                                    style: const TextStyle(fontSize: 20)))))
                ])))));
    if (r != null) _con((e) => e.escribe(r));
  }

  Widget _botones() {
    final p = _e.parrafo,
        f = _d.formas[p.tipo] ??
            _d.formas[TipoParrafo.texto] ??
            const Forma(Letra());
    final l = _e.letra.sobre(f.letra), o = _objeto;
    if (o != null && (o.imagen != null || o.grafico != null)) {
      return Barra([
        for (final w in const [.25, .5, .75, 1.0])
          Boton('A ${(w * 100).round()} % del ancho',
              () => _con((e) => e.conParrafo((x) => x.con(ancho: w))),
              letra: '${(w * 100).round()} %',
              activo: (o.ancho - w).abs() < .01),
        const RayaBarra(),
        ..._alinear(o.alinea ?? Alinea.centro),
        const RayaBarra(),
        TextButton(
            onPressed: _abreObjeto,
            child:
                Text(o.grafico != null ? 'Cambiar el gráfico' : 'Describir')),
        Boton('Borrar', () => _con((e) => e.quitaParrafo()),
            icono: Icons.delete_outline_rounded),
      ]);
    }
    final alinea = _e.celda?.alinea ?? p.alinea ?? f.alinea;
    return Barra([
      Desplegable<TipoParrafo>(
          'Tipo de párrafo',
          Text(p.tipo.nombre, textScaler: TextScaler.noScaling),
          [
            for (final t in TipoParrafo.values)
              if (t.conTexto) (t, t.nombre)
          ],
          _e.cursor.enCelda ? null : (t) => _con((e) => e.conTipo(t)),
          actual: p.tipo),
      const RayaBarra(),
      SelectorFamilia(
          l.familia, (v) => _con((e) => e.conLetra((l) => l.con(familia: v)))),
      SelectorCuerpo(l.cuerpo ?? 11,
          (v) => _con((e) => e.conLetra((l) => l.con(cuerpo: v)))),
      ...botonesLetra(
          letra: l,
          alCambiar: (n) => _con((e) => e.conLetra((x) => x.con(
              // Sobre un título, quitar la negrita se dice; en el resto, basta con no ponerla.
              negrita: n.esNegrita == f.letra.esNegrita ? null : n.esNegrita,
              cursiva: n.cursiva,
              subrayado: n.subrayado,
              tachado: n.tachado)))),
      SelectorColor('Color de la letra', _e.letra.color,
          (v) => _con((e) => e.conLetra((l) => l.con(color: v))),
          letra: 'A'),
      SelectorColor('Resaltar', _e.letra.resalte,
          (v) => _con((e) => e.conLetra((l) => l.con(resalte: v))),
          icono: Icons.format_color_fill, ninguno: 'Sin resaltar'),
      const RayaBarra(),
      ..._alinear(alinea),
      Desplegable<double>(
          'Entre líneas',
          const IconoLili(Icons.format_line_spacing, size: 19),
          const [
            (1.0, 'Sencillo'),
            (1.15, '1,15'),
            (1.5, '1,5'),
            (2.0, 'Doble')
          ],
          (v) => _con((e) => e.conParrafo((x) => x.con(interlinea: v))),
          actual: p.interlinea ?? f.interlinea),
      const RayaBarra(),
      for (final (t, i) in const [
        (TipoParrafo.punto, Icons.format_list_bulleted),
        (TipoParrafo.numero, Icons.format_list_numbered)
      ])
        Boton(
            t.nombre,
            _e.cursor.enCelda
                ? null
                : () =>
                    _con((e) => e.conTipo(p.tipo == t ? TipoParrafo.texto : t)),
            icono: i,
            activo: p.tipo == t),
      Boton(
          'Menos sangría',
          p.nivel == 0
              ? null
              : () =>
                  _con((e) => e.conParrafo((x) => x.con(nivel: x.nivel - 1))),
          icono: Icons.format_indent_decrease),
      Boton('Más sangría',
          () => _con((e) => e.conParrafo((x) => x.con(nivel: x.nivel + 1))),
          icono: Icons.format_indent_increase),
      const RayaBarra(),
      Boton('Imagen', _imagen, icono: Icons.image_outlined),
      Boton('Tabla', _tabla, icono: Icons.table_chart_outlined),
      Boton('Gráfico', _grafico, icono: Icons.insert_chart_outlined),
      Boton('Enlace', _enlace,
          icono: Icons.link, activo: _e.letra.enlace != null),
    ]);
  }

  List<Widget> _alinear(Alinea al) => [
        for (final (a, i) in const [
          (Alinea.izquierda, Icons.format_align_left),
          (Alinea.centro, Icons.format_align_center), //
          (Alinea.derecha, Icons.format_align_right),
          (Alinea.justificado, Icons.format_align_justify)
        ])
          if (_objeto == null || a != Alinea.justificado)
            Boton(a.nombre, () => _con((e) => e.conAlinea(a)),
                icono: i, activo: al == a)
      ];

  bool _tecla(KeyEvent ev, {required bool ctrl, required bool may}) {
    final k = ev.logicalKey;
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      (may ? widget.rehacer : widget.deshacer)?.call();
      return true;
    }
    if (ctrl && k == LogicalKeyboardKey.keyY) {
      widget.rehacer?.call();
      return true;
    }
    if (ctrl && k == LogicalKeyboardKey.keyF) {
      _busca();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_edita) ...[Menus(_menus), _botones()],
        Expanded(
            child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LayoutBuilder(builder: (_, c) => _hojas(c.biggest)))),
        _pie(),
      ]);

  Widget _hojas(Size hueco) {
    _hueco = hueco;
    final m = _maqueta();
    final total = Size(
        _anchoTotal,
        _conPaginas
            ? _arriba(m.paginas)
            : math.max(hueco.height, m.fin * _z + 2 * _borde + 60));
    Offset local(Offset g) =>
        (_lienzo.currentContext!.findRenderObject()! as RenderBox)
            .globalToLocal(g);
    return Stack(key: _lienzo, clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(
          child: ClipRect(
              child: CustomPaint(
                  painter: Dibujo(_pinta,
                      voz: _voz,
                      ademas: Listenable.merge([_alto, _ancho, _parpadeo]))))),
      Positioned.fill(
        child: MouseRegion(
          cursor: SystemMouseCursors.text,
          child: Listener(
            onPointerDown: (e) {
              if (e.kind != PointerDeviceKind.mouse) return;
              final p = local(e.position);
              if (p.dx > hueco.width - 12) return;
              if (e.buttons == kSecondaryMouseButton) {
                if (_e.vacia) _baja(p);
                unawaited(_menu(e.position));
                return;
              }
              _baja(p,
                  extiende: HardwareKeyboard.instance.isShiftPressed,
                  hora: e.timeStamp.inMilliseconds);
            },
            onPointerMove: (e) => e.kind == PointerDeviceKind.mouse
                ? _mueve(local(e.position))
                : null,
            onPointerUp: (e) =>
                e.kind == PointerDeviceKind.mouse ? _suelta() : null,
            child: GestureDetector(
              supportedDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus
              },
              behavior: HitTestBehavior.translucent,
              onTapUp: (d) {
                _baja(local(d.globalPosition),
                    raton: false, hora: DateTime.now().millisecondsSinceEpoch);
                _suelta();
              },
              onLongPressStart: (d) {
                unawaited(HapticFeedback.selectionClick());
                final (a, b) = _e.palabraEn(_en(local(d.globalPosition)));
                if (_edita) _da(_e.elige(a, b));
                _foco.requestFocus();
              },
              onLongPressMoveUpdate: (d) =>
                  _da(_e.va(_en(local(d.globalPosition)), extiende: true)),
              onLongPressEnd: (d) => unawaited(_menu(d.globalPosition)),
              child: Scrollbar(
                controller: _alto,
                child: SingleChildScrollView(
                  controller: _alto,
                  child: SingleChildScrollView(
                    controller: _ancho,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox.fromSize(size: total),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      if (_edita) ...[
        ListenableBuilder(
            listenable: Listenable.merge([_alto, _ancho]),
            builder: (_, hijo) {
              final r = _enVista(_e.cursor);
              return Positioned(
                  left: r.left.clamp(0, hueco.width - 2),
                  top: r.top.clamp(0, math.max(0, hueco.height - 20)),
                  width: 2,
                  height: math.min(40, math.max(8, r.height)),
                  child: hijo!);
            },
            child: CampoEscritura(
                edicion: _e,
                maqueta: m,
                foco: _foco,
                alCambiar: _da,
                tecla: _tecla,
                nombre: 'Documento')),
        if (_tactil && !_e.vacia && _objeto == null)
          ListenableBuilder(
              listenable: _alto,
              builder: (_, __) => Stack(children: [
                    for (final fin in const [false, true]) _asa(fin, local),
                  ])),
        if (_tactil && _tiradorDe() != null)
          ListenableBuilder(
              listenable: _alto,
              builder: (_, __) {
                final t = _tiradorDe() ?? Offset.zero;
                return Stack(children: [
                  Positioned(
                      left: t.dx - 22,
                      top: t.dy - 22,
                      child: GestureDetector(
                          onPanStart: (d) => _baja(_tiradorDe()!, raton: false),
                          onPanUpdate: (d) => _mueve(local(d.globalPosition)),
                          onPanEnd: (_) => _suelta(),
                          child: const SizedBox(width: 44, height: 44)))
                ]);
              }),
      ],
    ]);
  }

  /// Para agrandar lo elegido con el dedo.
  Widget _asa(bool fin, Offset Function(Offset) local) {
    final r = _enVista(fin ? _e.b : _e.a);
    return Positioned(
        left: r.left - 20,
        top: r.bottom - 6,
        child: GestureDetector(
            onPanUpdate: (d) {
              final s = _en(local(d.globalPosition) - const Offset(0, 24));
              final fijo = fin ? _e.a : _e.b;
              if (s != fijo) _da(_e.elige(fijo, s));
            },
            child: SizedBox(
                width: 40,
                height: 40,
                child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(top: 6),
                        decoration: const BoxDecoration(
                            color: Color(0xFF000000 | _marca),
                            shape: BoxShape.circle))))));
  }

  Iterable<int> _visibles(double alto) sync* {
    final m = _maqueta();
    for (var i = 0; i < m.paginas; i++) {
      if (!_conPaginas) {
        yield i;
        continue;
      }
      final y = _arriba(i) - _dy;
      if (y < alto && y + _d.pagina.alto * _z > 0) yield i;
    }
  }

  void _pinta(LienzoPantalla l, Size s) {
    final m = _maqueta(), z = _z;
    int c(Color x) => x.toARGB32() & 0xFFFFFF;
    l.rect(0, 0, s.width, s.height,
        relleno: _conPaginas ? c(AppColors.surfaceGrey) : 0xFFFFFF);
    final elegido = _edita
        ? m.elegido(_e).toList()
        : const <(int, double, double, double, double)>[];
    final objeto = _objeto;
    for (final i in _visibles(s.height)) {
      final x = _izq - _dx, y = _arriba(i) - _dy;
      if (_conPaginas) {
        l.rect(x, y, _d.pagina.ancho * z, _d.pagina.alto * z,
            relleno: 0xFFFFFF, borde: c(AppColors.lineStrong), grueso: .7);
      }
      l.c.save();
      if (_conPaginas) {
        l.c.clipRect(
            Rect.fromLTWH(x, y, _d.pagina.ancho * z, _d.pagina.alto * z));
      }
      l.c.translate(x, y);
      l.c.scale(z);
      m.dibuja(l, i, desde: -y / z, hasta: (s.height - y) / z);
      for (final q in m.cuadros) {
        if (q.pagina == i &&
            _e.parrafos[q.p].tipo == TipoParrafo.salto &&
            _edita) {
          l.linea(q.x, q.y + 7, q.x + q.ancho, q.y + 7,
              color: 0xAAAAAA, aRayas: true, grueso: .8);
          const t = Letra(cuerpo: 7.5, color: 0x888888);
          final w = l.ancho('Salto de página', t);
          l.rect(q.x + q.ancho / 2 - w / 2 - 6, q.y, w + 12, 14,
              relleno: 0xFFFFFF);
          l.textoEn(
              'Salto de página', q.x + q.ancho / 2, q.y + 2, t, Alinea.centro);
        }
      }
      for (final (p, a, b, w, h) in elegido) {
        if (p == i) l.rect(a, b, w, h, relleno: _marca, opaco: .22);
      }
      if (objeto != null && !_e.vacia) {
        for (final q in m.cuadros
            .where((q) => q.p == _e.a.p && q.objeto && q.pagina == i)) {
          l.rect(q.x, q.y, q.ancho, q.alto, borde: _marca, grueso: 1.5 / z);
          if (objeto.imagen != null || objeto.grafico != null) {
            l.rect(q.x + q.ancho - 5 / z, q.y + q.alto - 5 / z, 10 / z, 10 / z,
                relleno: _marca, borde: 0xFFFFFF);
          }
        }
      }
      if (_e.parrafos.length == 1 &&
          _e.parrafos.first.tipo.conTexto &&
          _e.parrafos.first.rico.esVacio &&
          _edita) {
        final (_, a, b, _) = m.cursor(const Sitio(0, 0));
        l.texto('Escribe aquí', a, b, const Letra(cuerpo: 11, color: 0x9A9A9A));
      }
      l.c.restore();
    }
    if (_edita && _parpadeo.visible && _foco.hasFocus && _e.vacia) {
      final r = _enVista(_e.cursor);
      l.rect(r.left - .8, r.top, 1.8, r.height, relleno: 0x111111);
    }
  }

  List<(Rect, String)> _voz(Size s) {
    final m = _maqueta();
    final vistas = _visibles(s.height).toSet(), out = <int, (Rect, String)>{};
    void suma(int p, int pag, double x, double y, double w, double h) {
      if (!vistas.contains(pag)) return;
      final r = Rect.fromLTWH(
          _izq + x * _z - _dx, _arriba(pag) + y * _z - _dy, w * _z, h * _z);
      if (r.bottom < 0 || r.top > s.height) return;
      final q = _e.parrafos[p];
      final t = q.tipo.conTexto
          ? q.texto
          : q.tabla != null
              ? 'Tabla: ${q.tabla!.filas.map((f) => f.map((c) => c.rico.texto).join(', ')).join('. ')}'
              : '${q.tipo.nombre} ${q.imagen?.descripcion ?? q.grafico?.titulo ?? ''}'
                  .trim();
      if (t.isEmpty) return;
      final antes = out[p];
      out[p] = (antes == null ? r : antes.$1.expandToInclude(r), t);
    }

    for (final r in m.renglones) {
      suma(r.de.p, r.pagina, r.x, r.y, r.ancho, r.alto);
    }
    for (final c in m.cuadros.where((c) => c.objeto)) {
      suma(c.p, c.pagina, c.x, c.y, c.ancho, c.alto);
    }
    return out.values.toList();
  }

  Widget _pie() {
    final c = _d.cuenta;
    final m = _m;
    final elegidas = _e.vacia
        ? 0
        : Documento([Parrafo(TipoParrafo.texto, _e.textoElegido)])
            .cuenta
            .palabras;
    final t = [
      if (m != null && _conPaginas)
        'Página ${m.cursor(_e.cursor).$1 + 1} de ${m.paginas}',
      elegidas > 0
          ? '$elegidas de ${c.palabras} palabras'
          : '${c.palabras} ${c.palabras == 1 ? 'palabra' : 'palabras'}',
      '${c.letras} letras',
    ].join(' · ');
    return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: AppColors.muted)));
  }
}
