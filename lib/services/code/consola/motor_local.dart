// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/consola/motor_local.dart
//
// El modelo de la terminal: se carga una vez y sirve para todos los encargos.

import 'dart:async';
import 'dart:io';

import 'package:vierordt_llm/vierordt_llm.dart';

import '../../chat_template.dart';
import '../../engine/hilos.dart';
import '../../gguf_file.dart';
import '../../plantilla_jinja.dart';
import '../../prompt_builder.dart';
import '../accion_modelo.dart';
import '../context_policy.dart';
import '../medidor.dart';
import '../tarea_code.dart';

/// Lo que necesita la conversación de un modelo. En las pruebas es un guion.
abstract class MotorConsola {
  String get nombre;
  ContextPolicy get policy;
  Medidor get medidor;
  Future<String> generar(String system, String input, {int? maxTokens, double? temperatura});
  GenerarGuiado? get guiado;
  GenerarVarios? get varios;
  void parar();
  Future<void> cerrar();
}

/// Medidas de un encargo o de toda la sesión.
class CuentaMotor {
  int llamadas = 0, tokens = 0, copiados = 0, reusados = 0, letras = 0, prefillMs = 0, genMs = 0;
  double? get ritmo => genMs == 0 ? null : tokens * 1000 / genMs;
}

class MotorLocal implements MotorConsola {
  final LlamaModel modelo;
  final String ruta;
  final ChatTemplate plantilla;
  final int cargaMs;
  final double penaliza;
  final cuenta = CuentaMotor();
  @override
  Medidor medidor = Medidor();
  bool _parado = false;
  MotorLocal._(this.modelo, this.ruta, this.plantilla, this.cargaMs, this.penaliza);

  static final _entorno = Platform.environment;

  static Future<MotorLocal> abrir(String gguf,
      {int contexto = 8192, int? hilos, bool gpu = false, double penaliza = 1}) async {
    final ruta = (await GgufFile.inspect(File(gguf).absolute.path)).path;
    final reloj = Stopwatch()..start();
    final m = await LlamaModel.load(ruta,
        nCtx: int.tryParse(_entorno['ANTICRISTO_CTX'] ?? '') ?? contexto,
        nThreads: int.tryParse(_entorno['ANTICRISTO_THREADS'] ?? '') ?? hilos ?? hilosRecomendados(),
        nGpuLayers: gpu ? -1 : 0);
    return MotorLocal._(m, ruta, plantillaDe(m.chatTemplate, ruta), reloj.elapsedMilliseconds, penaliza);
  }

  /// Plantilla del GGUF; si su familia es desconocida se interpreta su Jinja.
  static ChatTemplate plantillaDe(String? jinja, String ruta) {
    if (_entorno['ANTICRISTO_TEMPLATE'] case final pedida?) return ChatTemplate.values.byName(pedida);
    final t = resolveTemplate(jinja: jinja, name: ruta.split(Platform.pathSeparator).last);
    if (t == ChatTemplate.propia) {
      final f = File(ruta).openSync();
      try {
        final k = PlantillaJinja.tokens(f.readSync(32 * 1024 * 1024));
        PlantillaJinja.activa = PlantillaJinja.compilar(jinja, bos: k.bos, eos: k.eos);
      } finally {
        f.closeSync();
      }
    }
    return t;
  }

  @override
  String get nombre => ruta.split(Platform.pathSeparator).last;
  @override
  ContextPolicy get policy => ContextPolicy(modelo.nCtx);
  @override
  GenerarGuiado? get guiado => _entorno['ANTICRISTO_SIN_GRAMATICA'] != null
      ? null
      : (s, x, g, {maxTokens, temperatura}) =>
          _generar(s, x, maxTokens: maxTokens, temperatura: temperatura, gramatica: g);

  @override
  Future<String> generar(String system, String input, {int? maxTokens, double? temperatura}) =>
      _generar(system, input, maxTokens: maxTokens, temperatura: temperatura);

  @override
  GenerarVarios? get varios => _entorno['ANTICRISTO_CANDIDATOS'] == '1' ? null : _varios;

  Future<List<Respuesta>> _varios(String system, String input, List<double> temperaturas,
      {String? gramatica, int? maxTokens}) async {
    _parado = false;
    final prompt = _prompt(system, input);
    final reloj = Stopwatch()..start();
    final List<LlamaCandidate> r;
    try {
      r = await modelo.generateMany(prompt, [
        for (final (i, t) in temperaturas.indexed)
          LlamaSampling(
              temperature: t,
              nPredict: maxTokens ?? policy.salida,
              repeatPenalty: penaliza,
              seed: 0xC0FFEE + i,
              gramatica: _entorno['ANTICRISTO_SIN_GRAMATICA'] != null ? '' : gramatica ?? ''),
      ], stops: allStopSequences);
    } on LlamaException {
      return const []; // no cabe en memoria: se sigue de una en una
    }
    medidor.anota(letras: prompt.length, tokens: modelo.lastPromptTokens);
    _contar(prompt, r.map((c) => c.texto).join('\n#### OTRA\n'), 0, reloj.elapsedMilliseconds);
    if (_parado) throw StateError('Cancelado');
    return [for (final c in r) (texto: c.texto, cortada: c.cortada)];
  }

  String _prompt(String system, String input) => const PromptBuilder()
      .build(systemPrompt: system, history: const [], userMessage: input, template: plantilla);

  void _contar(String prompt, String salida, int prefill, int total) {
    cuenta
      ..llamadas += 1
      ..letras += prompt.length
      ..tokens += modelo.lastGeneratedTokens
      ..reusados += modelo.lastReusedTokens
      ..copiados += modelo.lastAcceptedTokens
      ..prefillMs += prefill
      ..genMs += total - prefill;
    if (_entorno['ANTICRISTO_TRACE'] case final traza?) {
      File(traza).writeAsStringSync(
          '##### ENTRADA ${cuenta.llamadas}\n$prompt\n##### SALIDA ${cuenta.llamadas}\n$salida\n',
          mode: FileMode.append);
    }
  }

  Future<String> _generar(String system, String input,
      {int? maxTokens, double? temperatura, String gramatica = ''}) async {
    _parado = false;
    final prompt = _prompt(system, input);
    final reloj = Stopwatch()..start();
    final salida = StringBuffer();
    int? primero;
    var piezas = 0;
    await for (final t in modelo.generate(prompt,
        sampling: LlamaSampling(
            temperature: temperatura ?? 0,
            nPredict: maxTokens ?? policy.salida,
            repeatPenalty: penaliza,
            gramatica: gramatica),
        stops: allStopSequences)) {
      primero ??= reloj.elapsedMilliseconds;
      salida.write(t);
      if (++piezas % 16 == 0 && AccionModelo.basta(salida.toString())) break;
    }
    medidor.anota(letras: prompt.length, tokens: modelo.lastPromptTokens, cortada: modelo.lastTruncated);
    _contar(prompt, salida.toString(), primero ?? reloj.elapsedMilliseconds, reloj.elapsedMilliseconds);
    if (_parado) throw StateError('Cancelado');
    return salida.toString();
  }

  @override
  void parar() {
    _parado = true;
    modelo.stop();
  }

  @override
  Future<void> cerrar() => modelo.dispose();
}
