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
import '../../services/code/cambios.dart';
import '../../services/code/colores_codigo.dart';
import '../../services/code/estudio.dart';
import '../../services/code/memory_repo.dart';
import '../../services/code/parche.dart';
import '../code_block.dart';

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
    final rutas = repo.cambios;
    return Container(
        margin: const EdgeInsets.fromLTRB(12, 18, 8, 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.line)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              for (final c in e.conflictos.entries) _conflicto(c.key),
              if (rutas.isEmpty && e.conflictos.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                      'Sin cambios. Lo que edites tú o el agente aparece aquí antes '
                      'de tocar tu proyecto.',
                      style: TextStyle(color: AppColors.textMuted)),
                ),
              for (final c in rutas) _archivo(c),
            ]),
          ),
          if (rutas.isNotEmpty && (!e.verificado || e.ocupado)) _estado(e),
          const Divider(height: 1),
          Container(
              color: AppColors.surface2,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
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
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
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
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12)),
                          onPressed: e.bloqueado || rutas.isEmpty
                              ? null
                              : () async {
                                  final ok = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                              title: const Text(
                                                  '¿Descartar todos los cambios?'),
                                              content: const Text(
                                                  'Se restaurará la versión original de los archivos modificados o borrados y se quitarán los nuevos.'),
                                              actions: [
                                                TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx),
                                                    child:
                                                        const Text('Cancelar')),
                                                FilledButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            ctx, true),
                                                    child:
                                                        const Text('Descartar'))
                                              ]));
                                  if (ok == true &&
                                      context.mounted &&
                                      !e.bloqueado &&
                                      identical(repo, e.repo)) {
                                    for (final c in rutas) {
                                      e.restaurar(c.ruta);
                                    }
                                  }
                                },
                          child: const Text('Descartar')),
                      FilledButton(
                          style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12)),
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
                                              title: const Text(
                                                  'Guardar una copia'),
                                              content: const Text(
                                                  'Se descargará el proyecto con los cambios en un ZIP. El original se conserva.'),
                                              actions: [
                                                TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx),
                                                    child:
                                                        const Text('Cancelar')),
                                                FilledButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            ctx, true),
                                                    child: const Text(
                                                        'Descargar ZIP'))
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
        ]));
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
                            : 'Sin pruebas ejecutables en este dispositivo'
                      );
    return Container(
      margin: const EdgeInsets.all(6),
      padding: const EdgeInsets.all(8),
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

  Widget _archivo(Cambio c) {
    final e = estudio, n = c.ruta;
    final nuevo = c.tipo == TipoCambio.nuevo,
        borrado = c.tipo == TipoCambio.borrado;
    final despues = c.despues ?? '';
    final fs = borrado
        ? const <Fragmento>[]
        : Parche.fragmentos(c.antes ?? '', despues);
    final movidos = Parche.movidos(c.antes ?? '', despues, fs);
    final lengua = ColoresCodigo.deRuta(n);
    final viejo = ColoresCodigo.porLineas(fs.isEmpty ? '' : c.antes ?? '', lengua);
    final ahora = ColoresCodigo.porLineas(fs.isEmpty ? '' : despues, lengua);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: AppColors.surface2,
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(children: [
            IconoLili(
                borrado
                    ? Icons.delete_outline
                    : nuevo
                    ? Icons.note_add_outlined
                    : Icons.insert_drive_file_outlined,
                size: 18,
                color: AppColors.teal),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: borrado ? null : () => abrir(n),
                child: Text(n,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w400, fontSize: 15)),
              ),
            ),
            if (borrado)
              Text('se borrará al guardar',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            PopupMenuButton<int>(
                tooltip: 'Acciones de archivo',
                icon: const IconoLili(Icons.expand_more, size: 20),
                onSelected: (v) {
                  if (v == 0) {
                    abrir(n);
                  } else if (!e.bloqueado) {
                    e.restaurar(n);
                  }
                },
                itemBuilder: (_) => [
                      if (!borrado)
                        const PopupMenuItem(
                            value: 0, child: Text('Abrir en el editor')),
                      PopupMenuItem(
                          value: 1,
                          enabled: !e.bloqueado,
                          child: Text(borrado
                              ? 'Recuperar el archivo'
                              : nuevo
                              ? 'Quitar archivo nuevo'
                              : 'Descartar cambios del archivo'))
                    ]),
          ]),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < fs.length; i++)
          _fragmento(n, despues, fs[i], i, viejo: viejo, ahora: ahora, unico: nuevo, varios: fs.length > 1, movido: movidos[i]),
      ]),
    );
  }

  Widget _fragmento(String n, String despues, Fragmento f, int i,
      {required bool unico, required bool varios, String? movido,
      required List<List<TramoCodigo>> viejo, required List<List<TramoCodigo>> ahora}) {
    final l = Parche.lineas(despues);
    // Una línea que no cuadra con su texto se queda sin color, nunca mal cortada.
    List<TramoCodigo>? color(List<List<TramoCodigo>> t, int k, String x) =>
        k < t.length && (t[k].lastOrNull?.fin ?? 0) == x.length ? t[k] : null;
    final desde = f.inicioDespues, hasta = desde + f.anadidas.length;
    final tope = f.anadidas.length > 400 ? 400 : f.anadidas.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!unico && (varios || movido != null))
        Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => abrir(n, desde + 1),
                child: Text('Línea ${desde + 1}${movido == null ? '' : ' · $movido'}',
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
                          for (var k = desde - (varios ? 3 : 16);
                              k < desde;
                              k++)
                            if (k >= 0 && k < l.length)
                              _linea(' ', l[k], k + 1, color(ahora, k, l[k])),
                        for (final (j, x) in f.quitadas.indexed)
                          _linea('−', x, f.inicioAntes + j + 1, color(viejo, f.inicioAntes + j, x)),
                        for (final (j, x) in f.anadidas.take(tope).indexed)
                          _linea('+', x, desde + j + 1, color(ahora, desde + j, x)),
                        if (tope < f.anadidas.length)
                          _linea(' ',
                              '… ${f.anadidas.length - tope} líneas más: ábrelo en el editor'),
                        if (!unico)
                          for (var k = hasta;
                              k < hasta + (varios ? 3 : 16);
                              k++)
                            if (k < l.length) _linea(' ', l[k], k + 1, color(ahora, k, l[k])),
                      ]),
                ),
              ))),
    ]);
  }

  static Widget _linea(String signo, String t,
          [int? numero, List<TramoCodigo>? tramos]) => Container(
        decoration: BoxDecoration(
            color: switch (signo) {
          '+' => AppColors.fondoAnadido,
          '−' => AppColors.fondoQuitado,
          _ => null,
        }),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: Row(children: [
          SizedBox(
              width: 38,
              child: Text(numero?.toString() ?? '',
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 13,
                      color: AppColors.muted))),
          SizedBox(
              width: 22,
              child: Text(signo,
                  style: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontSize: 15))),
          Text.rich(
              t.isEmpty || tramos == null
                  ? TextSpan(text: t.isEmpty ? ' ' : t)
                  : TextSpan(children: pintaCodigo(t, tramos)),
              softWrap: false,
              style: TextStyle(
                  color: signo == '−' ? AppColors.muted : AppColors.text,
                  fontFamily: 'JetBrainsMono',
                  fontSize: 14,
                  height: 1.6))
        ]),
      );
}
