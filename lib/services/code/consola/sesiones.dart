// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/consola/sesiones.dart
//
// Conversaciones de la terminal, una carpeta por proyecto y fuera de él. Solo las
// puede leer quien las creó (0600), y van cifradas (services/boveda).

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../boveda/boveda.dart';
import '../../boveda/custodia_sistema.dart';
import '../copia_guardada.dart';
import '../repository.dart';

class SesionConsola {
  final String id;
  String titulo;
  DateTime fecha;

  /// Encargo que se quedó a medias.
  String? interrumpida;

  /// (¿lo dijo la persona?, texto).
  final List<(bool, String)> dicho;
  Map<String, dynamic> copia;
  SesionConsola(this.id, {this.titulo = '', DateTime? fecha, this.interrumpida, List<(bool, String)>? dicho, this.copia = const {}})
      : fecha = fecha ?? DateTime.now(), dicho = dicho ?? [];

  int get pendientes => (copia['cambios'] as Map? ?? {}).length + (copia['borrados'] as List? ?? []).length;

  /// Lo hablado, para que «hazlo también en…» se entienda.
  String get conversacion => [
        for (final (yo, t) in dicho.length > 8 ? dicho.sublist(dicho.length - 8) : dicho)
          '${yo ? 'Persona' : 'Tú'}: ${t.length > (yo ? 300 : 500) ? '${t.substring(0, yo ? 300 : 500)}…' : t}'
      ].join('\n');
}

class SesionesConsola {
  final Directory carpeta;
  final File _antigua;
  SesionesConsola._(this.carpeta, this._antigua);

  /// Quien guarda la clave de lo hablado en la terminal.
  static Future<void> abreBoveda() {
    Boveda.instance.custodia ??= CustodiaSistema(Directory(_base(null)), 'LILI Code').clave;
    return Boveda.instance.abre();
  }

  static String _base(String? datos) => p.join(
        datos ?? Platform.environment['XDG_DATA_HOME'] ??
            (Platform.isWindows
                ? Platform.environment['APPDATA'] ?? '.'
                : '${Platform.environment['HOME']}/.local/share'),
        'lili-code');

  factory SesionesConsola(String root, {String? datos}) {
    final base = _base(datos);
    final clave = '${sha256.convert(utf8.encode(root))}'.substring(0, 24);
    return SesionesConsola._(Directory(p.join(base, clave)), File(p.join(base, '$clave.json')));
  }

  SesionConsola nueva() => SesionConsola('${DateTime.now().microsecondsSinceEpoch}');

  void guardar(SesionConsola s, LocalRepo repo) {
    if (s.dicho.isEmpty && !repo.files.conCambios) return;
    s
      ..fecha = DateTime.now()
      ..copia = CopiaGuardada.de(repo);
    carpeta.createSync(recursive: true);
    if (!Platform.isWindows) Process.runSync('chmod', ['700', carpeta.path]);
    _escribe(File(p.join(carpeta.path, '${s.id}.json')), jsonEncode({
        'v': 2,
        'titulo': s.titulo,
        'fecha': s.fecha.toIso8601String(),
        'interrumpida': s.interrumpida,
        'dicho': [
          for (final (yo, t) in s.dicho.length > 200 ? s.dicho.sublist(s.dicho.length - 200) : s.dicho) [yo, t]
        ],
        'copia': s.copia,
      }));
    _podar(s.id);
  }

  static void _escribe(File f, String texto) {
    final tmp = File('${p.withoutExtension(f.path)}.tmp')
      ..writeAsStringSync(Boveda.instance.cierra(texto), flush: true);
    if (!Platform.isWindows) Process.runSync('chmod', ['600', tmp.path]);
    tmp.renameSync(f.path);
  }

  /// Lo que dice [f], cifrado o no. Si estaba en claro, se queda cifrado.
  static Map<String, dynamic> _lee(File f) {
    final guardado = f.readAsStringSync(), texto = Boveda.instance.abreTexto(guardado);
    final j = jsonDecode(texto!) as Map<String, dynamic>;
    if (Boveda.instance.cifra && !Boveda.cifrado(guardado)) {
      final fecha = f.lastModifiedSync(); // la da la de las antiguas
      _escribe(f, texto);
      f.setLastModifiedSync(fecha);
    }
    return j;
  }

  /// Quedan las 30 últimas. Una con cambios sin guardar no se borra nunca sola.
  void _podar(String actual) {
    final l = lista();
    for (final s in l.skip(30)) {
      if (s.id != actual && s.pendientes == 0) borrar(s);
    }
  }

  void borrar(SesionConsola s) {
    final f = File(p.join(carpeta.path, '${s.id}.json'));
    if (f.existsSync()) f.deleteSync();
    if (s.id == 'anterior' && _antigua.existsSync()) _antigua.deleteSync();
  }

  /// La más reciente primero. Las que no se puedan leer se saltan, no se borran.
  List<SesionConsola> lista() {
    final out = <SesionConsola>[
      if (carpeta.existsSync())
        for (final f in carpeta.listSync().whereType<File>())
          if (f.path.endsWith('.json'))
            if (_leer(f) case final s?) s,
      if (_antigua.existsSync() && !File(p.join(carpeta.path, 'anterior.json')).existsSync())
        if (_leerAntigua() case final s?) s,
    ];
    return out..sort((a, b) => b.fecha.compareTo(a.fecha));
  }

  SesionConsola? _leer(File f) {
    try {
      final j = _lee(f);
      return SesionConsola(p.basenameWithoutExtension(f.path),
          titulo: '${j['titulo'] ?? ''}',
          fecha: DateTime.tryParse('${j['fecha']}') ?? f.lastModifiedSync(),
          interrumpida: j['interrumpida'] as String?,
          dicho: [for (final d in j['dicho'] as List) (d[0] == true, '${d[1]}')],
          copia: (j['copia'] as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  /// La única tarea que guardaba la versión 1.24.5.
  SesionConsola? _leerAntigua() {
    try {
      final j = _lee(_antigua);
      final filas = (j['archivos'] as List).cast<List>();
      return SesionConsola('anterior',
          titulo: '${j['objetivo']}',
          fecha: _antigua.lastModifiedSync(),
          interrumpida: '${j['objetivo']}',
          dicho: [(true, '${j['objetivo']}')],
          copia: {
            'cambios': {for (final f in filas) '${f[0]}': '${f[1]}'},
            'creados': [for (final f in filas) if (f[2] == null) '${f[0]}'],
            'antes': {for (final f in filas) if (f[2] != null) '${f[0]}': '${f[2]}'},
          });
    } catch (_) {
      return null;
    }
  }
}
