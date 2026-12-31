// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/panel_cambios.dart
//
// Revisión: diferencias por fragmento, conflictos con el disco y salida del
// trabajo (guardar en el proyecto, ZIP o parche).

import 'package:flutter/material.dart';
import '../icono_lili.dart';

import '../../app_colors.dart';
import '../../services/code/estudio.dart';
import '../../services/code/parche.dart';

class PanelCambios extends StatelessWidget {
  final Estudio estudio;
  final VoidCallback alGuardar;
  final void Function(bool parche) alExportar;
  final void Function(String ruta, [int? linea]) abrir;
  const PanelCambios(
      {super.key,
      required this.estudio,
      required this.alGuardar,
      required this.alExportar,
      required this.abrir});

  @override
  Widget build(BuildContext context) {
    final e = estudio;
    final repo = e.repo;
    if (repo == null) return const SizedBox();
    final f = repo.files;
    final rutas = f.modified.toList()..sort();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(12), children: [
          for (final c in e.conflictos.entries) _conflicto(c.key),
          if (rutas.isEmpty && e.conflictos.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                  'Sin cambios. Lo que edites tú o el agente aparece aquí antes '
                  'de tocar tu proyecto.',
                  style: TextStyle(color: AppColors.textMuted)),
            ),
          for (final n in rutas) _archivo(n),
        ]),
      ),
      if (rutas.isNotEmpty) _estado(e),
      const Divider(height: 1),
      Padding(
          padding: const EdgeInsets.all(8),
          child: OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 6,
              overflowSpacing: 6,
              children: [
                PopupMenuButton<bool>(
                    enabled: !e.bloqueado,
                    tooltip: 'Exportar',
                    onSelected: alExportar,
                    itemBuilder: (_) => [
                          const PopupMenuItem(
                              value: false, child: Text('Descargar ZIP')),
                          if (rutas.isNotEmpty)
                            const PopupMenuItem(
                                value: true, child: Text('Parche Git'))
                        ],
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(
                              rutas.length == 1
                                  ? '1 archivo'
                                  : '${rutas.length} archivos',
                              style: const TextStyle(fontSize: 13)),
                          const IconoLili(Icons.expand_more, size: 16)
                        ]))),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12)),
                      onPressed: e.bloqueado || rutas.isEmpty
                          ? null
                          : () async {
                              final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                          title: const Text(
                                              '¿Descartar todos los cambios?'),
                                          content: const Text(
                                              'Se restaurará la versión original de los archivos modificados y se quitarán los nuevos.'),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx),
                                                child: const Text('Cancelar')),
                                            FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child: const Text('Descartar'))
                                          ]));
                              if (ok == true &&
                                  context.mounted &&
                                  !e.bloqueado &&
                                  identical(repo, e.repo)) {
                                for (final n in rutas) {
                                  e.restaurar(n);
                                }
                              }
                            },
                      child: const Text('Descartar')),
                  FilledButton(
                      style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12)),
                      onPressed: e.bloqueado || rutas.isEmpty
                          ? null
                          : () async {
                              if (e.enDisco) {
                                alGuardar();
                                return;
                              }
                              final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                          title:
                                              const Text('Guardar una copia'),
                                          content: const Text(
                                              'Se descargará el proyecto con los cambios en un ZIP. El original se conserva.'),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx),
                                                child: const Text('Cancelar')),
                                            FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child:
                                                    const Text('Descargar ZIP'))
                                          ]));
                              if (ok == true &&
                                  context.mounted &&
                                  !e.bloqueado &&
                                  identical(repo, e.repo)) {
                                alExportar(false);
                              }
                            },
                      child: Text(rutas.length == 1
                          ? 'Aceptar cambio'
                          : 'Aceptar cambios'))
                ]),
              ])),
    ]);
  }

  Widget _estado(Estudio e) {
    final prueba = e.ultimaPrueba;
    final (icono, color, texto) = e.ocupado
        ? (Icons.timelapse, AppColors.warning, 'Tarea en curso…')
        : e.verificado
            ? (
                Icons.check_circle,
                AppColors.success,
                e.evidencia.isEmpty
                    ? 'Las pruebas pasan'
                    : 'Encargo verificado con pruebas'
              )
            : prueba != null && !prueba.passed
                ? (Icons.error, AppColors.danger, 'Las pruebas fallan')
                : e.duda
                    ? (
                        Icons.help_outline,
                        AppColors.warning,
                        'Las pruebas pasan, pero falta comprobar el encargo'
                      )
                    : (
                        Icons.help_outline,
                        AppColors.warning,
                        e.repo?.canTest ?? false
                            ? 'Sin verificar: ejecuta las pruebas'
                            : 'Sin verificar: este proyecto no tiene pruebas que se puedan ejecutar aquí'
                      );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icono, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(texto,
                style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            for (final t in e.evidencia)
              Text(t,
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
        ),
      ]),
    );
  }

  Widget _conflicto(String n) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        color: AppColors.fondoAviso,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$n cambió en disco',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const Text('Tu copia anterior está guardada, pero no se ha aplicado.',
              style: TextStyle(fontSize: 12)),
          Wrap(spacing: 8, children: [
            TextButton(
                onPressed: () => estudio.usarConflicto(n, true),
                child: const Text('Aplicar mi copia encima')),
            TextButton(
                onPressed: () => estudio.usarConflicto(n, false),
                child: const Text('Quedarme con la del disco')),
          ]),
        ]),
      );

  Widget _archivo(String n) {
    final e = estudio, f = e.files!;
    final nuevo = f.created.contains(n);
    final despues = f.contents(n);
    final fs = Parche.fragmentos(e.repo!.original(n), despues);
    final mas = fs.fold(0, (s, x) => s + x.anadidas.length);
    final menos = fs.fold(0, (s, x) => s + x.quitadas.length);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
          border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(children: [
            IconoLili(
                nuevo
                    ? Icons.note_add_outlined
                    : Icons.insert_drive_file_outlined,
                size: 18,
                color: AppColors.teal),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: () => abrir(n),
                child: Text(n,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
            Text(nuevo ? 'nuevo · +$mas' : '+$mas −$menos',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            IconButton(
                tooltip: nuevo
                    ? 'Quitar archivo nuevo'
                    : 'Descartar cambios del archivo',
                visualDensity: VisualDensity.compact,
                onPressed: e.bloqueado ? null : () => e.restaurar(n),
                icon: const IconoLili(Icons.undo, size: 18)),
          ]),
        ),
        for (var i = 0; i < fs.length; i++)
          _fragmento(n, despues, fs[i], i, unico: nuevo),
      ]),
    );
  }

  Widget _fragmento(String n, String despues, Fragmento f, int i,
      {required bool unico}) {
    final l = Parche.lineas(despues);
    final desde = f.inicioDespues, hasta = desde + f.anadidas.length;
    final tope = f.anadidas.length > 400 ? 400 : f.anadidas.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!unico)
        Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => abrir(n, desde + 1),
                child: Text('Línea ${desde + 1}',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ),
            ),
            TextButton(
                onPressed: estudio.bloqueado
                    ? null
                    : () => estudio.rechazarFragmento(n, i),
                child: const Text('Rechazar', style: TextStyle(fontSize: 12))),
          ]),
        ),
      LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: box.maxWidth),
                child: IntrinsicWidth(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!unico)
                          for (var k = desde - 6; k < desde; k++)
                            if (k >= 0 && k < l.length)
                              _linea(' ', l[k], k + 1),
                        for (final (j, x) in f.quitadas.indexed)
                          _linea('−', x, f.inicioAntes + j + 1),
                        for (final (j, x) in f.anadidas.take(tope).indexed)
                          _linea('+', x, desde + j + 1),
                        if (tope < f.anadidas.length)
                          _linea(' ',
                              '… ${f.anadidas.length - tope} líneas más: ábrelo en el editor'),
                        if (!unico)
                          for (var k = hasta; k < hasta + 6; k++)
                            if (k < l.length) _linea(' ', l[k], k + 1),
                      ]),
                ),
              ))),
    ]);
  }

  static Widget _linea(String signo, String t, [int? numero]) => Container(
        decoration: BoxDecoration(
            color: switch (signo) {
          '+' => AppColors.fondoAnadido,
          '−' => AppColors.fondoQuitado,
          _ => null,
        }),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Row(children: [
          SizedBox(
              width: 38,
              child: Text(numero?.toString() ?? '',
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 13,
                      color: AppColors.muted))),
          Text('$signo ${t.isEmpty ? ' ' : t}',
              softWrap: false,
              style: const TextStyle(
                  fontFamily: 'JetBrainsMono', fontSize: 14, height: 1.6))
        ]),
      );
}
