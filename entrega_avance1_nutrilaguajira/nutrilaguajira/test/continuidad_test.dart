import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ensayo_continuidad.dart';

void main() {
  if (const bool.fromEnvironment('ENSAYO_CONTINUIDAD')) {
    test('Transferencia, conflicto, firma y revocación sin red', () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('continuidad');
      try {
        await ensayoContinuidad(dir);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  }
}
