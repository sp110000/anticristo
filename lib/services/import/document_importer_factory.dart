// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/import/document_importer_factory.dart
//
// Selección del importador de documentos por plataforma (imports condicionales):
// nativo o web. Provee
// `createDocumentImporter()`.
export 'document_importer_io.dart'
    if (dart.library.js_interop) 'document_importer_web.dart';
