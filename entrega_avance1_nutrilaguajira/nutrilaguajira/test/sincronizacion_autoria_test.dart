import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/alerta_pendiente.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/conectividad_service.dart';
import 'package:nutrilaguajira/services/firestore_almacen.dart';
import 'package:nutrilaguajira/services/firestore_strategy.dart';
import 'package:nutrilaguajira/services/referencias_edad_loader.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';
import 'package:nutrilaguajira/services/sync_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Nube controlable: registra el destino real de cada documento, puede pausar
/// una confirmación y puede fallar antes o después de "recibir" la escritura.
class _AlmacenControlado implements AlmacenNube {
  _AlmacenControlado({this.uid = 'uid-ana'});

  @override
  String? uid;

  @override
  bool disponible = true;

  int llamadas = 0;
  int? fallarEnLlamada;
  bool fallarDespuesDeEscribir = false;
  Completer<void>? pausarEnLlamada;

  final List<DocumentoNube> enviados = <DocumentoNube>[];
  final Map<String, Map<String, Object?>> documentos =
      <String, Map<String, Object?>>{};
  final Map<String, int> escriturasPorRuta = <String, int>{};

  Completer<void>? _iniciado;
  Completer<void> get iniciado => _iniciado ??= Completer<void>();

  void _registrar(List<DocumentoNube> docs) {
    enviados.addAll(docs);
    for (final doc in docs) {
      documentos[doc.ruta] = doc.datos;
      escriturasPorRuta.update(
        doc.ruta,
        (valor) => valor + 1,
        ifAbsent: () => 1,
      );
    }
  }

  @override
  Future<void> guardarLote(List<DocumentoNube> documentos) async {
    llamadas++;
    final actual = llamadas;
    final pausa = pausarEnLlamada;
    if (pausa != null && actual == 1) {
      _registrar(documentos);
      if (!iniciado.isCompleted) iniciado.complete();
      await pausa.future;
      return;
    }
    if (fallarEnLlamada == actual) {
      if (fallarDespuesDeEscribir) _registrar(documentos);
      throw StateError('fallo simulado en el lote $actual');
    }
    _registrar(documentos);
  }
}

class _RedFalsa implements Conectividad {
  _RedFalsa(this.hay);

  bool hay;

  @override
  Future<bool> hayRed() async => hay;

  @override
  Stream<bool> cambios() => const Stream<bool>.empty();
}

void main() {
  late Directory temporal;
  late String rutaDb;
  late Repositorio repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<Repositorio> abrirBase({
    String? ruta,
    String autor = 'uid-ana',
  }) async {
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: ruta ?? rutaDb,
      referencias: ReferenciasLoader.desdeCsv(
        File('assets/who_referencia_pt.csv').readAsStringSync(),
      ),
      referenciasEdad: ReferenciasEdadLoader.desdeCsv(
        File('assets/who_referencia_edad.csv').readAsStringSync(),
      ),
      omitirSemilla: true,
    );
    final nuevo = Repositorio(autorActual: autor);
    await nuevo.contarNinos();
    return nuevo;
  }

  setUp(() async {
    temporal = await Directory.systemTemp.createTemp('autoria_sync_test_');
    rutaDb = '${temporal.path}/nutrilaguajira.db';
    repo = await abrirBase();
  });

  tearDown(() async {
    await DbNutriLaGuajira.instance.cerrar();
    if (temporal.existsSync()) {
      await temporal.delete(recursive: true);
    }
  });

  Future<Nino> crearNino(
    Repositorio repo, {
    required String autor,
    required String documento,
    String comunidad = 'Ranchería Bahía Honda',
  }) async {
    repo.establecerAutor(autor);
    final id = await repo.insertarNino(
      Nino(
        nombres: 'Infante',
        apellidos: documento,
        documento: documento,
        fechaNacimiento: DateTime(2024, 9, 15),
        sexo: 'M',
        tutor: 'Tutor de Prueba',
        comunidad: comunidad,
      ),
    );
    return (await repo.ninoPorId(id))!;
  }

  Future<Evaluacion> crearEvaluacion(
    Repositorio repo,
    Nino nino, {
    required String fechaIso,
    required String clasificacion,
    required String color,
    bool edema = false,
    double pesoKg = 10.5,
  }) async {
    repo.establecerAutor(nino.autorUid);
    final id = await repo.insertarEvaluacion(
      Evaluacion(
        ninoId: nino.id!,
        fecha: DateTime.parse(fechaIso),
        edadMeses: 26,
        pesoKg: pesoKg,
        tallaCm: 86,
        muacCm: 12.5,
        edema: edema,
        zPesoTalla: color == 'rojo' ? -3.1 : -1.2,
        clasificacion: clasificacion,
        color: color,
        observacion: 'Dato ficticio de prueba.',
        autorUid: nino.autorUid,
      ),
    );
    return (await repo.evaluacionPorId(id))!;
  }

  test(
    'Jornada distingue visitas, niños, envío y acuse por cuenta y día',
    () async {
      final dia = DateTime(2026, 12, 6);
      final nino = await crearNino(repo, autor: 'ana', documento: 'A');
      for (final fecha in [
        dia,
        dia.add(const Duration(hours: 12)),
        DateTime(2026, 12, 7),
      ]) {
        await crearEvaluacion(
          repo,
          nino,
          fechaIso: fecha.toIso8601String(),
          clasificacion: 'VERDE',
          color: 'verde',
        );
      }
      for (final (id, estado, sync, fecha) in [
        ('pendiente', EstadoRemision.pendiente, false, dia),
        ('enviada', EstadoRemision.pendiente, true, dia),
        ('confirmada', EstadoRemision.recibida, true, dia),
        ('anterior', EstadoRemision.recibida, true, DateTime(2026, 12, 5)),
      ]) {
        await repo.insertarRemision(
          Remision(
            uuid: id,
            evaluacionUuid: id,
            ninoUuid: nino.uuid!,
            emisorUid: 'ana',
            receptorUid: 'luis',
            creadaEn: fecha,
            estado: estado,
            sincronizada: sync,
            ninoNombre: 'Caso A',
            comunidad: 'Demo',
            fechaEvaluacion: fecha,
          ),
        );
      }
      expect(await repo.resumenJornada(dia), (
        fichas: 1,
        pendientes: 3,
        ninos: 1,
        mediciones: 2,
        porEnviar: 1,
        sinConfirmar: 1,
        recibidas: 1,
      ));
      repo.establecerAutor('luis');
      expect(await repo.resumenJornada(dia), (
        fichas: 0,
        pendientes: 0,
        ninos: 0,
        mediciones: 0,
        porEnviar: 0,
        sinConfirmar: 0,
        recibidas: 0,
      ));
    },
  );

  test(
    'Jornada reparte todas las remisiones del día en un solo grupo',
    () async {
      final dia = DateTime(2026, 12, 6);
      final nino = await crearNino(repo, autor: 'ana', documento: 'B');
      final combinaciones = [
        (EstadoRemision.pendiente, false), // no salió del teléfono
        (EstadoRemision.pendiente, true), // salió, sin acuse
        (EstadoRemision.recibida, true), // acuse confirmado
        (EstadoRemision.recibida, false), // acuse recibido y aún sin subir
      ];
      for (final (indice, (estado, sincronizada)) in combinaciones.indexed) {
        await repo.insertarRemision(
          Remision(
            uuid: 'r-$indice',
            evaluacionUuid: 'e-$indice',
            ninoUuid: nino.uuid!,
            emisorUid: 'ana',
            receptorUid: 'luis',
            creadaEn: dia.add(Duration(hours: indice)),
            estado: estado,
            sincronizada: sincronizada,
            ninoNombre: 'Caso B',
            comunidad: 'Demo',
            fechaEvaluacion: dia,
          ),
        );
      }
      final r = await repo.resumenJornada(dia);
      // Cada grupo se afirma por separado: sumar no alcanza, porque un grupo
      // mal clasificado seguiría cuadrando el total.
      expect(
        r.porEnviar,
        2,
        reason: 'pendiente sin subir y recibida sin subir',
      );
      expect(r.sinConfirmar, 1, reason: 'salió del teléfono y no hay acuse');
      expect(r.recibidas, 1, reason: 'acuse confirmado');
      expect(
        r.porEnviar + r.sinConfirmar + r.recibidas,
        combinaciones.length,
        reason: 'toda remisión del día cae en exactamente un grupo',
      );
    },
  );

  test(
    'Jornada respeta el día civil local con filas guardadas en UTC',
    () async {
      final dia = DateTime(2026, 12, 6);
      final nino = await crearNino(repo, autor: 'ana', documento: 'C');
      // 22:00 local del 6 de diciembre, guardada como UTC ('Z').
      await crearEvaluacion(
        repo,
        nino,
        fechaIso: DateTime(2026, 12, 6, 22).toUtc().toIso8601String(),
        clasificacion: 'VERDE',
        color: 'verde',
      );
      // 23:00 local del 6, guardada como hora local (sin zona).
      await crearEvaluacion(
        repo,
        nino,
        fechaIso: DateTime(2026, 12, 6, 23).toIso8601String(),
        clasificacion: 'VERDE',
        color: 'verde',
      );
      // 02:00 local del 7: no pertenece al 6 en ninguna representación.
      await crearEvaluacion(
        repo,
        nino,
        fechaIso: DateTime(2026, 12, 7, 2).toIso8601String(),
        clasificacion: 'VERDE',
        color: 'verde',
      );
      expect((await repo.resumenJornada(dia)).mediciones, 2);
    },
  );

  FirestoreStrategy estrategia(
    _AlmacenControlado almacen, {
    int tamanoLote = 400,
    DateTime? momento,
  }) => FirestoreStrategy(
    repo: repo,
    almacen: almacen,
    conectividad: _RedFalsa(true),
    ahora: () => momento ?? DateTime(2026, 11, 29, 10),
    tamanoLote: tamanoLote,
  );

  test(
    'A. Luis no ve ni envía los pendientes de Ana; Ana los sube una vez',
    () async {
      final nino = await crearNino(
        repo,
        autor: 'uid-ana',
        documento: 'A-ANA-1',
      );
      await crearEvaluacion(
        repo,
        nino,
        fechaIso: '2026-11-28T09:00:00.000',
        clasificacion: 'AMARILLO',
        color: 'amarillo',
      );
      await crearEvaluacion(
        repo,
        nino,
        fechaIso: '2026-11-28T10:00:00.000',
        clasificacion: 'VERDE',
        color: 'verde',
      );

      repo.establecerAutor('uid-luis');
      expect(await repo.contarPendientes(autorUid: 'uid-luis'), 0);
      expect(await repo.listarNinos(), isEmpty); // Ana no queda visible a Luis.
      expect(await repo.historial(), isEmpty);

      final almacenLuis = _AlmacenControlado(uid: 'uid-luis');
      final resultadoLuis = await estrategia(almacenLuis).sincronizar();
      expect(resultadoLuis.exito, isTrue);
      expect(resultadoLuis.escriturasConfirmadas, 0);
      expect(almacenLuis.enviados, isEmpty);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 3);

      repo.establecerAutor('uid-ana');
      expect(await repo.listarNinos(), hasLength(1));
      expect(await repo.historial(), hasLength(2));

      final almacenAna = _AlmacenControlado(uid: 'uid-ana');
      final resultadoAna = await estrategia(almacenAna).sincronizar();

      expect(resultadoAna.exito, isTrue);
      expect(resultadoAna.ninos, 1);
      expect(resultadoAna.evaluaciones, 2);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
      expect(
        almacenAna.enviados.map((doc) => doc.ruta),
        everyElement(startsWith('promotores/uid-ana/')),
      );
      expect(
        almacenAna.enviados.where((doc) => doc.ruta.contains('/evaluaciones/')),
        hasLength(2),
      );
    },
  );

  test(
    'B. si Luis entra durante la subida de Ana, la confirmación es de Ana',
    () async {
      final ninoAna = await crearNino(
        repo,
        autor: 'uid-ana',
        documento: 'B-ANA-1',
      );
      final evalAna = await crearEvaluacion(
        repo,
        ninoAna,
        fechaIso: '2026-11-28T09:00:00.000',
        clasificacion: 'ROJO',
        color: 'rojo',
        edema: true,
      );

      final almacen = _AlmacenControlado(uid: 'uid-ana');
      final pausa = Completer<void>();
      almacen.pausarEnLlamada = pausa;
      final manager = SyncManager(
        estrategia: estrategia(almacen),
        repo: repo,
        conectividad: _RedFalsa(false),
      );
      await manager.iniciar(autorUid: 'uid-ana');
      final enCurso = manager.solicitarSincronizacion(forzar: true);
      await almacen.iniciado.future;

      // Mientras la respuesta de Ana está retenida, Luis inicia sesión y crea
      // sus propios datos pendientes.
      final ninoLuis = await crearNino(
        repo,
        autor: 'uid-luis',
        documento: 'B-LUIS-1',
      );
      await crearEvaluacion(
        repo,
        ninoLuis,
        fechaIso: '2026-11-28T11:00:00.000',
        clasificacion: 'VERDE',
        color: 'verde',
      );
      almacen.uid = 'uid-luis';
      await manager.cambiarCuenta('uid-luis');

      expect(manager.estado.value.pendientes, 2);
      expect(manager.estado.value.ultimaSubidaConfirmada, isNull);

      pausa.complete();
      final resultadoAna = await enCurso;

      expect(resultadoAna, isNotNull);
      expect(almacen.enviados, isNotEmpty);
      expect(
        almacen.enviados.map((doc) => doc.ruta),
        everyElement(
          anyOf(
            startsWith('promotores/uid-ana/'),
            startsWith('alertas_criticas/uid-ana_'),
          ),
        ),
      );
      expect(
        almacen.enviados
            .firstWhere((doc) => doc.ruta.startsWith('alertas_criticas/'))
            .ruta,
        startsWith('alertas_criticas/uid-ana_${evalAna.uuid}'),
      );

      // La confirmación tardía afecta solo a Ana.
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), isNotNull);
      expect(await repo.contarPendientes(autorUid: 'uid-luis'), 2);
      expect(await repo.ultimaSubidaConfirmada('uid-luis'), isNull);
      expect(manager.estado.value.pendientes, 2);
      expect(manager.estado.value.ultimaSubidaConfirmada, isNull);

      await manager.detener();
    },
  );

  test(
    'C. los datos y alertas de la cuenta demo no se envían al entrar Ana',
    () async {
      final ninoDemo = await crearNino(
        repo,
        autor: 'local:promotor',
        documento: 'C-DEMO-1',
      );
      final evalDemo = await crearEvaluacion(
        repo,
        ninoDemo,
        fechaIso: '2026-11-28T08:00:00.000',
        clasificacion: 'ROJO',
        color: 'rojo',
        edema: true,
      );
      await repo.insertarAlerta(
        AlertaPendiente(
          idInfante: ninoDemo.id!,
          idEvaluacion: evalDemo.id!,
          severidad: 'ROJO',
          fechaCreacion: DateTime(2026, 11, 28, 8, 5),
          mensaje: 'Alerta ficticia de la cuenta demo',
          autorUid: 'local:promotor',
        ),
      );

      repo.establecerAutor('uid-ana');
      expect(await repo.listarNinos(), isEmpty);
      expect(await repo.historial(), isEmpty);
      expect(await repo.listarAlertas(), isEmpty);
      final almacenAna = _AlmacenControlado(uid: 'uid-ana');
      final resultado = await estrategia(almacenAna).sincronizar();

      expect(resultado.exito, isTrue);
      expect(resultado.escriturasConfirmadas, 0);
      expect(almacenAna.enviados, isEmpty);
      expect(
        await repo.ninosPendientes(autorUid: 'local:promotor'),
        hasLength(1),
      );
      expect(
        await repo.evaluacionesPendientes(autorUid: 'local:promotor'),
        hasLength(1),
      );

      // Siguen existiendo localmente y visibles para la cuenta demo.
      repo.establecerAutor('local:promotor');
      expect(await repo.historial(), hasLength(1));
      expect(await repo.listarAlertas(), hasLength(1));
      expect(
        (await repo.listarAlertas()).single.estado,
        EstadoAlerta.pendiente,
      );
    },
  );

  test(
    'D. una base v7 conserva datos; lo pendiente sin autor no se adjudica',
    () async {
      final rutaV7 = '${temporal.path}/v7.db';
      final dbV7 = await databaseFactory.openDatabase(
        rutaV7,
        options: OpenDatabaseOptions(
          version: 7,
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
            await db.execute('''
            CREATE TABLE alertas_pendientes (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              id_infante INTEGER NOT NULL,
              id_evaluacion INTEGER NOT NULL,
              severidad TEXT NOT NULL,
              latitud REAL,
              longitud REAL,
              fecha_creacion TEXT NOT NULL,
              estado TEXT NOT NULL DEFAULT 'PENDIENTE',
              mensaje TEXT NOT NULL,
              fecha_envio TEXT
            )
          ''');
            final idNino = await db.insert('ninos', {
              'nombres': 'Dato',
              'apellidos': 'Anterior',
              'documento': 'D-V7-1',
              'fecha_nacimiento': DateTime(2024, 9, 15).toIso8601String(),
              'sexo': 'M',
              'tutor': 'Tutor',
              'comunidad': 'Ranchería Antigua',
              'created_at': DateTime(2026, 1, 1).toIso8601String(),
              'uuid': 'nino-v7',
              'sincronizado': 0,
              'updated_at': DateTime(2026, 11, 20).toIso8601String(),
            });
            final idEval = await db.insert('evaluaciones', {
              'nino_id': idNino,
              'fecha': DateTime(2026, 11, 20, 9).toIso8601String(),
              'edad_meses': 26,
              'peso_kg': 9.1,
              'talla_cm': 85.0,
              'muac_cm': 12.0,
              'edema': 0,
              'z_peso_talla': -2.6,
              'clasificacion': 'ROJO',
              'color': 'rojo',
              'observacion': 'Registro previo a la autoría',
              'sincronizado': 0,
              'lat': 11.1,
              'lng': -72.2,
              'uuid': 'eval-v7',
              'updated_at': DateTime(2026, 11, 20, 9).toIso8601String(),
            });
            await db.insert('alertas_pendientes', {
              'id_infante': idNino,
              'id_evaluacion': idEval,
              'severidad': 'ROJO',
              'fecha_creacion': DateTime(2026, 11, 20, 9, 5).toIso8601String(),
              'estado': 'PENDIENTE',
              'mensaje': 'Alerta previa sin autor',
            });
          },
        ),
      );
      await dbV7.close();

      repo = await abrirBase(ruta: rutaV7, autor: 'uid-ana');

      // Ninguna cuenta ordinaria puede consultar datos nominales heredados.
      for (final autor in <String>['uid-ana', 'uid-luis', 'local:promotor']) {
        repo.establecerAutor(autor);
        expect(await repo.listarNinos(), isEmpty, reason: autor);
        expect(await repo.ninoPorId(1), isNull, reason: autor);
        expect(await repo.historial(), isEmpty, reason: autor);
        expect(await repo.historial(ninoId: 1), isEmpty, reason: autor);
        expect(await repo.evaluacionPorId(1), isNull, reason: autor);
        expect(await repo.listarAlertas(), isEmpty, reason: autor);
        expect(await repo.alertasPorInfante(1), isEmpty, reason: autor);
        expect(await repo.evaluacionesParaReporte(), isEmpty, reason: autor);
        expect(await repo.comunidades(), isEmpty, reason: autor);
        expect(await repo.resumenPorRancheria(), isEmpty, reason: autor);
        expect(await repo.contarNinos(), 0, reason: autor);
        expect(await repo.contarCasosRojos(), 0, reason: autor);
        expect(await repo.ultimaEvaluacionFecha(), isNull, reason: autor);
        expect(
          await repo.contarEvaluacionesDesde(DateTime(2020)),
          0,
          reason: autor,
        );
        expect(await repo.contarPendientes(autorUid: autor), 0, reason: autor);
        expect(await repo.ninosPendientes(autorUid: autor), isEmpty);
        expect(await repo.evaluacionesPendientes(autorUid: autor), isEmpty);
        // Solo el conteo agregado es visible.
        expect(await repo.contarFichasHeredadas(), 1, reason: autor);
        expect(await repo.contarPendientesSinAutor(), 2, reason: autor);
      }

      // Una ficha heredada no admite capturas nuevas, ni por ID.
      repo.establecerAutor('uid-ana');
      await expectLater(
        repo.insertarEvaluacion(
          Evaluacion(
            ninoId: 1,
            fecha: DateTime(2026, 11, 30),
            edadMeses: 26,
            pesoKg: 10,
            tallaCm: 86,
            muacCm: 12.5,
            edema: false,
            zPesoTalla: -1,
            clasificacion: 'AMARILLO',
            color: 'amarillo',
            observacion: 'No debe guardarse',
            autorUid: 'uid-ana',
          ),
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repo.insertarAlerta(
          AlertaPendiente(
            idInfante: 1,
            idEvaluacion: 1,
            severidad: 'ROJO',
            fechaCreacion: DateTime(2026, 11, 30),
            mensaje: 'No debe guardarse',
            autorUid: 'uid-ana',
          ),
        ),
        throwsA(isA<StateError>()),
      );

      // Los datos siguen intactos en SQLite, sin autoría inventada.
      final db = await DbNutriLaGuajira.instance.bd;
      final filasNinos = await db.query(DbNutriLaGuajira.tablaNinos);
      final filasEval = await db.query(DbNutriLaGuajira.tablaEvaluaciones);
      final filasAlertas = await db.query(DbNutriLaGuajira.tablaAlertas);
      expect(filasNinos, hasLength(1));
      expect(filasEval, hasLength(1));
      expect(filasAlertas, hasLength(1));
      expect(filasNinos.single['uuid'], 'nino-v7');
      expect(filasNinos.single['autor_uid'], isNull);
      expect(filasNinos.single['documento'], 'D-V7-1');
      expect(filasEval.single['uuid'], 'eval-v7');
      expect(filasEval.single['autor_uid'], isNull);
      expect(filasEval.single['nino_id'], filasNinos.single['id']);
      expect(filasEval.single['peso_kg'], 9.1);
      expect(filasEval.single['talla_cm'], 85.0);
      expect(filasEval.single['clasificacion'], 'ROJO');
      expect(filasAlertas.single['id_evaluacion'], filasEval.single['id']);
      expect(filasAlertas.single['autor_uid'], isNull);

      // La migración creó las columnas y la tabla de estado por cuenta.
      final columnasNinos = await db.rawQuery('PRAGMA table_info(ninos)');
      expect(columnasNinos.map((fila) => fila['name']), contains('autor_uid'));
      expect(columnasNinos.map((fila) => fila['name']), contains('origen'));
      final columnasEval = await db.rawQuery('PRAGMA table_info(evaluaciones)');
      expect(columnasEval.map((fila) => fila['name']), contains('origen'));
      final estado = await db.query(DbNutriLaGuajira.tablaEstadoSync);
      expect(estado, isEmpty);

      // El primer usuario que entra no hereda esos pendientes.
      repo.establecerAutor('uid-luis');
      expect(await repo.contarPendientes(autorUid: 'uid-luis'), 0);
      expect(await repo.contarPendientesSinAutor(), 2);
    },
  );

  test(
    'E. una subida exitosa persiste la fecha y se restaura al reabrir',
    () async {
      final nino = await crearNino(
        repo,
        autor: 'uid-ana',
        documento: 'E-ANA-1',
      );
      await crearEvaluacion(
        repo,
        nino,
        fechaIso: '2026-11-28T09:00:00.000',
        clasificacion: 'VERDE',
        color: 'verde',
      );
      final momento = DateTime(2026, 11, 29, 10, 15);
      final almacen = _AlmacenControlado(uid: 'uid-ana');
      final resultado = await estrategia(
        almacen,
        momento: momento,
      ).sincronizar();

      expect(resultado.exito, isTrue);
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), momento);

      // Simula cerrar y reabrir la app con la misma cuenta.
      await DbNutriLaGuajira.instance.cerrar();
      repo = await abrirBase(autor: 'uid-ana');
      final manager = SyncManager(
        estrategia: estrategia(_AlmacenControlado(uid: 'uid-ana')),
        repo: repo,
        conectividad: _RedFalsa(false),
      );
      await manager.iniciar(autorUid: 'uid-ana');

      expect(manager.estado.value.ultimaSubidaConfirmada, momento);
      expect(manager.estado.value.pendientes, 0);
      await manager.detener();
    },
  );

  test('F1. ejecución vacía, fallo y reintento no inventan fechas ni pierden pendientes', () async {
    final nino = await crearNino(repo, autor: 'uid-ana', documento: 'F1-ANA-1');
    await crearEvaluacion(
      repo,
      nino,
      fechaIso: '2026-11-28T09:00:00.000',
      clasificacion: 'VERDE',
      color: 'verde',
    );
    final primera = DateTime(2026, 11, 29, 8);
    final almacen = _AlmacenControlado(uid: 'uid-ana');
    await estrategia(almacen, momento: primera).sincronizar();
    expect(await repo.ultimaSubidaConfirmada('uid-ana'), primera);
    final enviados = almacen.enviados.length;

    // Ejecución vacía: responde éxito, pero no es una subida confirmada.
    final vacia = await estrategia(
      almacen,
      momento: DateTime(2026, 11, 29, 9),
    ).sincronizar();
    expect(vacia.exito, isTrue);
    expect(vacia.escriturasConfirmadas, 0);
    expect(await repo.ultimaSubidaConfirmada('uid-ana'), primera);
    expect(almacen.enviados.length, enviados);

    // Nuevo registro + fallo: conserva fecha anterior y el pendiente.
    await crearEvaluacion(
      repo,
      nino,
      fechaIso: '2026-11-28T10:00:00.000',
      clasificacion: 'AMARILLO',
      color: 'amarillo',
    );
    final almacenFallo = _AlmacenControlado(uid: 'uid-ana')
      ..fallarEnLlamada = 1;
    final fallo = await estrategia(
      almacenFallo,
      momento: DateTime(2026, 11, 29, 11),
    ).sincronizar();
    expect(fallo.exito, isFalse);
    expect(fallo.parcial, isFalse);
    expect(await repo.ultimaSubidaConfirmada('uid-ana'), primera);
    expect(await repo.contarPendientes(autorUid: 'uid-ana'), 1);

    // Reintento: se envía una sola evaluación nueva y no se duplica nada.
    final reintento = await estrategia(
      almacenFallo,
      momento: DateTime(2026, 11, 29, 12),
    ).sincronizar();
    expect(reintento.exito, isTrue);
    expect(reintento.evaluaciones, 1);
    expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
    expect(
      almacenFallo.documentos.keys.where(
        (ruta) => ruta.contains('/evaluaciones/'),
      ),
      hasLength(1),
    );
  });

  test(
    'F2. confirmación parcial del primer lote y fallo del siguiente',
    () async {
      final nino1 = await crearNino(
        repo,
        autor: 'uid-ana',
        documento: 'F2-ANA-1',
      );
      await crearNino(repo, autor: 'uid-ana', documento: 'F2-ANA-2');
      final momento = DateTime(2026, 11, 29, 10);
      final almacen = _AlmacenControlado(uid: 'uid-ana')
        ..fallarEnLlamada = 2
        ..fallarDespuesDeEscribir = false;

      final resultado = await estrategia(
        almacen,
        tamanoLote: 1,
        momento: momento,
      ).sincronizar();

      expect(resultado.exito, isFalse);
      expect(resultado.parcial, isTrue);
      expect(resultado.ninos, 1);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 1);
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), momento);
      expect((await repo.ninoPorId(nino1.id!))!.sincronizado, isTrue);

      almacen.fallarEnLlamada = null;
      final reintento = await estrategia(
        almacen,
        tamanoLote: 1,
        momento: DateTime(2026, 11, 29, 11),
      ).sincronizar();
      expect(reintento.exito, isTrue);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
      expect(
        almacen.documentos.keys.where((ruta) => ruta.contains('/ninos/')),
        hasLength(2),
      );
    },
  );

  test(
    'F3. si falla la alerta, la evaluación ROJA queda pendiente y se reintenta',
    () async {
      final nino = await crearNino(
        repo,
        autor: 'uid-ana',
        documento: 'F3-ANA-1',
      );
      final momentoNino = DateTime(2026, 11, 29, 8);
      final almacenNino = _AlmacenControlado(uid: 'uid-ana');
      await estrategia(almacenNino, momento: momentoNino).sincronizar();

      await crearEvaluacion(
        repo,
        nino,
        fechaIso: '2026-11-28T09:00:00.000',
        clasificacion: 'ROJO',
        color: 'rojo',
        edema: true,
      );

      final almacen = _AlmacenControlado(uid: 'uid-ana')
        ..fallarEnLlamada = 2
        ..fallarDespuesDeEscribir = false;
      final fallo = await estrategia(
        almacen,
        momento: DateTime(2026, 11, 29, 11),
      ).sincronizar();

      expect(fallo.exito, isFalse);
      expect(fallo.evaluaciones, 0);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 1);
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), momentoNino);

      almacen.fallarEnLlamada = null;
      final reintento = await estrategia(
        almacen,
        momento: DateTime(2026, 11, 29, 12),
      ).sincronizar();

      expect(reintento.exito, isTrue);
      expect(reintento.evaluaciones, 1);
      expect(reintento.alertas, 1);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
      expect(
        almacen.documentos.keys.where(
          (ruta) => ruta.contains('/evaluaciones/'),
        ),
        hasLength(1),
      );
      expect(
        almacen.documentos.keys.where(
          (ruta) => ruta.startsWith('alertas_criticas/'),
        ),
        hasLength(1),
      );
    },
  );

  test('G. si se pierde la confirmación, el reintento no duplica evaluación ni alerta', () async {
    final nino = await crearNino(repo, autor: 'uid-ana', documento: 'G-ANA-1');
    final evaluacion = await crearEvaluacion(
      repo,
      nino,
      fechaIso: '2026-11-28T09:00:00.000',
      clasificacion: 'ROJO',
      color: 'rojo',
      edema: true,
    );

    // El servidor "recibe" infante, evaluación y alerta; el cliente pierde la
    // confirmación al fallar el tercer lote después de escribirlo.
    final almacen = _AlmacenControlado(uid: 'uid-ana')
      ..fallarEnLlamada = 3
      ..fallarDespuesDeEscribir = true;
    final incierto = await estrategia(
      almacen,
      momento: DateTime(2026, 11, 29, 10),
    ).sincronizar();

    expect(incierto.exito, isFalse);
    expect(await repo.contarPendientes(autorUid: 'uid-ana'), 1);
    final rutaEval = 'promotores/uid-ana/evaluaciones/${evaluacion.uuid}';
    final rutaAlerta = 'alertas_criticas/uid-ana_${evaluacion.uuid}';
    expect(almacen.documentos.keys, contains(rutaEval));
    expect(almacen.documentos.keys, contains(rutaAlerta));

    almacen.fallarEnLlamada = null;
    final reintento = await estrategia(
      almacen,
      momento: DateTime(2026, 11, 29, 11),
    ).sincronizar();

    expect(reintento.exito, isTrue);
    expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
    expect(
      almacen.documentos.keys.where((ruta) => ruta == rutaEval),
      hasLength(1),
    );
    expect(
      almacen.documentos.keys.where((ruta) => ruta == rutaAlerta),
      hasLength(1),
    );
    // Hubo dos envíos del mismo documento, pero una sola escritura lógica en
    // el destino porque el identificador es estable (set con merge).
    expect(almacen.escriturasPorRuta[rutaEval], 2);
    expect(almacen.escriturasPorRuta[rutaAlerta], 2);
  });
}
