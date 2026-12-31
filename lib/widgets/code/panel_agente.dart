// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/panel_agente.dart
//
// Conversación con el agente local: tarea, plan, acciones, pruebas y resultado.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../icono_lili.dart';

import '../movimiento.dart';

import '../../app_colors.dart';
import '../../services/code/memory_repo.dart';
import '../../services/code/code_agent.dart';
import '../../services/code/estudio.dart';
import '../../services/code/mcp.dart';
import '../../services/code/second_context_stub.dart'
    if (dart.library.io) '../../services/code/second_context.dart';
import '../../services/model_manager.dart';

import 'dialogo_mcp.dart';

class PanelAgente extends StatefulWidget {
  final bool amplio;
  final Estudio estudio;
  final TextEditingController tarea;
  final FocusNode foco;
  final VoidCallback alElegirModelo;
  final VoidCallback alVerCambios;

  /// Lo que se ve cuando aún no hay conversación.
  final Widget vacio;
  const PanelAgente(
      {super.key,
      this.amplio=false,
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
      if(widget.amplio) Padding(padding:const EdgeInsets.only(left:16,right:6),
        child:Row(children:[
          const Expanded(child:Text('Agente',style:TextStyle(fontSize:17,fontWeight:FontWeight.w500))),
          Tooltip(message:e.modelos.fichaActiva?.nombre??e.modelos.activeModelName??'Sin modelo',
            child:IconButton(tooltip:'Opciones del agente',onPressed:e.bloqueado?null:_opciones,
              icon:const IconoLili(Icons.tune,size:18))),
        ])) else _cabecera(),
      const Divider(height: 1),
      Expanded(
        child: SelectionArea(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            children: [
                if (e.mensajes.isEmpty) widget.vacio,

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
              if (!e.ocupado && e.hayCambios && e.mensajes.isNotEmpty && !widget.amplio)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: widget.alVerCambios,
                      icon: const IconoLili(Icons.difference_outlined, size: 18),
                      label: Text(e.repo!.cambios.length == 1 ? 'Revisar 1 archivo' : 'Revisar ${e.repo!.cambios.length} archivos')),
                ),
              if (e.ocupado && e.comprobando) _adelanto(),
              if (!e.ocupado && e.faltan.isNotEmpty && e.hayCambios)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: _ejemplo,
                      icon: const IconoLili(Icons.fact_check_outlined, size: 18),
                      label: const Text('Comprobarlo con un ejemplo mío')),
                ),
              if (!e.ocupado && e.pedidos.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: e.permitirYRepetir,
                      icon: const IconoLili(Icons.lock_open_outlined, size: 18),
                      label: Text('Permitir cambiar ${e.pedidos.join(', ')} y repetir')),
                ),
            ],
          ),
        ),
      ),
      _redactor(),
    ]);
  }

  Widget _cabecera() {
    final m = e.modelos;
    final listo = m.isModelReady(ModelId.general);
    final estado = m.getState(ModelId.general);
    final nombre = m.fichaActiva?.nombre ?? m.activeModelName;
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
            child: IconoLili(Icons.memory, size: 20,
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
            onPressed: e.bloqueado ? null : _opciones, icon: const IconoLili(Icons.tune, size: 20))
          else
            IconoLili(Icons.expand_more, color: AppColors.placeholder),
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
              secondary: Icon(Icons.verified_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Comprobar a fondo'),
              subtitle: const Text('Además de las pruebas del proyecto, comprueba que hace lo que pides. Tarda más; sin esto nunca dirá «verificado».'),
              value: e.aFondo, onChanged: (v) => cambiar(() => e.aFondo = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.visibility_outlined, color: AppColors.textMuted, size: 21),
              title: const Text('Enseñar cada archivo que cambia'),
              value: e.seguir, onChanged: (v) => cambiar(() => e.seguir = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              secondary: IconoLili(Icons.description_outlined, color: AppColors.textMuted, size: 21),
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
    if (opcion == 'mcp') mostrarMcp(context, e);
    if (opcion == 'recuerdos') _verMemoria(context);
    if (opcion == 'olvidar') {
      e.cambiarMemoria(true, borrar: true);
      e.avisar();
    }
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
    final ultima=e.mensajes.lastIndexWhere((m)=>m.tipo==TipoMensaje.persona);
    for (var i = 0; i < e.mensajes.length; i++) {
      if(i==ultima && i>0){
        final anteriores=List<Widget>.of(out);
        out..clear()..add(ExpansionTile(key:PageStorageKey('anteriores-$ultima'),dense:true,
          title:const Text('Actividad anterior'),children:anteriores));
      }
      final m = e.mensajes[i];
      switch (m.tipo) {
        case TipoMensaje.persona:
          out.add(Align(alignment:Alignment.centerRight,child:Container(
            margin: const EdgeInsets.only(left:32, top: 12, bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: AppColors.userBubble, borderRadius: BorderRadius.circular(16)),
            child: Text(m.texto, style: const TextStyle(fontSize: 14)),
          )));
        case TipoMensaje.paso:
          var fin=i;
          while(fin+1<e.mensajes.length && e.mensajes[fin+1].tipo==TipoMensaje.paso){
            fin++;
          }
          if(fin>i){
            final pasos=e.mensajes.sublist(i,fin+1);
            final avisos=pasos.where((p)=>p.titulo.startsWith('Rechazado')||p.titulo.startsWith('Sin aplicar')).length;
            out.add(_plegable('${pasos.length} pasos${avisos==0?'':' · $avisos sin aplicar'}',
              pasos.map((p)=>p.texto).join('\n\n'),Icons.list_alt,
              avisos==0?AppColors.textMuted:AppColors.warning,false));
            i=fin;
            break;
          }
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
          out.add(_plegable('Plan', m.texto, Icons.list_alt, AppColors.text, false));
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
            child: Text.rich(TextSpan(children:[
              for(final parte in RegExp(r'`[^`\n]+`|[^`]+|`').allMatches(m.texto))
                if(parte[0]!.startsWith('`') && parte[0]!.length>2)
                  TextSpan(text:parte[0]!.substring(1,parte[0]!.length-1),
                    style:TextStyle(fontFamily:'JetBrainsMono',fontSize:13,backgroundColor:AppColors.surfaceGrey))
                else TextSpan(text:parte[0])
            ]),style: TextStyle(
                    fontSize: 15,
                    height: 1.55,
                    color: switch (m.tipo) {
                      TipoMensaje.error => AppColors.danger,
                      TipoMensaje.aviso => AppColors.warning,
                      _ => AppColors.text,
                    })),
          ));
      }
    }
    // Los detalles de ejecución siguen a un toque durante la revisión.
    if(widget.amplio && !e.ocupado && ultima>=0 && e.mensajes.last.tipo==TipoMensaje.agente){
      final ini=ultima==0?1:2;
      if(out.length>ini+1){
        final actividad=out.sublist(ini,out.length-1);
        out.replaceRange(ini,out.length-1,[ExpansionTile(
          key:PageStorageKey('pasos-$ultima'),dense:true,tilePadding:EdgeInsets.zero,
          title:Text('Actividad',style:TextStyle(color:AppColors.muted,fontSize:13)),children:actividad)]);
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
          leading: IconoLili(icono, size: 18, color: color),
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
              icon: IconoLili(_tecnico ? Icons.expand_less : Icons.data_object, size: 19)),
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

  /// El cambio ya se puede mirar aunque falte comprobarlo.
  Widget _adelanto() => Entrada(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              border: Border.all(color: AppColors.lineStrong),
              borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Las pruebas pasan. Sigo comprobando que haga lo que pides.',
                style: TextStyle(fontSize: 13)),
            Wrap(spacing: 8, children: [
              TextButton(
                  onPressed: widget.alVerCambios,
                  child: Text('Revisar ${e.repo!.cambios.length} archivo(s)')),
              TextButton(onPressed: e.bastaDeComprobar, child: const Text('Quedármelo así')),
            ]),
          ]),
        ),
      );

  Future<void> _ejemplo() async {
    var cual = e.faltan.first;
    final c = TextEditingController();
    final texto = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, pintar) => AlertDialog(
          title: const Text('¿Qué tendría que dar?'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Una llamada y su resultado. Lo convierto en una prueba, sin preguntar al modelo.'),
                const SizedBox(height: 12),
                if (e.faltan.length > 1)
                  RadioGroup<String>(
                    groupValue: cual,
                    onChanged: (v) => pintar(() => cual = v ?? cual),
                    child: Column(children: [
                      for (final f in e.faltan)
                        RadioListTile<String>(contentPadding: EdgeInsets.zero, value: f, title: Text(f)),
                    ]),
                  )
                else
                  Text('Para: $cual', style: TextStyle(color: AppColors.textMuted)),
                TextField(
                    controller: c,
                    autofocus: true,
                    autocorrect: false,
                    minLines: 1,
                    maxLines: 4,
                    style: const TextStyle(fontFamily: 'JetBrainsMono'),
                    decoration: const InputDecoration(hintText: "total(3) da 12")),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Probar')),
          ],
        ),
      ),
    );
    if (texto == null || texto.isEmpty || !mounted) return;
    await e.darEjemplo(cual, texto);
    if (mounted && e.borrador.isNotEmpty && widget.tarea.text.isEmpty) widget.tarea.text = e.borrador;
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
        MarcoEntrada(child: Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(
            controller: widget.tarea,focusNode: widget.foco,enabled: !e.ocupado,
            minLines:MediaQuery.viewInsetsOf(context).bottom>0 ? 1 : 2,maxLines:5,
            decoration: InputDecoration(contentPadding:const EdgeInsets.fromLTRB(12,12,12,6),
              filled:false,enabledBorder:InputBorder.none,disabledBorder:InputBorder.none,
              focusedBorder:InputBorder.none,hintText:e.repo==null?'Pregunta algo sobre programación':'Pide otro cambio…')),
          Row(children:[
            if(e.repo!=null)
              IconButton(tooltip:'Mencionar archivo o carpeta',icon:const IconoLili(Icons.add),
                onPressed:e.ocupado ? null : (){
                  final t=widget.tarea;
                  final pos=t.selection.isValid?t.selection.start:t.text.length;
                  final nuevo=t.text.replaceRange(pos,pos,'@');
                  t.value=TextEditingValue(text:nuevo,selection:TextSelection.collapsed(offset:pos+1));
                  widget.foco.requestFocus();
                }),
            if(widget.amplio)const IconoLili(Icons.code,size:19,color:AppColors.orange),
            const SizedBox(width:6),
            Expanded(child:
          Align(alignment:Alignment.centerLeft,child:DropdownButtonHideUnderline(
            child: DropdownButton<ModoCode>(
              value: e.modo,
              isDense:true,isExpanded:!widget.amplio,icon:const IconoLili(Icons.expand_more,size:17),
              style: TextStyle(fontSize: 14, color: AppColors.teal),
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
          ))),
          IconButton.filled(
            tooltip: e.ocupado ? 'Detener' : 'Ejecutar agente',
            style:IconButton.styleFrom(backgroundColor:e.ocupado||widget.tarea.text.trim().isNotEmpty?AppColors.orange:AppColors.surfaceGrey,
              foregroundColor:e.ocupado||widget.tarea.text.trim().isNotEmpty?AppColors.black:AppColors.muted),
            onPressed: e.ocupado ? e.detener : e.abriendo ? null : _enviar,
            icon: AnimatedSwitcher(duration: ritmo(context),
              child: IconoLili(e.ocupado ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                semanticLabel: e.ocupado ? 'Detener' : 'Ejecutar agente',
                key: ValueKey(e.ocupado), size: 21))),
          ]),
        ])),
      ]),
    );
  }
}
