// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/aplicar_cambios_screen.dart
//
// Muestra las diferencias entre un fichero del proyecto y lo que propone el
// modelo, y solo lo escribe si el usuario pulsa «Aplicar». Antes de escribir
// se guarda una copia `.vierordt.bak` del original.

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';

import '../app_colors.dart';
import '../services/code/ficheros_proyecto.dart';
import '../services/code/line_diff.dart';
import '../services/code/proyectos.dart';

class AplicarCambiosScreen extends StatefulWidget {
  const AplicarCambiosScreen({
    super.key,
    required this.proyecto,
    required this.ruta,
    required this.propuesta,
  });

  final Proyecto proyecto;
  final String ruta;
  final String propuesta;

  /// Busca el proyecto que contiene [ruta] (o pide elegir) y abre la pantalla.
  static Future<void> abrir(
      BuildContext context, String ruta, String propuesta) async {
    final lista = await Proyectos.instance.lista();
    if (!context.mounted) return;
    if (lista.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Importa antes la carpeta del proyecto '
              '(Documentos → Añadir → Carpeta de un proyecto).')));
      return;
    }
    // El que ya contiene el fichero; si ninguno, el usuario elige.
    Proyecto? elegido;
    for (final p in lista) {
      if (await existeFicheroProyecto(p.raiz, ruta)) {
        elegido = p;
        break;
      }
    }
    if (!context.mounted) return;
    elegido ??= lista.length == 1
        ? lista.single
        : await showDialog<Proyecto>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: Text('¿En qué proyecto va $ruta?'),
              children: [
                for (final p in lista)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, p),
                    child: Text('${p.nombre}\n${p.raiz}'),
                  ),
              ],
            ),
          );
    if (elegido == null || !context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AplicarCambiosScreen(
            proyecto: elegido!, ruta: ruta, propuesta: propuesta),
      ),
    );
  }

  @override
  State<AplicarCambiosScreen> createState() => _AplicarCambiosScreenState();
}

class _AplicarCambiosScreenState extends State<AplicarCambiosScreen> {
  List<DiffLine>? _diff;
  bool _nuevo = false;
  String? _error;
  bool _escribiendo = false;

  @override
  void initState() {
    super.initState();
    _calcular();
  }

  Future<void> _calcular() async {
    try {
      final actual =
          await leerFicheroProyecto(widget.proyecto.raiz, widget.ruta);
      setState(() {
        _nuevo = actual == null;
        _diff = LineDiff.calcular(actual ?? '', widget.propuesta);
      });
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  Future<void> _aplicar() async {
    setState(() => _escribiendo = true);
    try {
      await escribirFicheroProyecto(
          widget.proyecto.raiz, widget.ruta, widget.propuesta);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_nuevo
              ? '${widget.ruta} creado'
              : '${widget.ruta} actualizado (copia en .vierordt.bak)')));
      Navigator.pop(context);
    } catch (e) {
      setState(() {
        _escribiendo = false;
        _error = 'No se pudo escribir: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _diff;
    final (mas, menos) = d == null ? (0, 0) : LineDiff.resumen(d);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(centerTitle: true, title: const Entrada(child: Text('Aplicar cambios'))),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(widget.ruta, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700))),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${widget.proyecto.nombre} · ${widget.proyecto.raiz}\n'
              '${_nuevo ? 'Fichero NUEVO' : 'Cambios'}: +$mas −$menos. '
              'Revisa antes de aplicar: el modelo puede equivocarse.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(_error!,
                  style: TextStyle(color: AppColors.danger)),
            ),
          Expanded(
            child: d == null
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: d.length,
                    itemBuilder: (_, i) {
                      final l = d[i];
                      final (fondo, signo) = switch (l.op) {
                        DiffOp.anadida => (AppColors.fondoAnadido, '+'),
                        DiffOp.quitada => (AppColors.fondoQuitado, '−'),
                        DiffOp.igual => (Colors.transparent, ' '),
                      };
                      return Container(
                        color: fondo,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('$signo ${l.texto}',
                            style: const TextStyle(
                                fontFamily: 'JetBrainsMono', fontSize: 13, height: 1.55)),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(alignment: WrapAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed:
                        d == null || _escribiendo || (mas == 0 && menos == 0)
                            ? null
                            : _aplicar,
                    child: Text(_nuevo ? 'Crear fichero' : 'Aplicar cambios'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ))),
    );
  }
}
