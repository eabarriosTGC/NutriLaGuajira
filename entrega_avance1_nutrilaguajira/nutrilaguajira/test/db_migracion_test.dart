import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/alerta_pendiente.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/curva_referencia.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/referencia_edad.dart';
import 'package:nutrilaguajira/data/models/referencia_who.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/referencias_edad_loader.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Verifica las migraciones: v2 -> actual (crea alertas y columnas nuevas),
/// v3 -> v4 (añade z_talla_edad/z_peso_edad y la tabla por edad), v5 -> v6
/// (crea las curvas de referencia) y v6 -> v7 (reemplaza las tablas DEMO por
/// las oficiales de la OMS).
void main() {
  late Directory temporal;
  late List<ReferenciaWho> referenciasPt;
  late List<ReferenciaEdad> referenciasEdad;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    referenciasPt = ReferenciasLoader.desdeCsv(
      File('assets/who_referencia_pt.csv').readAsStringSync(),
    );
    final csv = File('assets/who_referencia_edad.csv').readAsStringSync();
    referenciasEdad = ReferenciasEdadLoader.desdeCsv(csv);
  });

  setUp(() async {
    temporal = await Directory.systemTemp.createTemp('migracion_test_');
  });

  tearDown(() async {
    await DbNutriLaGuajira.instance.cerrar();
    if (temporal.existsSync()) {
      await temporal.delete(recursive: true);
    }
  });

  test(
    'migra v2 -> v3 conservando datos y creando alertas_pendientes',
    () async {
      final ruta = '${temporal.path}/nutrilaguajira.db';

      // 1) Base v2 con un infante y una evaluación.
      final dbV2 = await databaseFactory.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE ninos (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nombres TEXT NOT NULL,
              apellidos TEXT NOT NULL,
              documento TEXT NOT NULL UNIQUE,
              fecha_nacimiento TEXT NOT NULL,
              sexo TEXT NOT NULL,
              tutor TEXT NOT NULL,
              comunidad TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE evaluaciones (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nino_id INTEGER NOT NULL,
              fecha TEXT NOT NULL,
              edad_meses INTEGER NOT NULL,
              peso_kg REAL NOT NULL,
              talla_cm REAL NOT NULL,
              muac_cm REAL NOT NULL,
              edema INTEGER NOT NULL DEFAULT 0,
              z_peso_talla REAL NOT NULL,
              clasificacion TEXT NOT NULL,
              color TEXT NOT NULL,
              observacion TEXT NOT NULL DEFAULT '',
              sincronizado INTEGER NOT NULL DEFAULT 0,
              lat REAL,
              lng REAL,
              FOREIGN KEY (nino_id) REFERENCES ninos (id) ON DELETE CASCADE
            )
          ''');

            final idNino = await db.insert('ninos', {
              'nombres': 'Andrés David',
              'apellidos': 'Jusayú González',
              'documento': 'MIG-1',
              'fecha_nacimiento': DateTime(2024, 9, 15).toIso8601String(),
              'sexo': 'M',
              'tutor': 'Tutor de Prueba',
              'comunidad': 'Ranchería Bahía Honda',
              'created_at': DateTime(2026, 1, 1).toIso8601String(),
            });
            await db.insert('evaluaciones', {
              'nino_id': idNino,
              'fecha': DateTime(2026, 11, 17, 19).toIso8601String(),
              'edad_meses': 26,
              'peso_kg': 8.8,
              'talla_cm': 85.0,
              'muac_cm': 12.0,
              'edema': 0,
              'z_peso_talla': -2.27,
              'clasificacion': 'ROJO',
              'color': 'rojo',
              'observacion': 'pre-migración',
              'sincronizado': 0,
              'lat': 11.24712,
              'lng': -72.98765,
            });
          },
        ),
      );
      await dbV2.close();

      // 2) Abrir con la versión actual: dispara onUpgrade (v2 -> v4).
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: ruta,
        referencias: referenciasPt,
        referenciasEdad: referenciasEdad,
        omitirSemilla: true,
      );
      final repo = Repositorio();

      // Datos existentes intactos.
      expect(await repo.contarNinos(), 1);
      final historial = await repo.historial();
      expect(historial, hasLength(1));
      expect(historial.single.observacion, 'pre-migración');
      expect(historial.single.lat, closeTo(11.24712, 1e-9));

      // Tabla nueva vacía.
      expect(await repo.listarAlertas(), isEmpty);

      // Una captura nueva sí es posible con una ficha con autor verificable.
      repo.establecerAutor('uid-prueba');
      final idNinoNuevo = await repo.insertarNino(
        Nino(
          nombres: 'Infante',
          apellidos: 'Post-migración',
          documento: 'POST-MIG-1',
          fechaNacimiento: DateTime(2024, 9, 15),
          sexo: 'M',
          tutor: 'Tutor de Prueba',
          comunidad: 'Ranchería Bahía Honda',
        ),
      );
      final idEvaluacionNueva = await repo.insertarEvaluacion(
        Evaluacion(
          ninoId: idNinoNuevo,
          fecha: DateTime(2026, 11, 17, 20),
          edadMeses: 26,
          pesoKg: 8.8,
          tallaCm: 85,
          muacCm: 12,
          edema: false,
          zPesoTalla: -2.27,
          clasificacion: 'ROJO',
          color: 'rojo',
          observacion: 'evaluación post-migración',
        ),
      );
      final id = await repo.insertarAlerta(
        AlertaPendiente(
          idInfante: idNinoNuevo,
          idEvaluacion: idEvaluacionNueva,
          severidad: 'ROJO',
          fechaCreacion: DateTime(2026, 11, 17, 20),
          mensaje: 'alerta de prueba',
        ),
      );
      expect(id, greaterThan(0));
      expect(await repo.listarAlertas(), hasLength(1));
    },
  );

  test(
    'migra v3 -> v4 añadiendo z_talla_edad/z_peso_edad y la tabla por edad',
    () async {
      final ruta = '${temporal.path}/nutrilaguajira_v3.db';

      // 1) Base v3: solo ninos + evaluaciones (sin las columnas nuevas).
      final dbV3 = await databaseFactory.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE ninos (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nombres TEXT NOT NULL,
              apellidos TEXT NOT NULL,
              documento TEXT NOT NULL UNIQUE,
              fecha_nacimiento TEXT NOT NULL,
              sexo TEXT NOT NULL,
              tutor TEXT NOT NULL,
              comunidad TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE evaluaciones (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nino_id INTEGER NOT NULL,
              fecha TEXT NOT NULL,
              edad_meses INTEGER NOT NULL,
              peso_kg REAL NOT NULL,
              talla_cm REAL NOT NULL,
              muac_cm REAL NOT NULL,
              edema INTEGER NOT NULL DEFAULT 0,
              z_peso_talla REAL NOT NULL,
              clasificacion TEXT NOT NULL,
              color TEXT NOT NULL,
              observacion TEXT NOT NULL DEFAULT '',
              sincronizado INTEGER NOT NULL DEFAULT 0,
              lat REAL,
              lng REAL,
              FOREIGN KEY (nino_id) REFERENCES ninos (id) ON DELETE CASCADE
            )
          ''');

            final idNino = await db.insert('ninos', {
              'nombres': 'Andrés David',
              'apellidos': 'Jusayú González',
              'documento': 'MIG-V3',
              'fecha_nacimiento': DateTime(2024, 9, 15).toIso8601String(),
              'sexo': 'M',
              'tutor': 'Tutor de Prueba',
              'comunidad': 'Ranchería Bahía Honda',
              'created_at': DateTime(2026, 1, 1).toIso8601String(),
            });
            await db.insert('evaluaciones', {
              'nino_id': idNino,
              'fecha': DateTime(2026, 11, 17, 19).toIso8601String(),
              'edad_meses': 26,
              'peso_kg': 8.8,
              'talla_cm': 85.0,
              'muac_cm': 12.0,
              'edema': 0,
              'z_peso_talla': -2.27,
              'clasificacion': 'ROJO',
              'color': 'rojo',
              'observacion': 'pre-v4',
              'sincronizado': 0,
              'lat': 11.24712,
              'lng': -72.98765,
            });
          },
        ),
      );
      await dbV3.close();

      // 2) Abrir con v4: añade columnas y crea/puebla la tabla por edad.
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: ruta,
        referencias: referenciasPt,
        referenciasEdad: referenciasEdad,
        omitirSemilla: true,
      );
      final repo = Repositorio();

      expect(await repo.contarNinos(), 1);
      final historial = await repo.historial();
      expect(historial, hasLength(1));
      expect(historial.single.observacion, 'pre-v4');
      // Las filas viejas no se recalculan: quedan en NULL ("N/D").
      expect(historial.single.zTallaEdad, isNull);
      expect(historial.single.zPesoEdad, isNull);
      expect(historial.single.lat, closeTo(11.24712, 1e-9));

      // La tabla por edad existe y se pobló desde el CSV.
      expect(await repo.referenciasEdad(), hasLength(240));

      // Para una captura nueva, la ficha heredada debe revisarse antes y
      // tener una autoría verificable.
      final base = await DbNutriLaGuajira.instance.bd;
      await base.update(
        DbNutriLaGuajira.tablaNinos,
        {'autor_uid': 'uid-prueba'},
        where: 'id = ?',
        whereArgs: [1],
      );
      repo.establecerAutor('uid-prueba');

      // Insertar una evaluación nueva con los índices funciona.
      final nuevoId = await repo.insertarEvaluacion(
        Evaluacion(
          ninoId: 1,
          fecha: DateTime(2026, 11, 21),
          edadMeses: 26,
          pesoKg: 12.0,
          tallaCm: 86.0,
          muacCm: 12.4,
          edema: false,
          zPesoTalla: 0.43,
          zTallaEdad: -1.2,
          zPesoEdad: -0.8,
          clasificacion: 'VERDE',
          color: 'verde',
          observacion: 'post-v4',
        ),
      );
      final nueva = await repo.evaluacionPorId(nuevoId);
      expect(nueva, isNotNull);
      expect(nueva!.zTallaEdad, closeTo(-1.2, 1e-9));
      expect(nueva.zPesoEdad, closeTo(-0.8, 1e-9));
    },
  );

  test('migra v5 -> v7 creando las curvas y las tablas OMS', () async {
    final ruta = '${temporal.path}/nutrilaguajira_v5.db';

    // 1) Base v5: esquema previo (sin la tabla de curvas).
    final dbV5 = await databaseFactory.openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE ninos (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nombres TEXT NOT NULL,
              apellidos TEXT NOT NULL,
              documento TEXT NOT NULL UNIQUE,
              fecha_nacimiento TEXT NOT NULL,
              sexo TEXT NOT NULL,
              tutor TEXT NOT NULL,
              comunidad TEXT NOT NULL,
              created_at TEXT NOT NULL,
              uuid TEXT,
              sincronizado INTEGER NOT NULL DEFAULT 0,
              updated_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE evaluaciones (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              nino_id INTEGER NOT NULL,
              fecha TEXT NOT NULL,
              edad_meses INTEGER NOT NULL,
              peso_kg REAL NOT NULL,
              talla_cm REAL NOT NULL,
              muac_cm REAL NOT NULL,
              edema INTEGER NOT NULL DEFAULT 0,
              z_peso_talla REAL NOT NULL,
              clasificacion TEXT NOT NULL,
              color TEXT NOT NULL,
              observacion TEXT NOT NULL DEFAULT '',
              sincronizado INTEGER NOT NULL DEFAULT 0,
              lat REAL,
              lng REAL,
              z_talla_edad REAL,
              z_peso_edad REAL,
              uuid TEXT,
              updated_at TEXT,
              FOREIGN KEY (nino_id) REFERENCES ninos (id) ON DELETE CASCADE
            )
          ''');

          await db.insert('ninos', {
            'nombres': 'Andrés David',
            'apellidos': 'Jusayú González',
            'documento': 'MIG-V5',
            'fecha_nacimiento': DateTime(2024, 9, 15).toIso8601String(),
            'sexo': 'M',
            'tutor': 'Tutor de Prueba',
            'comunidad': 'Ranchería Bahía Honda',
            'created_at': DateTime(2026, 1, 1).toIso8601String(),
          });
        },
      ),
    );
    await dbV5.close();

    // 2) Abrir con la versión actual: crea las curvas y migra a v7.
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: ruta,
      referencias: referenciasPt,
      referenciasEdad: referenciasEdad,
      omitirSemilla: true,
    );
    final repo = Repositorio();

    // Los datos previos siguen intactos.
    expect(await repo.contarNinos(), 1);

    // La tabla existe (si no existiera, la consulta lanzaría).
    final curvas = await repo.curvasReferencia(indice: 'talla_edad', sexo: 'M');
    expect(curvas, isNotEmpty);

    // Percentiles plausibles y edades estrictamente crecientes.
    for (final curva in curvas) {
      expect(curva.p3, lessThan(curva.p50));
      expect(curva.p50, lessThan(curva.p97));
    }
    final edades = curvas.map((curva) => curva.edadMeses).toList();
    for (var i = 1; i < edades.length; i++) {
      expect(edades[i], greaterThan(edades[i - 1]));
    }
    expect(edades.first, 0);
    expect(edades.last, 60);

    // También hay curvas de peso/edad y de ambos sexos.
    expect(
      await repo.curvasReferencia(indice: 'peso_edad', sexo: 'F'),
      isNotEmpty,
    );
  });

  test('una base nueva (onCreate) también trae las curvas oficiales', () async {
    final ruta = '${temporal.path}/nutrilaguajira_nueva.db';

    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: ruta,
      referencias: const [],
      referenciasEdad: const [],
      omitirSemilla: true,
    );
    final repo = Repositorio();

    final curvas = await repo.curvasReferencia(indice: 'peso_edad', sexo: 'M');

    expect(curvas, hasLength(10));
    expect(curvas.first, isA<CurvaReferencia>());
    expect(curvas.first.edadMeses, 0);
    expect(curvas.first.indice, 'peso_edad');
    expect(curvas.first.sexo, 'M');
  });

  test(
    'migra v10 -> v11 agregando el directorio sin tocar las remisiones',
    () async {
      final ruta = '${temporal.path}/nutrilaguajira_v10.db';

      // 1) Base v10: receptor habilitado con el esquema antiguo (sin
      // institución/cargo/municipio) y una remisión ya existente.
      final dbV10 = await databaseFactory.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 10,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE receptores_habilitados (
              uid TEXT PRIMARY KEY,
              nombre TEXT NOT NULL,
              activo INTEGER NOT NULL DEFAULT 1,
              actualizado_en TEXT NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE remisiones (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              uuid TEXT NOT NULL UNIQUE,
              evaluacion_uuid TEXT NOT NULL,
              nino_uuid TEXT NOT NULL,
              emisor_uid TEXT NOT NULL,
              receptor_uid TEXT NOT NULL,
              emisor_nombre TEXT,
              receptor_nombre TEXT,
              estado TEXT NOT NULL DEFAULT 'PENDIENTE',
              creada_en TEXT NOT NULL,
              confirmada_en TEXT,
              confirmada_por TEXT,
              confirmada_por_nombre TEXT,
              sincronizada INTEGER NOT NULL DEFAULT 0,
              actualizada_en TEXT,
              nino_nombre TEXT NOT NULL,
              comunidad TEXT NOT NULL,
              fecha_evaluacion TEXT NOT NULL,
              edad_meses INTEGER,
              peso_kg REAL,
              talla_cm REAL,
              muac_cm REAL,
              edema INTEGER,
              clasificacion TEXT,
              color TEXT,
              observacion TEXT,
              lat REAL,
              lng REAL,
              origen TEXT
            )
          ''');

            await db.insert('receptores_habilitados', {
              'uid': 'uid-luis',
              'nombre': 'Luis Ipuana',
              'activo': 1,
              'actualizado_en': DateTime(2026, 12, 1).toIso8601String(),
            });
            await db.insert('remisiones', {
              'uuid': 'rem-mig-v10',
              'evaluacion_uuid': 'eval-mig-v10',
              'nino_uuid': 'nino-mig-v10',
              'emisor_uid': 'uid-ana',
              'receptor_uid': 'uid-luis',
              'emisor_nombre': 'Ana',
              'receptor_nombre': 'Luis',
              'estado': 'PENDIENTE',
              'creada_en': DateTime(2026, 12, 1, 9).toIso8601String(),
              'sincronizada': 0,
              'nino_nombre': 'Niño Pre V11',
              'comunidad': 'Ranchería Pre V11',
              'fecha_evaluacion': DateTime(2026, 11, 30).toIso8601String(),
              'clasificacion': 'ROJO',
              'color': 'rojo',
              'observacion': 'pre-v11',
            });
          },
        ),
      );
      await dbV10.close();

      // 2) Abrir con la versión actual: agrega las columnas del directorio.
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: ruta,
        referencias: const [],
        referenciasEdad: const [],
        omitirSemilla: true,
      );
      final repo = Repositorio(autorActual: 'uid-ana');
      final base = await DbNutriLaGuajira.instance.bd;

      expect(await base.getVersion(), DbNutriLaGuajira.versionEsquema);
      final columnas = (await base.rawQuery(
        'PRAGMA table_info(receptores_habilitados)',
      )).map((fila) => fila['name'] as String).toSet();
      expect(
        columnas,
        containsAll(<String>['institucion', 'cargo', 'municipio']),
      );

      // El receptor preexistente se conserva con institución vacía.
      final receptores = await repo.listarReceptores();
      expect(receptores, hasLength(1));
      expect(receptores.single.uid, 'uid-luis');
      expect(receptores.single.nombre, 'Luis Ipuana');
      expect(receptores.single.institucion, isEmpty);
      expect(receptores.single.cargo, isNull);
      expect(receptores.single.municipio, isNull);
      expect(receptores.single.etiquetaSecundaria, isEmpty);

      // La remisión preexistente sigue intacta (S5.3).
      final emitidas = await repo.remisionesEmitidas('uid-ana');
      expect(emitidas, hasLength(1));
      final remision = emitidas.single;
      expect(remision.uuid, 'rem-mig-v10');
      expect(remision.ninoNombre, 'Niño Pre V11');
      expect(remision.observacion, 'pre-v11');
      expect(remision.clasificacion, 'ROJO');
      expect(remision.estado, EstadoRemision.pendiente);
      expect(remision.recibida, isFalse);
    },
  );

  test(
    'migra v11 -> v12 agregando rechazo_motivo sin perder la remisión',
    () async {
      final ruta = '${temporal.path}/nutrilaguajira_v11.db';

      // 1) Base v11 **completa** de la entrega anterior: el directorio ya tiene
      // institución y hay remisiones de los dos estados del servidor, una de
      // ellas con su acuse, más un borrador pendiente de envío. La columna
      // local del rechazo (`rechazo_motivo`) todavía no existe.
      final dbV11 = await databaseFactory.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 11,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE receptores_habilitados (
              uid TEXT PRIMARY KEY,
              nombre TEXT NOT NULL,
              activo INTEGER NOT NULL DEFAULT 1,
              actualizado_en TEXT NOT NULL,
              institucion TEXT NOT NULL DEFAULT '',
              cargo TEXT,
              municipio TEXT
            )
          ''');
            await db.execute('''
            CREATE TABLE remisiones (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              uuid TEXT NOT NULL UNIQUE,
              evaluacion_uuid TEXT NOT NULL,
              nino_uuid TEXT NOT NULL,
              emisor_uid TEXT NOT NULL,
              receptor_uid TEXT NOT NULL,
              emisor_nombre TEXT,
              receptor_nombre TEXT,
              estado TEXT NOT NULL DEFAULT 'PENDIENTE',
              creada_en TEXT NOT NULL,
              confirmada_en TEXT,
              confirmada_por TEXT,
              confirmada_por_nombre TEXT,
              sincronizada INTEGER NOT NULL DEFAULT 0,
              actualizada_en TEXT,
              nino_nombre TEXT NOT NULL,
              comunidad TEXT NOT NULL,
              fecha_evaluacion TEXT NOT NULL,
              edad_meses INTEGER,
              peso_kg REAL,
              talla_cm REAL,
              muac_cm REAL,
              edema INTEGER,
              clasificacion TEXT,
              color TEXT,
              observacion TEXT,
              lat REAL,
              lng REAL,
              origen TEXT
            )
          ''');

            await db.insert('receptores_habilitados', {
              'uid': 'uid-luis',
              'nombre': 'Luis Ipuana',
              'activo': 1,
              'actualizado_en': DateTime(2026, 12, 1).toIso8601String(),
              'institucion': 'IPS Uribia — ficticia',
              'cargo': 'Médico',
              'municipio': 'Uribia',
            });
            await db.insert('remisiones', {
              'uuid': 'rem-mig-v11',
              'evaluacion_uuid': 'eval-mig-v11',
              'nino_uuid': 'nino-mig-v11',
              'emisor_uid': 'uid-ana',
              'receptor_uid': 'uid-luis',
              'emisor_nombre': 'Ana',
              'receptor_nombre': 'Luis',
              'estado': 'PENDIENTE',
              'creada_en': DateTime(2026, 12, 1, 9).toIso8601String(),
              'sincronizada': 0,
              'nino_nombre': 'Niño Pre V12',
              'comunidad': 'Ranchería Pre V12',
              'fecha_evaluacion': DateTime(2026, 11, 30).toIso8601String(),
              'clasificacion': 'ROJO',
              'color': 'rojo',
              'observacion': 'pre-v12',
            });
            // Remisión ya acusada antes de actualizar la app: su fecha y su
            // identidad de acuse no pueden perderse en la migración.
            await db.insert('remisiones', {
              'uuid': 'rem-mig-v11-recibida',
              'evaluacion_uuid': 'eval-mig-v11-2',
              'nino_uuid': 'nino-mig-v11',
              'emisor_uid': 'uid-ana',
              'receptor_uid': 'uid-luis',
              'emisor_nombre': 'Ana',
              'receptor_nombre': 'Luis',
              'estado': 'RECIBIDA',
              'creada_en': DateTime(2026, 11, 20, 9).toIso8601String(),
              'confirmada_en': DateTime(2026, 11, 20, 10).toIso8601String(),
              'confirmada_por': 'uid-luis',
              'confirmada_por_nombre': 'Luis Ipuana',
              'sincronizada': 1,
              'nino_nombre': 'Niño Pre V12',
              'comunidad': 'Ranchería Pre V12',
              'fecha_evaluacion': DateTime(2026, 11, 20, 9).toIso8601String(),
              'clasificacion': 'AMARILLO',
              'color': 'amarillo',
            });
          },
        ),
      );
      await dbV11.close();

      // 2) Abrir con la versión actual: agrega `rechazo_motivo`.
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: ruta,
        referencias: const [],
        referenciasEdad: const [],
        omitirSemilla: true,
      );
      final repo = Repositorio(autorActual: 'uid-ana');
      final base = await DbNutriLaGuajira.instance.bd;

      expect(await base.getVersion(), DbNutriLaGuajira.versionEsquema);
      expect(DbNutriLaGuajira.versionEsquema, 12);
      final columnas = (await base.rawQuery('PRAGMA table_info(remisiones)'))
          .map((fila) => fila['name'] as String)
          .toSet();
      expect(columnas, contains('rechazo_motivo'));

      // Las dos filas existentes se conservan; el motivo de rechazo queda nulo
      // y el acuse sobrevive intacto (S5.3).
      final emitidas = await repo.remisionesEmitidas('uid-ana');
      expect(emitidas, hasLength(2));
      final porUuid = <String, Remision>{
        for (final remision in emitidas) remision.uuid: remision,
      };
      final pendiente = porUuid['rem-mig-v11']!;
      expect(pendiente.ninoNombre, 'Niño Pre V12');
      expect(pendiente.estado, EstadoRemision.pendiente);
      expect(pendiente.rechazoMotivo, isNull);
      expect(pendiente.sincronizada, isFalse);

      final recibida = porUuid['rem-mig-v11-recibida']!;
      expect(recibida.estado, EstadoRemision.recibida);
      expect(recibida.recibida, isTrue);
      expect(recibida.confirmadaPor, 'uid-luis');
      expect(recibida.confirmadaPorNombre, 'Luis Ipuana');
      expect(recibida.confirmadaEn, DateTime(2026, 11, 20, 10));
      expect(recibida.clasificacion, 'AMARILLO');
      expect(recibida.rechazoMotivo, isNull);

      // El borrador sigue en la cola de envío y el acuse no, porque ya estaba
      // confirmado en el servidor.
      final enCola = await repo.remisionesPendientesEnvio('uid-ana');
      expect(enCola, hasLength(1));
      expect(enCola.single.uuid, 'rem-mig-v11');
      final bandejaLuis = await repo.remisionesRecibidas('uid-luis');
      expect(bandejaLuis, hasLength(2));
      final bandejaAcusada = bandejaLuis.firstWhere(
        (remision) => remision.uuid == 'rem-mig-v11-recibida',
      );
      expect(bandejaAcusada.recibida, isTrue);
      expect(bandejaAcusada.confirmadaEn, DateTime(2026, 11, 20, 10));

      // El directorio v11 se conserva con institución, municipio y cargo.
      final receptores = await repo.listarReceptores();
      expect(receptores, hasLength(1));
      expect(receptores.single.uid, 'uid-luis');
      expect(receptores.single.institucion, 'IPS Uribia — ficticia');
      expect(receptores.single.municipio, 'Uribia');
      expect(receptores.single.cargo, 'Médico');
    },
  );
}
