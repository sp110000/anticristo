// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/sin_conexion_screen.dart
//
// «Preparar para trabajar sin internet»: comprueba, no promete.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../services/biblioteca/ficha_modelo.dart';
import '../services/code/estudio.dart';
import '../services/code/js_local.dart';
import '../services/code/preparacion.dart';
import '../services/code/preparacion_tipos.dart';
import '../services/engine/motor_info.dart';
import '../services/model_manager.dart';
import 'mis_modelos_screen.dart';

class SinConexionScreen extends StatefulWidget {
  final Estudio estudio;
  const SinConexionScreen({super.key, required this.estudio});

  @override
  State<SinConexionScreen> createState() => _SinConexionScreenState();
}

class _SinConexionScreenState extends State<SinConexionScreen> {
  List<PuntoPreparacion>? _puntos;

  @override
  void initState() {
    super.initState();
    _comprobar();
  }

  Future<void> _comprobar() async {
    setState(() => _puntos = null);
    final e = widget.estudio;
    final m = ModelManager.instance;
    await m.refrescarBiblioteca();
    final f = m.fichaActiva;
    final repo = e.repo;
    final guarda = await e.almacen.escribir('comprobacion', '{}');
    await e.almacen.escribir('comprobacion', null);
    final puntos = [
      if (f == null)
        const PuntoPreparacion('Modelo', EstadoPunto.falta,
            'No hay ningún GGUF. Descárgalo o impórtalo antes de desconectarte.')
      else
        PuntoPreparacion(
            'Modelo',
            f.nivel.index >= NivelModelo.genera.index
                ? EstadoPunto.listo
                : EstadoPunto.aviso,
            f.nivel == NivelModelo.resuelve
                ? '${f.nombre} está en el dispositivo y ya ha resuelto una tarea.'
                : f.nivel == NivelModelo.genera
                    ? '${f.nombre} está en el dispositivo y genera texto. Aún no ha completado una tarea con pruebas.'
                    : '${f.nombre} está en el dispositivo, pero aún no ha generado texto. Pulsa «Comprobar» en Mis modelos.'),
      PuntoPreparacion(
          'Motor',
          motorDescripcion().contains('no disponible')
              ? EstadoPunto.falta
              : EstadoPunto.listo,
          motorDescripcion()),
      PuntoPreparacion(
          'Pruebas de JavaScript',
          JsLocal.disponible ? EstadoPunto.listo : EstadoPunto.falta,
          JsLocal.disponible
              ? 'QuickJS ${JsLocal.version} incluido en la app.'
              : 'Este sistema no incluye el motor de JavaScript.'),
      if (repo == null)
        const PuntoPreparacion('Proyecto', EstadoPunto.aviso,
            'No hay ningún proyecto abierto. Ábrelo ahora y quedará guardado para después.')
      else
        PuntoPreparacion(
            'Proyecto',
            repo.puedeProbar ? EstadoPunto.listo : EstadoPunto.aviso,
            repo.canTest
                ? '${repo.nombre}: ${repo.files.names.length} archivos y pruebas con ${repo.suite}.'
                : repo.puedeProbar
                    ? '${repo.nombre}: se puede probar, pero todavía no tiene pruebas.'
                    : '${repo.nombre}: se puede editar y exportar. Sus pruebas no se pueden ejecutar aquí.'),
      PuntoPreparacion(
          'Guardado del trabajo',
          guarda ? EstadoPunto.listo : EstadoPunto.falta,
          guarda
              ? 'La sesión se guarda sola y se recupera al volver a abrir la app.'
              : 'No se puede escribir en el almacenamiento de la app: exporta antes de cerrar.'),
      ...await comprobarEquipo(e.raiz),
    ];
    if (mounted) setState(() => _puntos = puntos);
  }

  @override
  Widget build(BuildContext context) {
    final p = _puntos;
    final faltan = p?.where((x) => x.estado == EstadoPunto.falta).length ?? 0;
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Trabajar sin internet')),
      body: p == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, box) => ListView(
              padding: EdgeInsets.symmetric(
                  vertical: 16, horizontal: math.max(16, (box.maxWidth - 760) / 2)),
              children: [
              Text(
                  faltan == 0
                      ? 'Puedes desconectarte.'
                      : 'Falta${faltan == 1 ? '' : 'n'} $faltan cosa${faltan == 1 ? '' : 's'} antes de desconectarte.',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              for (final x in p)
                ListTile(
                shape: Border(bottom: BorderSide(color: AppColors.line)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  leading: Icon(
                      switch (x.estado) {
                        EstadoPunto.listo => Icons.check_circle,
                        EstadoPunto.aviso => Icons.info_outline,
                        EstadoPunto.falta => Icons.cancel,
                      },
                      color: switch (x.estado) {
                        EstadoPunto.listo => AppColors.success,
                        EstadoPunto.aviso => AppColors.warning,
                        EstadoPunto.falta => AppColors.danger,
                      }),
                  title: Text(x.titulo),
                  subtitle: Text(x.detalle),
                ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                FilledButton(
                    onPressed: _comprobar, child: const Text('Volver a comprobar')),
                OutlinedButton(
                    onPressed: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => const MisModelosScreen()));
                      _comprobar();
                    },
                    child: const Text('Mis modelos')),
              ]),
            ])),
    );
  }
}
