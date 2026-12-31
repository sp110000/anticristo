// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/consola/documentos_locales.dart
//
// Documentos de la persona en la terminal: los mismos lectores que la app, sin
// base de datos. Se leen al pedirlos y no se guarda nada.

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../documentos/bloque.dart';
import '../../documentos/formatos.dart';
import '../../documentos/troceador.dart';
import '../aislamiento.dart';
import '../code_agent.dart';
import '../indice_proyecto.dart';

class DocumentosLocales {
  final _trozos = CodeWorkspace(limit: 20000);
  final _origen = <String, String>{};
  final _indice = ProjectIndex();
  final nombres = <String>{};
  final _leidos = <String>{};

  /// Lee [ruta], o todo lo que se pueda leer dentro si es una carpeta. Devuelve
  /// avisos de lo que no se ha podido.
  Future<List<String>> anadir(String ruta) async {
    final avisos = <String>[];
    final carpeta = Directory(ruta);
    if (carpeta.existsSync()) {
      final l = [
        for (final f in carpeta.listSync(recursive: true, followLinks: false).whereType<File>())
          if (!p.split(p.relative(f.path, from: ruta)).any((s) => s.startsWith('.')) &&
              Formatos.todos.contains(Formatos.extension(f.path)))
            f
      ]..sort((a, b) => a.path.compareTo(b.path));
      if (l.length > 300) avisos.add('Solo se leen los 300 primeros de ${l.length}.');
      for (final f in l.take(300)) {
        if (await _leer(f) case final a?) avisos.add(a);
      }
      return avisos;
    }
    final f = File(ruta);
    if (!f.existsSync()) return ['No existe $ruta'];
    if (await _leer(f) case final a?) avisos.add(a);
    return avisos;
  }

  Future<String?> _leer(File f) async {
    final ruta = p.normalize(p.absolute(f.path));
    if (_leidos.contains(ruta)) return null;
    // Dos carpetas pueden tener un «notas.txt»: el segundo lleva la suya delante.
    var nombre = p.basename(ruta);
    if (nombres.contains(nombre)) nombre = p.join(p.basename(p.dirname(ruta)), nombre);
    if (nombres.contains(nombre)) nombre = ruta;
    if (f.lengthSync() > 60000000) return '$nombre: pasa de 60 MB.';
    try {
      final Extraccion e;
      if (Formatos.extension(nombre) == 'pdf') {
        final t = await _pdf(f);
        if (t == null) return '$nombre: para leer PDF aquí hacen falta pdftotext y Bubblewrap. Ábrelo en la app.';
        e = leerDocumento('$nombre.txt', t);
      } else if (Formatos.imagen.contains(Formatos.extension(nombre))) {
        return '$nombre: las imágenes solo se leen en la app.';
      } else {
        e = leerDocumento(nombre, f.readAsBytesSync());
      }
      var i = 0;
      for (final t in trocear(e.bloques)) {
        if (t.texto.trim().isEmpty) continue;
        final clave = 'd${nombres.length}/${i++}.txt';
        _trozos.add(clave, t.texto);
        _origen[clave] = nombre;
      }
      if (i == 0) return '$nombre: no tiene texto.';
      nombres.add(nombre);
      _leidos.add(ruta);
      return null;
    } on DocumentoIlegible catch (e) {
      return '$nombre: ${e.mensaje}';
    } catch (_) {
      return '$nombre: no se ha podido leer.';
    }
  }

  /// Un PDF ajeno no se abre fuera del aislamiento.
  static Future<Uint8List?> _pdf(File f) async {
    final exe = ['/usr/bin/pdftotext', '/usr/local/bin/pdftotext'].where((x) => File(x).existsSync()).firstOrNull;
    if (!Aislamiento.disponible || exe == null) return null;
    final d = await Directory.systemTemp.createTemp('intelligence-pdf-');
    try {
      f.copySync('${d.path}/a.pdf');
      final r = await Process.run('/usr/bin/prlimit', Aislamiento.argumentos(d.path,
          [exe, '-enc', 'UTF-8', 'a.pdf', '-'], limites: ['--cpu=60', '--as=2147483648']),
          environment: Aislamiento.entorno, includeParentEnvironment: false, stdoutEncoding: null);
      return r.exitCode == 0 ? Uint8List.fromList(r.stdout as List<int>) : null;
    } finally {
      await d.delete(recursive: true);
    }
  }

  Future<String> buscar(String consulta) async => [
        for (final n in await _indice.rank(_trozos, consulta, stopped: () => false, max: 4))
          '[${_origen[n]}]\n${_trozos.contents(n)}'
      ].join('\n\n');
}
