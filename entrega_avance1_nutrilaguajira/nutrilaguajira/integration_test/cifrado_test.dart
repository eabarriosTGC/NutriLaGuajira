import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/base_protegida.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Convierte SQLite, comprueba cabecera y reabre tras cerrar', (
    _,
  ) async {
    final dir = await Directory(await getDatabasesPath()).createTemp('ensayo');
    final path = '${dir.path}/ficticia.db';
    final normal = await openDatabase(
      path,
      version: 16,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE demo (id INTEGER PRIMARY KEY,nota TEXT)',
        );
        await db.insert('demo', {'nota': 'FICTICIA_URIBIA_123456'});
      },
    );
    await normal.close();
    final opciones = OpenDatabaseOptions(
      version: 17,
      onUpgrade: (db, antes, despues) async {
        expect(antes, 16);
        await db.execute('ALTER TABLE demo ADD COLUMN nuevo INTEGER');
      },
    );
    for (var i = 0; i < 2; i++) {
      final db = await BaseProtegida.abrir(
        path,
        opciones,
        diagnosticoFicticio: true,
      );
      expect(await db.getVersion(), 17);
      expect((await db.query('demo')).single['nota'], 'FICTICIA_URIBIA_123456');
      await db.close();
      final texto = latin1.decode(await File(path).readAsBytes());
      expect(texto.startsWith('SQLite format 3'), isFalse);
      expect(texto.contains('FICTICIA_URIBIA_123456'), isFalse);
    }
    await dir.delete(recursive: true);
  });
}
