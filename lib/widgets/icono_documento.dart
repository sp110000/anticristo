// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/icono_documento.dart

import 'package:flutter/material.dart';

import '../services/documentos/formatos.dart';

IconData iconoDocumento(String nombre) => switch (Formatos.extension(nombre)) {
      'pdf' => Icons.picture_as_pdf_rounded,
      'xlsx' || 'xlsm' || 'ods' || 'csv' || 'tsv' => Icons.table_chart_rounded,
      'pptx' || 'odp' => Icons.slideshow_rounded,
      'epub' => Icons.menu_book_rounded,
      'eml' => Icons.mail_outline_rounded,
      'html' || 'htm' => Icons.language_rounded,
      final e when Formatos.imagen.contains(e) => Icons.image_outlined,
      '' => Icons.folder_open_rounded,
      _ => Icons.description_outlined,
    };
