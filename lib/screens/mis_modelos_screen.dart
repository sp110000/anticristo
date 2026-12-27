// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/mis_modelos_screen.dart
//
// Selector de modelos GGUF, el mismo desde Chat y desde Code: biblioteca,
// ficha con lo que se sabe de cada uno, ajustes del motor y catálogo.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';

import '../app_colors.dart';
import '../services/biblioteca/ajustes_motor.dart';
import '../services/biblioteca/ficha_modelo.dart';
import '../services/biblioteca/prueba_modelo.dart';
import '../services/engine/motor_info.dart';
import '../services/generation_coordinator.dart';
import '../services/gpu/gpu_settings.dart';
import '../services/model_manager.dart';
import '../services/prompt_builder.dart';
import '../services/ruta_local.dart';
import '../services/storage/model_file_ref.dart';
import '../services/storage/model_source_picker_factory.dart';
import '../services/uso_modelo.dart';
import '../widgets/pedir_texto.dart';
import 'model_management_screen.dart';

class MisModelosScreen extends StatefulWidget {
  const MisModelosScreen({super.key, this.soloMotor = false});
  final bool soloMotor;

  @override
  State<MisModelosScreen> createState() => _MisModelosScreenState();
}

class _MisModelosScreenState extends State<MisModelosScreen> {
  final m = ModelManager.instance;
  final _selector = createModelSourcePicker();
  String? _haciendo;
  double? _progreso;
  bool _parar = false;
  late AjustesMotor _a = m.ajustes;

  @override
  void dispose() {
    _parar = true;
    super.dispose();
  }

  Future<void> _hacer(String que, Future<String?> Function() f) async {
    setState(() {
      _haciendo = que;
      _progreso = null;
      _parar = false;
    });
    String? texto;
    try {
      texto = await f();
    } catch (e) {
      texto = '$e'.replaceFirst('Bad state: ', '');
    }
    if (!mounted) return;
    setState(() => _haciendo = null);
    if (texto != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texto), duration: const Duration(seconds: 6)));
    }
  }

  Future<void> _importar() async {
    final ref = await elegirOEscribir<ModelFileRef>(context,
        selector: () => _selector.pick(extensions: const ['gguf']),
        porRuta: (r) async => ModelFileRef(
            token: r,
            fileName: r.split(RegExp(r'[/\\]')).last,
            sizeBytes: await tamanoRuta(r)),
        titulo: 'Archivo GGUF',
        pista: '/home/usuario/modelo.gguf');
    if (ref == null) return;
    await _hacer('Añadiendo ${ref.fileName}', () async {
      final f = await m.importarModelo(ref, onProgress: (d, t) {
        if (mounted && t > 0) setState(() => _progreso = d / t);
      });
      return '${f.nombre} está en tu biblioteca. Pulsa «Usar» para cargarlo.';
    });
  }

  /// Comprobación real: generar texto y resolver una tarea con herramientas.
  Future<void> _comprobar(FichaModelo f) => _hacer('Comprobando ${f.nombre}', () async {
        if (m.fichaActiva?.locator != f.locator || !m.isModelReady(ModelId.general)) {
          await m.usarModelo(f);
        }
        if (!m.uso.ocupar(UsuarioModelo.code)) throw StateError(m.uso.impedimento(null)!);
        try {
          final r = await probarModelo((s, i, {maxTokens, temperatura}) async {
            final ctx = await m.getContext(ModelId.general);
            return m
                .generateStream(
                    contextId: ctx,
                    prompt: const PromptBuilder().build(
                        systemPrompt: s,
                        history: const [],
                        userMessage: i,
                        template: m.activeTemplate),
                    usuario: UsuarioModelo.code,
                    options: GenerationOptions(
                        maxTokens: maxTokens ?? 512,
                        temperature: temperatura ?? 0,
                        repeatPenalty: 1))
                .join();
          }, m.contextSize, parado: () => _parar);
          if (r.genera) await m.anotarNivel(NivelModelo.genera);
          if (r.resuelve == true) await m.anotarNivel(NivelModelo.resuelve);
          return r.detalle;
        } finally {
          m.uso.liberar(UsuarioModelo.code);
        }
      });

  static String _tam(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
      : '${bytes >> 20} MB';
  static String _gb(int mb) =>
      mb >= 1024 ? '${(mb / 1024).toStringAsFixed(1)} GB' : '$mb MB';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        const id = ModelId.general;
        final descargando = m.getState(id) == ModelState.downloading;
        final ocupado = _haciendo != null || descargando || m.uso.titular != null;
        return Scaffold(
          appBar: AppBar(centerTitle: true, title: widget.soloMotor
              ? null : const Entrada(child: Text('Mis modelos'))),
          body: LayoutBuilder(builder: (context, box) => ListView(
              padding: EdgeInsets.symmetric(
                  vertical: 16, horizontal: math.max(16, (box.maxWidth - 760) / 2)),
              children: [
            if (_haciendo != null || descargando) ...[
              Text(_haciendo ?? 'Descargando ${m.models[id]!.displayName}'),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                  value: descargando ? m.getProgress(id) : _progreso),
              const SizedBox(height: 16),
            ],
            if (m.getError(id) case final err?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(err, style: TextStyle(color: AppColors.danger)),
              ),

            if (!widget.soloMotor) ...[
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
              if (_selector.isSupported)
                FilledButton.icon(
                    onPressed: ocupado
                        ? null
                        : () => _importar().catchError((Object e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('No se pudo abrir: $e')));
                            }),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Importar GGUF')),
              OutlinedButton.icon(
                  onPressed: _haciendo != null
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => const ModelManagementScreen())),
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text('Descargar del catálogo')),
              if (m.isModelReady(id))
                OutlinedButton(
                    onPressed: ocupado
                        ? null
                        : () => _hacer('Liberando memoria', () async {
                              await m.liberarMemoria();
                              return 'Memoria liberada. El modelo se cargará de nuevo al usarlo.';
                            }),
                    child: const Text('Liberar memoria')),
            ]),
        const SizedBox(height: 20),
            if (m.biblioteca.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                    'Aún no hay modelos. Importa un archivo .gguf o descarga uno del catálogo.'),
              ),
            for (final f in m.biblioteca) _ficha(f, ocupado),
        const SizedBox(height: 24),
        ],
            if (!widget.soloMotor)
              ListTile(
                contentPadding: EdgeInsets.zero, leading: const Icon(Icons.tune),
                title: const Text('Ajustes del motor'), trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                  builder: (_) => const MisModelosScreen(soloMotor: true))),
              )
            else ...[
              const Entrada(child: Text('Ajustes del motor',
                style: TextStyle(fontSize: 28, letterSpacing: -.8, fontWeight: FontWeight.w700))),
              const SizedBox(height: 20),
              _ajustes(ocupado),
              const SizedBox(height: 16),
              Text(motorDescripcion(), style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          ])),
        );
      });

  Widget _ficha(FichaModelo f, bool ocupado) {
    final activo = m.fichaActiva?.locator == f.locator;
    final cargado = activo && m.isModelReady(ModelId.general);
    final ram = m.deviceProfile?.totalRamMb;
    final ctx = m.ventanaPara(f);
    final estimada = f.memoriaMb(ctx);
    final justo = ram != null && estimada > ram * .75;
    final datos = [
      ('Arquitectura', f.arquitectura ?? 'desconocida'),
      ('Cuantización', f.cuantizacion ?? 'sin indicar'),
      ('Tamaño', '${_tam(f.bytes)}${f.parametros == null ? '' : ' · ${f.parametros} parámetros'}'),
      ('Memoria estimada',
        '${_gb(estimada)} con $ctx tokens${f.ramMb != null && f.ramMb! > 0 ? ' · la app ocupó ${_gb(f.ramMb!)} al cargarlo' : ''}'),
      ('Contexto', f.contextoMaximo == null ? 'sin indicar' : 'hasta ${f.contextoMaximo} tokens'),
      ('Plantilla', '${f.plantilla.name}${f.plantillaSegura ? '' : ' (supuesta: el archivo no indica una conocida)'}'),
      if (f.tokensPorSegundo != null)
        ('Velocidad medida', '${f.tokensPorSegundo!.toStringAsFixed(1)} tokens/s'),
    ];
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: activo ? AppColors.orange : AppColors.line)),
      child: ExpansionTile(
        shape: const Border(),
        initiallyExpanded: false,
        leading: Icon(cargado ? Icons.check_circle : Icons.view_in_ar_outlined,
            color: cargado ? AppColors.success : AppColors.muted),
        title: Text(f.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
            [
              cargado ? 'En uso' : activo ? 'Elegido, sin cargar' : null,
              f.nivel.titulo,
              _tam(f.bytes),
            ].whereType<String>().join(' · '),
            style: const TextStyle(fontSize: 12)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (k, v) in datos)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    width: 130,
                    child: Text(k,
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textMuted))),
                Expanded(child: Text(v, style: const TextStyle(fontSize: 13))),
              ]),
            ),
          const SizedBox(height: 8),
          for (final n in NivelModelo.values)
            Row(children: [
              Icon(
                  n.index <= f.nivel.index
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  size: 16,
                  color: n.index <= f.nivel.index
                      ? AppColors.success
                      : AppColors.placeholder),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('${n.titulo}: ${n.detalle.toLowerCase()}',
                      style: const TextStyle(fontSize: 12, height: 1.7))),
            ]),
          for (final aviso in [
            f.avisoArquitectura,
            if (justo) 'Puede no caber en la memoria de este equipo (${_gb(ram)}).',
            if (f.ultimoError != null) 'Último error: ${f.ultimoError}',
          ].whereType<String>())
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(aviso,
                  style: TextStyle(fontSize: 12, color: AppColors.warning)),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            if (!cargado)
              FilledButton(
                  onPressed: ocupado
                      ? null
                      : () => _hacer('Cargando ${f.nombre}', () async {
                            await m.usarModelo(f);
                            return null;
                          }),
                  child: const Text('Usar')),
            OutlinedButton(
                onPressed: ocupado ? null : () => _comprobar(f),
                child: const Text('Comprobar')),
            TextButton(
                onPressed: ocupado ? null : () => _quitar(f),
                child: const Text('Quitar')),
          ]),
        ],
      ),
    );
  }

  Future<void> _quitar(FichaModelo f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Quitar ${f.nombre}'),
        content: const Text(
            'Si el archivo está en la carpeta de Intelligence se borrará. Si lo '
            'abriste desde otra carpeta, solo se quita de la lista.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Quitar')),
        ],
      ),
    );
    if (ok == true) {
      await _hacer('Quitando', () async {
        await m.quitarModelo(f);
        return null;
      });
    }
  }

  Widget _ajustes(bool ocupado) {
    final gpu = GpuSettings.instance;
    final cambiado = _a.hilos != m.ajustes.hilos ||
        _a.contexto != m.ajustes.contexto ||
        _a.temperatura != m.ajustes.temperatura;
    AjustesMotor con({int? hilos, int? contexto}) => AjustesMotor(
        hilos: hilos ?? _a.hilos,
        contexto: contexto ?? _a.contexto,
        temperatura: _a.temperatura);
    Widget campo(String titulo, DropdownButton<int> menu) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: AppColors.surface,
              borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)),
            child: DropdownButtonHideUnderline(child: menu)),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      campo('Hilos de CPU', DropdownButton<int>(isExpanded: true,
            value: _a.hilos,
            onChanged: ocupado ? null : (v) => setState(() => _a = con(hilos: v)),
            items: [
              const DropdownMenuItem(value: 0, child: Text('Automático')),
              for (final n in {1, 2, 3, 4, 6, 8, 12, 16, if (_a.hilos > 0) _a.hilos}.toList()..sort())
                DropdownMenuItem(value: n, child: Text('$n')),
            ]),
      ),
      const SizedBox(height: 18),
      campo('Contexto', DropdownButton<int>(isExpanded: true,
            value: _a.contexto,
            onChanged: ocupado ? null : (v) => setState(() => _a = con(contexto: v)),
            items: [
              const DropdownMenuItem(value: 0, child: Text('Automático')),
              for (final n in {2048, 4096, 8192, 16384, 32768, if (_a.contexto > 0) _a.contexto}.toList()..sort())
                DropdownMenuItem(value: n, child: Text('$n')),
            ]),
      ),
      const SizedBox(height: 6),
      Text('Más contexto admite más código y usa más memoria',
        style: TextStyle(color: AppColors.muted, fontSize: 13)),
      const SizedBox(height: 22),
      Row(children: [
        const Expanded(child: Text('Temperatura', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
        Text(_a.temperatura?.toStringAsFixed(2).replaceAll('.', ',') ?? 'Auto'),
      ]),
      Slider(
                  value: _a.temperatura ?? .3,
                  max: 1.5,
                  divisions: 15,
                  onChanged: ocupado
                      ? null
                      : (v) => setState(() => _a = AjustesMotor(
                          hilos: _a.hilos, contexto: _a.contexto, temperatura: v))),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Temperatura automática'),
        subtitle: _a.temperatura == null ? const Text('0,3 en el chat y 0 en Code') : null,
        value: _a.temperatura == null,
        onChanged: ocupado ? null : (v) => setState(() => _a = AjustesMotor(
          hilos: _a.hilos, contexto: _a.contexto, temperatura: v ? null : .3))),
      Divider(height: 1, color: AppColors.line),
      if (gpu.supported)
        ListenableBuilder(
          listenable: gpu,
          builder: (_, __) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Usar GPU (experimental)'),
              subtitle: Text(gpu.enabled != gpu.activeThisRun
                  ? 'Se aplica al reiniciar la app'
                  : gpu.activeThisRun
                      ? gpu.devices.isEmpty ? 'No se detectó ninguna GPU compatible' : gpu.reparto ?? gpu.devices
                      : 'Se usa solo la CPU'),
              value: gpu.enabled,
              onChanged: gpu.setEnabled),
        )
      else if (kIsWeb)
        Text('En el navegador el modelo se ejecuta en la CPU.',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
      const SizedBox(height: 24),
      FilledButton(
            onPressed: ocupado || !cambiado
                ? null
                : () => _hacer('Aplicando ajustes', () async {
                      await m.cambiarAjustes(_a);
                      return 'Ajustes aplicados.';
                    }),
            child: const Text('Aplicar ajustes')),
    ]);
  }
}
