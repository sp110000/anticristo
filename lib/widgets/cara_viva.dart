// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/cara_viva.dart
// El logo reaccionando a lo que pasa: escucha [cambios], pregunta el [estado]
// y, cuando termina un trabajo, sonríe un momento antes de volver a esperar.
import 'dart:async';

import 'package:flutter/material.dart';

import 'logo_intelligence.dart';

class CaraViva extends StatefulWidget {
  const CaraViva(
      {super.key,
      required this.cambios,
      required this.estado,
      this.salioBien = _si,
      this.escritura,
      this.codigo = false,
      this.size = 36});

  final Listenable cambios;
  final EstadoCara Function() estado;

  /// Se pregunta al terminar: si algo falló, no sonríe.
  final bool Function() salioBien;
  final double size;
  final TextEditingController? escritura;
  final bool codigo;

  static bool _si() => true;

  @override
  State<CaraViva> createState() => _CaraVivaState();
}

class _CaraVivaState extends State<CaraViva> {
  late EstadoCara _estado = widget.estado();
  Timer? _sonrisa;

  static bool _trabaja(EstadoCara e) =>
      e == EstadoCara.pensando || e == EstadoCara.respondiendo;

  @override
  void initState() {
    super.initState();
    widget.cambios.addListener(_mirar);
  }

  @override
  void didUpdateWidget(CaraViva old) {
    super.didUpdateWidget(old);
    old.cambios.removeListener(_mirar);
    widget.cambios.addListener(_mirar);
  }

  @override
  void dispose() {
    _sonrisa?.cancel();
    widget.cambios.removeListener(_mirar);
    super.dispose();
  }

  void _mirar() {
    if (!mounted) return;
    var nuevo = widget.estado();
    if (nuevo == EstadoCara.espera) {
      if (_sonrisa?.isActive ?? false) return;
      if (_trabaja(_estado) && widget.salioBien()) {
        nuevo = EstadoCara.contenta;
        _sonrisa = Timer(const Duration(milliseconds: 2500), () {
          if (mounted) setState(() => _estado = widget.estado());
        });
      }
    } else {
      _sonrisa?.cancel();
    }
    if (nuevo != _estado) setState(() => _estado = nuevo);
  }

  @override
  Widget build(BuildContext context) =>
      LogoIntelligence(size: widget.size, estado: _estado, codigo: widget.codigo, escritura: widget.escritura);
}
