// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/panel_cambios.dart
//
// Revisión: diferencias por fragmento, conflictos con el disco y salida del
// trabajo (guardar en el proyecto, ZIP o parche).

import 'package:flutter/material.dart';

import '../../app_colors.dart';
import '../../services/code/cambios.dart';
import '../../services/code/estudio.dart';
import '../../services/code/memory_repo.dart';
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
    final rutas = repo.cambios;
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
          if (rutas.isNotEmpty) ...[
            Text(rutas.length == 1 ? '1 archivo cambiado' : '${rutas.length} archivos cambiados',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _estado(e),
          ],
          for (final n in rutas) _archivo(n),
        ]),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.end, children: [
          OutlinedButton(
              onPressed: e.bloqueado ? null : () => alExportar(false),
              child: const Text('Descargar ZIP')),
          OutlinedButton(
              onPressed:
                  e.bloqueado || rutas.isEmpty ? null : () => alExportar(true),
              child: const Text('Parche Git')),
          if (e.enDisco)
            FilledButton(
                onPressed: e.bloqueado || rutas.isEmpty ? null : alGuardar,
                child: const Text('Aceptar y guardar')),
        ]),
      ),
    ]);
  }

  Widget _estado(Estudio e) {
    final prueba = e.ultimaPrueba;
    final (icono, color, texto) = e.ocupado
        ? (Icons.timelapse, AppColors.warning, 'Tarea en curso…')
        : e.verificado
        ? (Icons.check_circle, AppColors.success,
            e.evidencia.isEmpty ? 'Las pruebas pasan' : 'Encargo verificado con pruebas')
        : prueba != null && !prueba.passed
            ? (Icons.error, AppColors.danger, 'Las pruebas fallan')
            : e.duda
                ? (Icons.help_outline, AppColors.warning, 'Las pruebas pasan, pero falta comprobar el encargo')
                : (Icons.help_outline, AppColors.warning, e.repo?.canTest ?? false
                    ? 'Sin verificar: ejecuta las pruebas'
                    : 'Sin verificar: este proyecto no tiene pruebas que se puedan ejecutar aquí');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icono, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            for (final t in e.evidencia)
              Text(t, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
          Text('$n cambió en disco', style: const TextStyle(fontWeight: FontWeight.w600)),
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
    final nuevo = c.tipo == TipoCambio.nuevo, borrado = c.tipo == TipoCambio.borrado;
    final despues = c.despues ?? '';
    final fs = borrado ? const <Fragmento>[] : Parche.fragmentos(c.antes ?? '', despues);
    final movidos = Parche.movidos(c.antes ?? '', despues, fs);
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
            Icon(borrado ? Icons.delete_outline : nuevo ? Icons.note_add_outlined : Icons.insert_drive_file_outlined, size: 18, color: AppColors.teal),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: borrado ? null : () => abrir(n),
                child: Text(n,
                    overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
            Text(borrado ? 'se borrará al guardar' : nuevo ? 'nuevo · +$mas' : '+$mas −$menos',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            IconButton(
                tooltip: borrado ? 'Recuperar el archivo' : nuevo ? 'Quitar archivo nuevo' : 'Descartar cambios del archivo',
                visualDensity: VisualDensity.compact,
                onPressed: e.bloqueado ? null : () => e.restaurar(n),
                icon: const Icon(Icons.undo, size: 18)),
          ]),
        ),
        for (var i = 0; i < fs.length; i++)
          _fragmento(n, despues, fs[i], i, unico: nuevo, movido: movidos[i]),
      ]),
    );
  }

  Widget _fragmento(String n, String despues, Fragmento f, int i,
      {required bool unico, String? movido}) {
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
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: IntrinsicWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!unico)
              for (var k = desde - 2; k < desde; k++)
                if (k >= 0 && k < l.length) _linea(' ', l[k]),
            for (final x in f.quitadas) _linea('−', x),
            for (final x in f.anadidas.take(tope)) _linea('+', x),
            if (tope < f.anadidas.length)
              _linea(' ', '… ${f.anadidas.length - tope} líneas más: ábrelo en el editor'),
            if (!unico)
              for (var k = hasta; k < hasta + 2; k++)
                if (k < l.length) _linea(' ', l[k]),
          ]),
        ),
      ),
    ]);
  }

  static Widget _linea(String signo, String t) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), color: switch (signo) {
          '+' => AppColors.fondoAnadido,
          '−' => AppColors.fondoQuitado,
          _ => null,
        }),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Text('$signo ${t.isEmpty ? ' ' : t}',
            softWrap: false,
            style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontSize: 13, height: 1.6)),
      );
}
