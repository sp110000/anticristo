// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/ordenes.dart
//
// Lo que piden por igual los documentos y las diapositivas: una imagen, un enlace, un
// signo, buscar, y las órdenes de una tabla.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/crear/docx.dart' show enlaceSeguro;
import '../../services/crear/edicion.dart';
import '../../services/crear/lienzo_pdf.dart' show aPng;
import '../../services/crear/obra.dart';
import '../../services/crear/parrafo.dart';
import '../../services/ruta_local.dart';
import '../pedir_texto.dart';
import 'barra.dart';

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

/// Pone, cambia o quita un enlace en lo elegido.
Future<Edicion Function(Edicion)?> pedirEnlace(
    BuildContext context, Edicion e) async {
  final antes = e.letra.enlace;
  final elegido = e.vacia ? '' : e.textoElegido;
  final r = await pedirVarios(context, 'Enlace', [
    if (e.vacia) ('Texto', ''),
    ('Dirección', antes ?? (enlaceSeguro(elegido) ? elegido : 'https://'))
  ]);
  if (r == null) return null;
  var u = r.last.trim();
  if (u.contains('@') && !u.contains('/')) {
    u = 'mailto:${u.replaceFirst('mailto:', '')}';
  }
  if (u.isEmpty || u == 'https://') {
    return (Edicion e) => e.conLetra((l) => l.con(enlace: null));
  }
  if (!enlaceSeguro(u)) u = 'https://$u';
  final dir = u;
  return (Edicion e) {
    if (!e.vacia) return e.conLetra((l) => l.con(enlace: dir));
    final t = r.first.trim().isEmpty ? dir : r.first.trim(), s = e.cursor;
    final n = e.escribe(t);
    final x = n
        .elige(n.cursor.en(n.cursor.i - t.length), n.cursor)
        .conLetra((l) => l.con(enlace: dir));
    return x.va(s.en(n.cursor.i));
  };
}

Future<String?> elegirSigno(BuildContext context) {
  const signos =
      '€£¥¢§©®™°±×÷≈≠≤≥∞√∑∏∫∂∆πΩµαβγδεθλσφ←↑→↓↔⇒⇔•◦▪■□●○★☆✓✗♥♦♣♠«»“”‘’–—…¿¡ªº¹²³½¼¾‰';
  return showDialog<String>(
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
}

/// Lo que se puede hacer con la tabla en la que está el cursor de [e].
List<Orden> ordenesTabla(BuildContext context, Edicion e,
    void Function(Edicion Function(Edicion)) con) {
  final s = e.cursor, t = e.parrafo.tabla!;
  final col = t.columnaDe(s.f, s.c), z = t.filas[s.f][s.c];
  void f(Tabla? Function(Tabla) g, [Sitio? a]) => con((e) {
        final n = e.conTabla(g);
        return a == null ? n : n.va(a);
      });
  return [
    Orden(
        'Fila encima', () => f((t) => t.ponFila(s.f), Sitio(s.p, 0, s.f, s.c))),
    Orden('Fila debajo',
        () => f((t) => t.ponFila(s.f + 1), Sitio(s.p, 0, s.f + 1, s.c))),
    Orden('Columna a la izquierda', () => f((t) => t.ponColumna(col))),
    Orden(
        'Columna a la derecha', () => f((t) => t.ponColumna(col + z.columnas))),
    Orden('Borrar la fila',
        () => f((t) => t.filas.length == 1 ? null : t.quitaFila(s.f))),
    Orden('Borrar la columna',
        () => f((t) => t.columnas == 1 ? null : t.quitaColumna(col))),
    const Orden.raya(),
    if (s.c + 1 < t.filas[s.f].length)
      Orden('Unir con la de la derecha', () => f((t) => t.une(s.f, s.c))),
    if (z.columnas > 1)
      Orden('Separar la celda', () => f((t) => t.separa(s.f, s.c))),
    Orden('Columnas iguales',
        () => f((t) => t.con(anchos: List.filled(t.columnas, 1 / t.columnas)))),
    Orden('Color de las celdas…', () async {
      final c = await elegirColor(context, 'Color de las celdas', z.fondo,
          ninguno: 'Sin color');
      if (c != null) con((e) => e.conCeldas((x) => x.con(fondo: c.$1)));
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
