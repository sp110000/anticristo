// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/database/cifrado.dart
//
// Las columnas de lo hablado se cifran al escribir y se descifran al leer. Quien usa
// la base no se entera: en Dart siempre es el texto.
import 'package:drift/drift.dart';

import '../boveda/boveda.dart';
import 'database.dart';

class TextoCifrado extends TypeConverter<String, String> {
  /// Lo que se devuelve si no se puede descifrar.
  final String siNo;
  const TextoCifrado([this.siNo = Boveda.ilegible]);

  @override
  String fromSql(String fromDb) => Boveda.instance.abreTexto(fromDb) ?? siNo;
  @override
  String toSql(String value) => Boveda.instance.cierra(value);
}

/// Cifra lo que se guardó en claro: lo de antes de la 1.29.0 y lo escrito mientras el
/// sistema no daba la clave. Devuelve cuántas filas.
Future<int> cifraLoQueHaya(AppDatabase db) async {
  final b = Boveda.instance;
  if (!b.cifra) return 0;
  var n = 0;
  for (final (tabla, columnas) in <(TableInfo, List<GeneratedColumn>)>[
    (db.conversations, [db.conversations.title]),
    (db.messages, [db.messages.content, db.messages.sources]),
    (db.auditLogs, [db.auditLogs.userQuery, db.auditLogs.aiResponse]),
  ]) {
    final t = tabla.actualTableName, cs = [for (final c in columnas) c.name];
    var ultimo = 0;
    while (true) {
      // Leer y escribir, juntos: nadie cambia la fila en medio.
      final filas = await db.transaction(() async {
        final filas = await db.customSelect(
            'SELECT rowid AS r, ${cs.join(', ')} FROM $t WHERE rowid > ? AND '
            "(${cs.map((c) => "$c NOT LIKE 'lili1:%'").join(' OR ')}) ORDER BY rowid LIMIT 100",
            variables: [Variable.withInt(ultimo)]).get();
        for (final f in filas) {
          final v = [for (final c in cs) f.readNullable<String>(c)];
          await db.customStatement(
              'UPDATE $t SET ${cs.map((c) => '$c = ?').join(', ')} WHERE rowid = ?', [
            for (final x in v) x == null || Boveda.cifrado(x) ? x : b.cierra(x),
            f.read<int>('r')
          ]);
        }
        return filas;
      });
      if (filas.isEmpty) break;
      n += filas.length;
      ultimo = filas.last.read<int>('r');
    }
  }
  if (n > 0) await _limpiaLoBorrado(db);
  return n;
}

/// Lo borrado antes sigue en el archivo: en los huecos de estas tablas y en las
/// páginas libres. Se rehacen unas y se llenan las otras, y `secure_delete` deja a
/// cero lo que sueltan. No vale VACUUM: cambia los `rowid`, que son los que unen los
/// fragmentos de los documentos con su índice de búsqueda. En estas tablas dan igual.
Future<void> _limpiaLoBorrado(AppDatabase db) => db.transaction(() async {
      for (final TableInfo tabla in [db.conversations, db.messages, db.auditLogs]) {
        final t = tabla.actualTableName;
        for (final orden in [
          'CREATE TABLE _lili_copia AS SELECT * FROM $t',
          'DELETE FROM $t',
          'INSERT INTO $t SELECT * FROM _lili_copia',
          'DROP TABLE _lili_copia',
        ]) {
          await db.customStatement(orden);
        }
      }
      Future<int> dato(String p) async =>
          (await db.customSelect('PRAGMA $p').getSingle()).data.values.first as int;
      final libres = await dato('freelist_count');
      if (libres == 0) return;
      await db.customStatement('CREATE TABLE _lili_libre(x BLOB)');
      await db.customStatement(
          'WITH RECURSIVE i(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM i WHERE n < ?) '
          'INSERT INTO _lili_libre SELECT zeroblob(?) FROM i',
          [libres, await dato('page_size') * 3 ~/ 4]);
      await db.customStatement('DROP TABLE _lili_libre');
    });
