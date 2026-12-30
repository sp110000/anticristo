import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/code/estudio.dart';
import '../../services/code/semantica.dart';
import '../../services/enlace/enlace.dart';
import '../movimiento.dart';
import 'prueba_pc_stub.dart' if (dart.library.io) 'prueba_pc_io.dart';

class TerminalCode extends StatefulWidget {
  final Estudio estudio;
  final ValueChanged<String> alPreparar;
  const TerminalCode({super.key, required this.estudio, required this.alPreparar});

  @override
  State<TerminalCode> createState() => _TerminalCodeState();
}

class _TerminalCodeState extends State<TerminalCode> {
  final campo = TextEditingController();
  final foco = FocusNode();
  Estudio get e => widget.estudio;
  int posicion = -1;
  String borrador = '';

  @override
  void dispose() {
    campo.dispose();
    foco.dispose();
    super.dispose();
  }

  void _poner(String texto) {
    campo.value = TextEditingValue(text: texto,
        selection: TextSelection.collapsed(offset: texto.length));
    foco.requestFocus();
  }

  void _historial(int salto) {
    if (e.historialTerminal.isEmpty) return;
    if (posicion == -1) borrador = campo.text;
    posicion = (posicion + salto).clamp(-1, e.historialTerminal.length - 1);
    _poner(posicion == -1 ? borrador : e.historialTerminal[posicion]);
  }

  void _ejecutar() {
    if (e.bloqueado || campo.text.trim().isEmpty) return;
    final orden = campo.text;
    posicion = -1;
    campo.clear();
    e.terminal(orden);
    foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: e,
    builder: (context, _) {
      final activa = e.herramientaActiva;
      final ultima = e.consola.lastOrNull ?? '';
      final estilo = TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12,
          height: 1.5, color: AppColors.text);
      return Column(children: [
        Expanded(child: SizedBox(width: double.infinity,
          child: SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: SelectableText(e.consola.isEmpty
                ? 'Escribe help para ver las órdenes del proyecto.'
                : e.consola.join('\n\n'), style: estilo),
          ))),
        if (activa != null) LinearProgressIndicator(minHeight: 2,
            value: ritmo(context) == Duration.zero ? .5 : null, color: AppColors.orange),
        const Divider(height: 1),
        Row(children: [
          PopupMenuButton<String>(
            tooltip: 'Herramientas e historial',
            icon: Icon(Icons.terminal, size: 19, color: AppColors.teal),
            onSelected: (v) { posicion = -1; _poner(v); },
            itemBuilder: (context) => [
              for (final comando in ['help', 'ls', 'read ', 'search ', 'refs ', 'map ',
                'impact ', 'doctor', 'review', 'metrics', 'queue', 'snapshot ', 'snapshots', 'restore ',
                if (e.repo case ProyectoSemantico motor when motor.admiteLsp)
                  ...['definition ', 'references '],
                'status', 'diff', if (e.repo?.canTest == true) 'test',
                if (e.repo?.puedeComprobar == true) 'check',
                if (e.enDisco && e.files!.names.contains('pubspec.yaml')) 'build',
                if (e.repo?.git != null) ...['git status','git diff','git log','git branches','git worktree list'], 'clear'])
                PopupMenuItem(value: comando, child: Text(comando, style: estilo)),
              if (e.historialTerminal.isNotEmpty) const PopupMenuDivider(),
              for (final h in e.historialTerminal)
                PopupMenuItem(value: h, child: Text(h, maxLines: 1,
                    overflow: TextOverflow.ellipsis, style: estilo)),
            ],
          ),
          Expanded(child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowUp): () => _historial(1),
              const SingleActivator(LogicalKeyboardKey.arrowDown): () => _historial(-1),
            },
            child: TextField(
              key: const ValueKey('orden-code'),
              controller: campo, focusNode: foco, style: estilo,
              autocorrect: false, enableSuggestions: false,
              readOnly: activa != null,
              textInputAction: TextInputAction.send,
              onChanged: (_) => posicion = -1,
              onSubmitted: (_) => _ejecutar(),
              decoration: InputDecoration(
                border: InputBorder.none, isDense: true, filled: false,
                hintText: activa == null ? 'Orden · help' : 'Ejecutando $activa…',
              ),
            ),
          )),
          if (enlaceHabilitado) BotonPruebaPc(estudio: e),
          if (ultima.isNotEmpty && !e.bloqueado)
            IconButton(tooltip: 'Preparar consulta al agente',
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                onPressed: () => widget.alPreparar(ultima)),
          IconButton.filled(
            tooltip: activa != null ? 'Detener herramienta' : 'Ejecutar orden',
            onPressed: activa != null ? e.detener : e.bloqueado ? null : _ejecutar,
            icon: AnimatedSwitcher(duration: ritmo(context),
              child: Icon(activa != null ? Icons.stop_rounded : Icons.arrow_upward,
                key: ValueKey(activa != null), size: 19))),
          const SizedBox(width: 5),
        ]),
      ]);
    },
  );
}
