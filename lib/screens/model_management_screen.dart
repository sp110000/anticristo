// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import '../app_colors.dart';
import 'package:vierordt/services/catalog/model_catalog.dart';
import 'package:vierordt/services/embedding/embedding_model.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/rag_service.dart';
import 'package:vierordt/services/vision/lector_vision.dart';
import 'package:vierordt/widgets/tarjeta_vision.dart';

class ModelManagementScreen extends StatefulWidget {
  const ModelManagementScreen({super.key});

  @override
  State<ModelManagementScreen> createState() => _ModelManagementScreenState();
}

class _ModelManagementScreenState extends State<ModelManagementScreen> {
  final ModelManager _modelManager = ModelManager.instance;

  @override
  void initState() {
    super.initState();
    _modelManager.addListener(_onModelStateChanged);
  }

  @override
  void dispose() {
    _modelManager.removeListener(_onModelStateChanged);
    super.dispose();
  }

  void _onModelStateChanged() {
    // Forzamos la reconstrucción del widget cuando el ModelManager notifica cambios.
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true, title: const Entrada(child: Text('Catálogo de modelos')),
      ),
      body: LayoutBuilder(builder: (context, hueco) => ListView(
        padding: EdgeInsets.symmetric(
            vertical: 16, horizontal: math.max(16, (hueco.maxWidth - 760) / 2)),
        children: [
          ..._buildCatalogSection(),
          const Divider(height: 40),
          _buildSemanticCard(),
          if (LectorVision.motor != null) const TarjetaVision(),
          ..._modelManager.models.values.map(_buildModelTile),
        ],
      )),
    );
  }

  // ── Búsqueda por significado (embeddings) ───────────────────────────────

  String _filtro = '';
  bool _semBusy = false;
  String _semPhase = '';
  double? _semProgress;

  Widget _buildSemanticCard() {
    final rag = RagService.instance;
    final active = rag.isOnnxActive;
    Widget opcion(EmbeddingModel m, String que) {
      final puesto = active && rag.modeloEmbeddings == m;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(que),
        subtitle: Text('${m.displayName} · ${m.sizeMb} MB'),
        trailing: puesto
            ? const Text('En uso')
            : OutlinedButton(
                onPressed: _semBusy ? null : () => _installSemantic(m),
                child: Text(active ? 'Cambiar' : 'Activar')),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(active ? Icons.check_circle : Icons.manage_search,
                  color: active ? AppColors.orange : null),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Búsqueda por significado en documentos',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(active
                ? 'Activa. Encuentra en tus documentos los fragmentos relacionados con '
                    'la pregunta aunque usen otras palabras.'
                : 'Sin ella, LILI solo encuentra en tus documentos los fragmentos '
                    'que comparten palabras con la pregunta. Se descarga una sola '
                    'vez; después funciona sin conexión.'),
            opcion(EmbeddingModel.e5, 'Rápida, para cualquier equipo'),
            opcion(EmbeddingModel.gemma,
                'Más precisa; tarda unas cuatro veces más al importar'),
            if (_semBusy) ...[
              const SizedBox(height: 12),
              Text(_semPhase),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: _semProgress),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _installSemantic(EmbeddingModel modelo) async {
    setState(() {
      _semBusy = true;
      _semPhase = 'Descargando modelo…';
      _semProgress = null;
    });
    String? error;
    try {
      await RagService.instance.installSemantic(
          modelo: modelo, onProgress: (phase, p) {
        if (!mounted) return;
        setState(() {
          _semPhase = '$phase… ${(p * 100).round()}%';
          _semProgress = p;
        });
      });
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() => _semBusy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error == null
            ? 'Búsqueda por significado activada.'
            : 'No se pudo activar: $error')));
  }

  Widget _buildModelTile(ModelConfig config) {
    final state = _modelManager.getState(config.id);
    final progress = _modelManager.getProgress(config.id);
    final error = _modelManager.getError(config.id);

    return Card(
      margin: const EdgeInsets.only(bottom: 16.0),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    config.displayName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                _buildStateChip(state),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Tamaño estimado: ${config.estimatedSizeMb} MB',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (config.isRequired)
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(
                  'Este modelo es requerido para el funcionamiento principal.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.orange),
                ),
              ),
            const SizedBox(height: 16),
            if (state == ModelState.downloading)
              if (progress > 0)
                TweenAnimationBuilder<double>(
                  duration: ritmo(context),
                  tween: Tween(end: progress.clamp(0.0, 1.0).toDouble()),
                  builder: (_, v, __) => LinearProgressIndicator(value: v),
                )
              else
                const LinearProgressIndicator(),
            if (state == ModelState.error && error != null)
              Text(
                'Error: $error',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: _buildActionButtons(config, state),
            ),
          ],
        ),
      ),
    );
  }

  // --- Catálogo ---

  bool _refreshing = false;

  List<Widget> _buildCatalogSection() {
    final mm = _modelManager;
    final platform = mm.deviceProfile?.platform ?? 'android';
    final ram = mm.deviceProfile?.totalRamMb;
    final busy = {
      ModelState.downloading,
      ModelState.loading,
      ModelState.unloading
    }.contains(mm.getState(ModelId.general));
    final theme = Theme.of(context);

    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          onChanged: (v) => setState(() => _filtro = v.trim().toLowerCase()),
          decoration: const InputDecoration(
            hintText: 'Filtrar catálogo',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
      ),
      Row(
        children: [
          Expanded(
            child:
                Text('Modelos disponibles', style: theme.textTheme.titleMedium),
          ),
          TextButton.icon(
            onPressed: _refreshing ? null : _refreshCatalog,
            icon: _refreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
            label: const Text('Buscar nuevos'),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          ram == null
              ? 'No se pudo medir la memoria de este dispositivo; se asume 4 GB.'
              : 'Memoria del dispositivo: ${(ram / 1024).toStringAsFixed(1)} GB. '
                  'Se recomienda el mejor modelo que cabe con holgura.',
          style: theme.textTheme.bodySmall,
        ),
      ),

      if (!mm.catalog.forPlatform(platform).any((e) =>
          e.displayName.toLowerCase().contains(_filtro)))
        const Text('Sin modelos para esta búsqueda'),
      for (final e in mm.catalog.forPlatform(platform))
        if (e.displayName.toLowerCase().contains(_filtro))
          _buildCatalogTile(e, ram, busy),
    ];
  }

  Widget _buildCatalogTile(CatalogEntry e, int? ram, bool busy) {
    final mm = _modelManager;
    final installed = mm.installedCatalogId == e.id &&
        !const {ModelState.notDownloaded, ModelState.downloading, ModelState.error}
            .contains(mm.getState(ModelId.general));
    final recommended = mm.recommendedModel?.id == e.id;
    final programar = mm.recomendadoCodigo?.id == e.id;
    final tooBig = e.minRamMb > (ram ?? DeviceProfile.assumedRamMb);
    final size = e.sizeMb >= 1024
        ? '${(e.sizeMb / 1024).toStringAsFixed(1)} GB'
        : '${e.sizeMb} MB';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: Text(e.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          size,
          'formato ${e.template.name}',
          if (recommended && !installed) 'recomendado',
          if (programar) 'el mejor para programar en este equipo'
          else if (e.codigo > 0) 'sirve para programar',
          if (tooBig) 'puede ir lento o no caber en memoria',
        ].join(' · ')),
        leading: const Icon(Icons.view_in_ar_outlined),
        trailing: installed
            ? Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(color: AppColors.success.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(8)),
                child: Text('✓ Instalado', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w600)))
            : OutlinedButton(
                onPressed: busy ? null : () => _confirmInstall(e),
                child:
                    const Text('Instalar'),
              ),
      ),
    );
  }

  Future<void> _confirmInstall(CatalogEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Instalar ${e.displayName}'),
        content: Text(
            '${e.sizeMb >= 20 * 1024 ? 'Ocupa ${(e.sizeMb / 1024).round()} GB de disco y pide '
                '${(e.minRamMb / 1024).round()} GB de memoria. ' : ''}'
            'Se añadirá a «Mis modelos» y se usará en cuanto termine. Los modelos '
            'que ya tienes se conservan. La descarga necesita conexión; después '
            'todo funciona sin internet.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Instalar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _modelManager.installCatalogModel(e);
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$err')));
      }
    }
  }

  Future<void> _refreshCatalog() async {
    setState(() => _refreshing = true);
    final r = await _modelManager.refreshCatalog();
    if (!mounted) return;
    setState(() => _refreshing = false);
    final msg = switch (r) {
      CatalogRefresh.updated => 'Catálogo actualizado.',
      CatalogRefresh.upToDate => 'Ya tienes el catálogo más reciente.',
      CatalogRefresh.notConfigured =>
        'La actualización del catálogo aún no está disponible en esta versión.',
      CatalogRefresh.failed =>
        'No se pudo consultar el catálogo. Comprueba la conexión.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _buildStateChip(ModelState state) {
    Color color;
    String label;
    switch (state) {
      case ModelState.notDownloaded:
        color = Colors.grey;
        label = 'No Descargado';
        break;
      case ModelState.downloading:
        color = AppColors.orange;
        label = 'Descargando';
        break;
      case ModelState.downloaded:
        color = Colors.indigo;
        label = 'En Disco';
        break;
      case ModelState.loading:
        color = AppColors.orange;
        label = 'Cargando';
        break;
      case ModelState.ready:
        color = AppColors.orange;
        label = 'Listo';
        break;
      case ModelState.unloading:
        color = AppColors.orange;
        label = 'Descargando';
        break;
      case ModelState.error:
        color = AppColors.orange;
        label = 'Error';
        break;
    }
    return Chip(
      label: Text(label),
      backgroundColor: color,
      labelStyle: const TextStyle(color: Colors.white),
    );
  }

  List<Widget> _buildActionButtons(ModelConfig config, ModelState state) {
    final bool isRequired = config.isRequired;

    switch (state) {
      case ModelState.notDownloaded:
        return [
          ElevatedButton(
            onPressed: () => _modelManager.downloadModel(config.id),
            child: const Text('Descargar'),
          ),
        ];
      case ModelState.downloading:
        return [
          OutlinedButton(
            onPressed: () => _modelManager.cancelDownload(config.id),
            child: const Text('Cancelar'),
          ),
        ];
      case ModelState.downloaded:
        return [
          if (!isRequired)
            TextButton(
              onPressed: () async {
                await _modelManager.deleteModel(config.id);
                if (mounted) setState(() {});
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.orange),
              child: const Text('Eliminar'),
            ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => _modelManager.loadModel(config.id),
            child: const Text('Cargar en Memoria'),
          ),
        ];
      case ModelState.ready:
        return [
          if (!isRequired)
            TextButton(
              onPressed: () async {
                await _modelManager.deleteModel(config.id);
                if (mounted) setState(() {});
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.orange),
              child: const Text('Eliminar'),
            ),
          const SizedBox(width: 8),
          if (!isRequired)
            OutlinedButton(
              onPressed: () => _modelManager.unloadModel(config.id),
              child: const Text('Descargar de Memoria'),
            ),
        ];
      case ModelState.error:
        return [
          ElevatedButton(
            onPressed: () => _modelManager.downloadModel(config.id),
            child: const Text('Reintentar Descarga'),
          ),
        ];
      case ModelState.loading:
      case ModelState.unloading:
        return [const CircularProgressIndicator()];
    }
  }
}
