// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/panel_agente.dart
//
// Conversación con el agente local: tarea, plan, acciones, pruebas y resultado.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../movimiento.dart';

import '../../app_colors.dart';
import '../../services/code/code_agent.dart';
import '../../services/code/estudio.dart';
import '../../services/code/mcp.dart';
import '../../services/code/second_context_stub.dart'
    if (dart.library.io) '../../services/code/second_context.dart';
import '../../services/model_manager.dart';
import '../primeros_pasos.dart';
import 'dialogo_mcp.dart';

class PanelAgente extends StatefulWidget {
  final Estudio estudio;
  final TextEditingController tarea;
  final FocusNode foco;
  final VoidCallback alElegirModelo;
  final VoidCallback alVerCambios;

  /// Lo que se ve cuando aún no hay conversación.
  final Widget vacio;
  const PanelAgente(
      {super.key,
      required this.estudio,
      required this.tarea,
      required this.foco,
      required this.alElegirModelo,
      required this.alVerCambios,
      required this.vacio});

  @override
  State<PanelAgente> createState() => _PanelAgenteState();
}

class _PanelAgenteState extends State<PanelAgente> {
  final _scroll = ScrollController();
  int _vistos = 0;
  bool _tecnico = false;

  Estudio get e => widget.estudio;

  @override
  void initState() {
    super.initState();
    widget.tarea.addListener(_escrito);
  }

  @override
  void dispose() {
    widget.tarea.removeListener(_escrito);
    _scroll.dispose();
    super.dispose();
  }

  void _escrito() {
    e.borrador = widget.tarea.text;
    if (mounted) setState(() {});
  }

  /// `@` seguido de texto justo antes del cursor.
  RegExpMatch? get _referencia {
    final t = widget.tarea.text;
    final s = widget.tarea.selection;
    final fin = s.isValid ? s.end.clamp(0, t.length) : t.length;
    return RegExp(r'(?:^|\s)@([\p{L}\p{M}\p{N}_\-./]*)$', unicode: true).firstMatch(t.substring(0, fin));
  }

  List<String> get _sugerencias {
    final m = _referencia;
    final f = e.files;
    if (m == null || f == null) return const [];
    final q = m[1]!.toLowerCase();
    final carpetas = {
      for (final n in f.names)
        if (n.contains('/')) n.substring(0, n.lastIndexOf('/') + 1)
    };
    return [...f.names, ...carpetas]
        .where((n) => n.toLowerCase().contains(q) && n != m[1])
        .take(6)
        .toList();
  }

  void _poner(String ruta) {
    final m = _referencia;
    if (m == null) return;
    final t = widget.tarea.text;
    final ini = m.end - m[1]!.length;
    final nuevo = '${t.substring(0, ini)}$ruta ${t.substring(m.end)}';
    widget.tarea.value = TextEditingValue(
        text: nuevo,
        selection: TextSelection.collapsed(offset: ini + ruta.length + 1));
    widget.foco.requestFocus();
  }

  void _enviar() {
    final t = widget.tarea.text.trim();
    if (t.isEmpty) return;
    e.enviar(t);
    // Si no arrancó (modelo ocupado), la tarea escrita no se pierde.
    if (e.ocupado) widget.tarea.clear();
  }

  @override
  Widget build(BuildContext context) {
    // Al escribir, sigue el final salvo que la persona haya subido a leer.
    final alFinal = _scroll.hasClients &&
        _scroll.position.maxScrollExtent - _scroll.offset < 40;
    if (e.mensajes.length != _vistos || (e.ocupado && alFinal)) {
      _vistos = e.mensajes.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
    return Column(children: [
      _cabecera(),
      const Divider(height: 1),
      Expanded(
        child: SelectionArea(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            children: [
                if (e.mensajes.isEmpty) widget.vacio,
                const PrepararIA(codigo: true),
              ..._mensajes(),
              if (e.ocupado) Entrada(child: ListenableBuilder(
                listenable: e.progresoModelo,
                builder: (context, _) {
                  if (_scroll.hasClients && _scroll.position.maxScrollExtent - _scroll.offset < 40) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
                    });
                  }
                  return _enCurso();
                },
              )),
              if (!e.ocupado && e.interrumpida != null) _continuar(),
              if (!e.ocupado && e.hayCambios && e.mensajes.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: widget.alVerCambios,
                      icon: const Icon(Icons.difference_outlined, size: 18),
                      label: Text('Revisar ${e.files!.modified.length} archivo(s)')),
                ),
            ],
          ),
        ),
      ),
      const Divider(height: 1),
      _redactor(),
    ]);
  }

  Widget _cabecera() {
    final m = e.modelos;
    final listo = m.isModelReady(ModelId.general);
    final estado = m.getState(ModelId.general);
    final nombre = m.activeModelName;
    final sub = switch (estado) {
      ModelState.loading => 'Cargando el modelo…',
      ModelState.downloading =>
        'Descargando ${(m.getProgress(ModelId.general) * 100).round()} %',
      ModelState.ready => '${m.contextSize} tokens de contexto · en este dispositivo',
      ModelState.downloaded => 'Se cargará al usarlo',
      ModelState.error when nombre != null => 'No se pudo cargar',
      _ => 'Elige un GGUF para usar el agente',
    };
    return InkWell(
      onTap: e.bloqueado ? null : widget.alElegirModelo,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(children: [
          AnimatedContainer(duration: ritmo(context),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(11),
              color: listo ? AppColors.success.withValues(alpha: .12) : AppColors.surface),
            child: Icon(Icons.memory, size: 20,
              color: listo ? AppColors.success : AppColors.textMuted)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nombre ?? 'Sin modelo',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              Text(sub,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ]),
          ),
          if (e.repo != null)
          IconButton(tooltip: 'Opciones del agente',
            onPressed: e.bloqueado ? null : _opciones, icon: const Icon(Icons.tune, size: 20))
          else
            Icon(Icons.expand_more, color: AppColors.placeholder),
        ]),
      ),
    );
  }

  Future<void> _opciones() async {
    final opcion = await showModalBottomSheet<String>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, actualizar) {
        void cambiar(VoidCallback accion) {
          if (e.bloqueado || e.repo == null) return;
          actualizar(accion);
          e.avisar();
        }
        return SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Opciones del agente', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            const SizedBox(height: 18),
            SegmentedButton<ModoCode>(showSelectedIcon: false, segments: const [
              ButtonSegment(value: ModoCode.preguntar, label: Text('Preguntar')),
              ButtonSegment(value: ModoCode.planificar, label: Text('Planificar')),
              ButtonSegment(value: ModoCode.programar, label: Text('Programar')),
            ], selected: {e.modo}, onSelectionChanged: (s) => cambiar(() => e.modo = s.first)),
            const SizedBox(height: 12),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.visibility_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Enseñar cada archivo que cambia'),
              value: e.seguir, onChanged: (v) => cambiar(() => e.seguir = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.description_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Consultar mis documentos'),
              value: e.usarDocumentos, onChanged: (v) => cambiar(() => e.usarDocumentos = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.fact_check_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Revisión por especialistas'),
              subtitle: const Text('Compatibilidad y diseño de pruebas. Dos consultas locales de solo lectura al terminar los cambios.'),
              value: e.segundaOpinion, onChanged: (v) => cambiar(() => e.segundaOpinion = v)),
            if (parallelAvailable && e.repo?.canTest == true)
              SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.groups_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Dos agentes en paralelo'),
                value: e.paralelo, onChanged: (v) => cambiar(() => e.paralelo = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.bookmarks_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Recordar este proyecto'),
              value: e.usarMemoria, onChanged: (v) => cambiar(() { e.cambiarMemoria(v); })),
            ListTile(contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('Cola de tareas'),
              subtitle: Text(e.pendientes.isEmpty ? 'Ejecutar y verificar paso a paso'
                  : '${e.pendientes.length} pendientes'),
              onTap: () => Navigator.pop(ctx, 'cola')),
            ListTile(contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.insights_outlined),
              title: const Text('Impacto y rendimiento'),
              onTap: () => Navigator.pop(ctx, 'impacto')),
            if (ClienteMcp.disponible)
              ListTile(leading: const Icon(Icons.extension_outlined), title: const Text('Herramientas externas (MCP)…'),
                onTap: () => Navigator.pop(ctx, 'mcp')),
            if (e.usarMemoria) ...[
              ListTile(leading: const Icon(Icons.book_outlined), title: const Text('Ver lo que recuerda'),
                onTap: () => Navigator.pop(ctx, 'recuerdos')),
              ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Borrar lo recordado'),
                onTap: () => Navigator.pop(ctx, 'olvidar')),
            ],
          ])));
      }));
    if (!mounted || e.repo == null || e.bloqueado) return;
    if (opcion == 'cola') return _cola();
    if (opcion == 'impacto') {
      final f = e.repo!.files;
      final grafo = f.graph;
      final rutas = {if (e.activo != null) e.activo!, ...f.modified};
      return showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Impacto y rendimiento'),
        content: SizedBox(width: 520, child: SingleChildScrollView(
          child: SelectableText([
            'Última tarea · motor principal', e.medicion.resumen,
            'Pruebas · ${e.repo?.suite ?? "sin proyecto"}',
            if (rutas.isEmpty) 'Abre un archivo para ver sus dependientes.',
            for (final n in rutas.take(8)) '\n$n\n${grafo.informe(n)}',
          ].join('\n')))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
      ));
    }
    if (opcion == 'mcp') mostrarMcp(context, e);
    if (opcion == 'recuerdos') _verMemoria(context);
    if (opcion == 'olvidar') {
      e.cambiarMemoria(true, borrar: true);
      e.avisar();
    }
  }

  Future<void> _cola() async {
    final formulario = GlobalKey<FormState>();
    var texto = '';
    final iniciar = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, actualizar) {
        final tareas = e.pendientes;
        final disponible = e.repo?.canTest == true && e.conflictos.isEmpty && e.interrumpida == null;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Cola de tareas', style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text('Cada paso se prueba en la copia local. Ante una duda se pausa. '
                  'Sin herramientas externas ni guardado en el proyecto.'),
              const SizedBox(height: 12),
              Form(key: formulario, child: TextFormField(
                maxLength: 500, onChanged: (v) => texto = v,
                enabled: tareas.length < 12,
                decoration: InputDecoration(hintText: 'Añade una tarea',
                  suffixIcon: IconButton(tooltip: 'Añadir a la cola', icon: const Icon(Icons.add),
                    onPressed: () {
                      if (!e.encolar(texto)) return;
                      formulario.currentState?.reset();
                      actualizar(() => texto = '');
                    })))),
              AnimatedSize(duration: const Duration(milliseconds: 220), child: Column(children: [
                for (final (i, t) in tareas.indexed)
                  ListTile(contentPadding: EdgeInsets.zero, leading: Text('${i + 1}'),
                    title: Text(t), trailing: IconButton(tooltip: 'Quitar de la cola',
                      onPressed: () => actualizar(() => e.quitarTarea(i)),
                      icon: const Icon(Icons.close))),
              ])),
              SwitchListTile(contentPadding: EdgeInsets.zero,
                title: const Text('Exigir también análisis estático'),
                subtitle: const Text('Se pausará si el analizador no está disponible.'),
                value: e.exigirAnalisis, onChanged: (v) {
                  actualizar(() => e.exigirAnalisis = v);
                  e.avisar();
                }),
              if (!disponible) const Text('Se necesitan pruebas ejecutables, una copia sin conflictos '
                  'y ninguna tarea interrumpida.'),
              const SizedBox(height: 12),
              FilledButton.icon(icon: const Icon(Icons.play_arrow_rounded),
                onPressed: disponible && tareas.isNotEmpty ? () => Navigator.pop(ctx, true) : null,
                label: Text('Ejecutar en orden (${tareas.length})')),
            ]));
      }));
    if (mounted && iniciar == true) await e.ejecutarCola();
  }

  Future<void> _verMemoria(BuildContext context) async {
    final t = await e.verMemoria();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lo que recuerdo de este proyecto'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: SelectableText(t.isEmpty
                ? 'Todavía nada. Al terminar una tarea guardo la estructura, las decisiones, '
                    'los errores resueltos y lo que quede pendiente. Todo se queda en este equipo.'
                : t),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  /// Los pasos seguidos se agrupan en una sola fila plegable.
  List<Widget> _mensajes() {
    final out = <Widget>[];
    for (var i = 0; i < e.mensajes.length; i++) {
      final m = e.mensajes[i];
      switch (m.tipo) {
        case TipoMensaje.persona:
          out.add(Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
            child: Text(m.texto, style: const TextStyle(fontSize: 14)),
          ));
        case TipoMensaje.paso:
          if (m.titulo.startsWith('Especialista · ')) {
            out.add(Entrada(child: _plegable(m.titulo,
              'Sugerencia de IA sin verificar.\n\n${m.texto.split('\n').skip(1).join('\n')}',
              Icons.groups_outlined, AppColors.text, false)));
            break;
          }
          final rechazo = m.titulo.startsWith('Rechazado') || m.titulo.startsWith('Sin aplicar');
          final archivo = m.titulo.startsWith('Archivo ·');
          final consulta = m.titulo.startsWith('Consulta ·');
          final titulo = archivo ? m.texto.replaceFirst('Archivo · modificado ', 'Editado · ')
              : consulta ? m.texto.replaceFirst('Consulta · read ', 'Leído · ') : m.texto;
          out.add(Entrada(child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(rechazo ? Icons.info_outline : archivo || consulta
                  ? Icons.check_circle : Icons.circle_outlined, size: 17,
                  color: rechazo ? AppColors.warning : archivo || consulta
                      ? AppColors.success : AppColors.muted),
              const SizedBox(width: 9),
              Expanded(child: Text(titulo, style: TextStyle(fontSize: 14, color: AppColors.text))),
            ]),
          )));
        case TipoMensaje.plan:
          out.add(_plegable('Plan', m.texto, Icons.list_alt, AppColors.text, true));
        case TipoMensaje.prueba:
          final ok = m.titulo.contains('OK');
          out.add(_plegable(
              m.titulo.contains('antes de cambiar')
                  ? (ok ? 'Las pruebas que ya había pasan' : 'Ya fallaban pruebas')
                  : ok ? 'Pruebas correctas' : 'Pruebas fallidas',
              m.texto.split('\n').skip(1).join('\n'),
              ok ? Icons.check_circle_outline : Icons.error_outline,
              ok ? AppColors.success : AppColors.danger,
              false,
              codigo: true));
        case TipoMensaje.agente:
        case TipoMensaje.aviso:
        case TipoMensaje.error:
          out.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(m.texto,
                style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: switch (m.tipo) {
                      TipoMensaje.error => AppColors.danger,
                      TipoMensaje.aviso => AppColors.warning,
                      _ => AppColors.text,
                    })),
          ));
      }
    }
    return out;
  }

  Widget _plegable(String titulo, String texto, IconData icono, Color color,
          bool abierto,
          {bool codigo = false}) =>
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey('$titulo${texto.hashCode}'),
          dense: true,
          initiallyExpanded: abierto,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(left: 24, bottom: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: Icon(icono, size: 18, color: color),
          minTileHeight: 32,
          title: Text(titulo,
              style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
          children: [
            Text(texto.trim(),
                style: TextStyle(
                    fontFamily: codigo ? 'JetBrainsMono' : null,
                    fontSize: codigo ? 12 : 13,
                    height: 1.45))
          ],
        ),
      );

  Widget _enCurso() {
    final t = e.parcialVisible;
    final tecnico = e.modo == ModoCode.programar && e.repo != null;
    final paso = e.mensajes.lastOrNull;
    final titulo = e.herramientaActiva != null ? 'Ejecutando ${e.herramientaActiva}…'
        : !tecnico ? 'Preparando respuesta…'
        : paso?.tipo == TipoMensaje.persona ? 'Analizando el encargo…'
        : paso?.titulo.startsWith('Ejecutando las pruebas') == true ? 'Ejecutando pruebas…'
        : paso != null && paso.tipo == TipoMensaje.prueba && paso.titulo.contains('FALLIDAS')
            ? 'Revisando el fallo…' : 'Preparando cambios…';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox.square(dimension: 16, child: CircularProgressIndicator(
            strokeWidth: 2, color: AppColors.orange,
            value: ritmo(context) == Duration.zero ? .7 : null)),
          const SizedBox(width: 10),
          Expanded(child: AnimatedSwitcher(duration: ritmo(context),
            child: Text(e.actividadEquipo ?? titulo, key: ValueKey(e.actividadEquipo ?? titulo),
              style: const TextStyle(fontWeight: FontWeight.w600)))),
          if (tecnico)
            IconButton(tooltip: _tecnico ? 'Ocultar registro técnico' : 'Ver registro técnico',
              onPressed: () => setState(() => _tecnico = !_tecnico),
              icon: Icon(_tecnico ? Icons.expand_less : Icons.data_object, size: 19)),
        ]),
        if (e.primerFragmentoMs != null && e.parcial.isNotEmpty)
          Padding(padding: const EdgeInsets.only(left: 26),
            child: Text([
              'Inicio ${(e.primerFragmentoMs! / 1000).toStringAsFixed(1)} s',
              if (e.ritmo != null) '≈ ${e.ritmo!.toStringAsFixed(1)} tokens/s',
            ].join(' · '),
              style: TextStyle(fontSize: 12, color: AppColors.muted))),
        if (t.isNotEmpty && (!tecnico || _tecnico))
          Text(t.substring(math.max(0, t.length - 600)), style: TextStyle(
            fontFamily: tecnico ? 'JetBrainsMono' : null, fontSize: tecnico ? 12 : 14,
            color: AppColors.textMuted)),
      ]),
    );
  }

  Widget _continuar() => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            border: Border.all(color: AppColors.lineStrong),
            borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tarea sin terminar: ${e.interrumpida}',
              style: const TextStyle(fontSize: 13)),
          Wrap(spacing: 8, children: [
            TextButton(onPressed: e.continuar, child: const Text('Continuar')),
            TextButton(
                onPressed: () {
                  e.interrumpida = null;
                  e.avisar();
                },
                child: const Text('Olvidar')),
          ]),
        ]),
      );

  Widget _redactor() {
    final sug = _sugerencias;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (sug.isNotEmpty)
          SizedBox(
            height: 36,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final s in sug)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(s, style: const TextStyle(fontSize: 12)),
                      onPressed: () => _poner(s)),
                ),
            ]),
          ),
        MarcoEntrada(child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: TextField(
            controller: widget.tarea,
            focusNode: widget.foco,
            enabled: !e.ocupado,
            minLines: 1,
            maxLines: 6,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
              filled: false,
              enabledBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: e.repo == null ? 'Pregunta algo sobre programación' : 'Describe una tarea…'),
          )),
          IconButton.filled(
            tooltip: e.ocupado ? 'Detener' : 'Ejecutar agente',
            onPressed: e.ocupado ? e.detener : e.abriendo ? null : _enviar,
            icon: AnimatedSwitcher(duration: ritmo(context),
              child: Icon(e.ocupado ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                semanticLabel: e.ocupado ? 'Detener' : 'Ejecutar agente',
                key: ValueKey(e.ocupado), size: 21))),
        ])),
        const SizedBox(height: 8),
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<ModoCode>(
              value: e.modo,
              isDense: true,
              style: TextStyle(fontSize: 13, color: AppColors.text),
              onChanged: e.ocupado
                  ? null
                  : (v) {
                      e.modo = v!;
                      e.avisar();
                    },
              items: const [
                DropdownMenuItem(value: ModoCode.preguntar, child: Text('Preguntar')),
                DropdownMenuItem(value: ModoCode.planificar, child: Text('Planificar')),
                DropdownMenuItem(value: ModoCode.programar, child: Text('Programar')),
              ],
            ),
          ),
          if (e.repo != null)
            Text('@archivo o @carpeta/', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      ]),
    );
  }
}
