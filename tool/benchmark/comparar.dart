// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Concordancia a T = 0 entre backends: compara el texto voraz (`voraz`) de
// varios JSON de bench.dart / bench_web.cjs para el mismo modelo.
//
//   dart run tool/benchmark/comparar.dart --tokenize …/llama-tokenize \
//     --model …/modelo.gguf a.json b.json [c.json …]
//
// Por prompt: ¿texto idéntico? y prefijo común en tokens (tokenizando la
// salida con llama-tokenize, sin tokens especiales) respecto al PRIMER fichero.
import 'dart:convert';
import 'dart:io';

Future<List<int>> tokens(String tok, String modelo, String texto) async {
  final r = await Process.run(tok, [
    '-m', modelo, '-p', texto, '--ids', '--log-disable', '--no-bos', //
    '--no-parse-special',
  ]);
  final m = RegExp(r'\[([\d,\s]*)\]').firstMatch(r.stdout as String);
  if (r.exitCode != 0 || m == null) {
    throw StateError('llama-tokenize falló: ${r.stderr}');
  }
  return m
      .group(1)!
      .split(',')
      .where((s) => s.trim().isNotEmpty)
      .map((s) => int.parse(s.trim()))
      .toList();
}

Future<void> main(List<String> args) async {
  String? tok, modelo;
  final ficheros = <String>[];
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--tokenize') {
      tok = args[++i];
    } else if (args[i] == '--model') {
      modelo = args[++i];
    } else {
      ficheros.add(args[i]);
    }
  }
  final nombreModelo = modelo?.split(Platform.pathSeparator).last;
  final series = <String, List<String>>{};
  for (final f in ficheros) {
    final lista = jsonDecode(File(f).readAsStringSync()) as List;
    for (final r in lista.cast<Map>()) {
      if (nombreModelo != null && r['modelo'] != nombreModelo) continue;
      series['${r['backend']} (${f.split('/').last})'] =
          (r['voraz'] as List).cast<String>();
    }
  }
  if (series.length < 2) {
    stderr.writeln('Hacen falta al menos dos series del mismo modelo.');
    exit(1);
  }
  final ref = series.entries.first;
  stdout.writeln('Referencia: ${ref.key}');
  for (final s in series.entries.skip(1)) {
    for (var i = 0; i < ref.value.length; i++) {
      final a = ref.value[i], b = s.value[i];
      var info = 'idéntico=${a == b}';
      if (tok != null && modelo != null) {
        final ta = await tokens(tok, modelo, a);
        final tb = await tokens(tok, modelo, b);
        var k = 0;
        while (k < ta.length && k < tb.length && ta[k] == tb[k]) {
          k++;
        }
        info += ' prefijo común=$k/${ta.length} tokens';
      }
      stdout.writeln('${s.key} · prompt $i: $info');
    }
  }
}
