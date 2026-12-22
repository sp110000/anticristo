import 'repository.dart';

bool get supported => false;
Future<LocalRepo> open(String root) =>
    throw UnsupportedError('Requiere Linux de escritorio');
