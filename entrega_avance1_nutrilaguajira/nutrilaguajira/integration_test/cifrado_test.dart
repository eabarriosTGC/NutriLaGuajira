import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/base_protegida.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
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
  testWidgets('Migra la cola v16, conserva el borrador y verifica el paquete', (
    _,
  ) async {
    final dir = await Directory(await getDatabasesPath()).createTemp('cola');
    final ruta = '${dir.path}/prueba.db';
    final db = DbNutriLaGuajira.instance;
    addTearDown(() async {
      await db.cerrar();
      await dir.delete(recursive: true);
    });
    db.configurarParaPruebas(ruta: ruta, omitirSemilla: true);
    final repo = Repositorio(db: db, autorActual: 'ana');
    final id = await repo.insertarNino(
      Nino(
        nombres: 'FICTICIO_URIBIA',
        apellidos: 'Ensayo',
        documento: 'demo',
        fechaNacimiento: DateTime(2025),
        sexo: 'F',
        tutor: 'Demo',
        comunidad: 'Prueba',
      ),
    );
    await repo.detectar(
      uid: 'ana',
      nino: id,
      borrador: 'sin guardar',
      motivo: 'Edema bilateral',
      ahora: DateTime.now(),
    );
    final base = await db.bd;
    for (final columna in [
      'regla',
      'nivel',
      'institucion',
      'territorio',
      'destino',
      'notificar',
      'remitir',
      'atender',
      'revision_pendiente',
      'fuera_tabla',
    ]) {
      await base.execute('ALTER TABLE gestiones DROP COLUMN $columna');
    }
    await base.setVersion(16);
    await db.cerrar();
    db.configurarParaPruebas(ruta: ruta, cifrarEnsayo: true);
    final migrada = await db.bd;
    expect(await migrada.getVersion(), 17);
    expect(await migrada.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    final g = (await repo.gestiones('ana')).single;
    expect(g.evaluacion, isNull);
    expect(g.activa, isTrue);
    expect(g.nombre, 'FICTICIO_URIBIA');
    await repo.actuar(g, 'Intento de contacto', 'Prueba sin envío');
    await db.cerrar();
    final texto = latin1.decode(await File(ruta).readAsBytes());
    expect(texto.contains('FICTICIO_URIBIA'), isFalse);
    expect(texto.contains('SQLite format 3'), isFalse);
    expect(await repo.eventosGestion(g), hasLength(2));
    final copia = await repo.resguardar('ana');
    final datos = await repo.consultarResguardo(
      'ana',
      copia.archivo,
      copia.clave,
    );
    expect(datos['gestiones'].single['id'], g.id);
    expect(datos['eventos'], hasLength(2));
  });
}
