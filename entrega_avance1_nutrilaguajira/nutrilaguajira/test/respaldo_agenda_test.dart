import 'dart:async';

import 'package:nutrilaguajira/services/conectividad_service.dart';
import 'package:nutrilaguajira/services/sync_manager.dart';

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/firestore_almacen.dart';
import 'package:nutrilaguajira/services/firestore_strategy.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Red implements Conectividad {
  @override
  Future<bool> hayRed() async => true;
  @override
  Stream<bool> cambios() => const Stream.empty();
}

class _Nube implements AlmacenNube, LectorHistorialNube {
  @override
  String uid = 'ana';
  @override
  bool disponible = true;
  final docs = <String, Map<String, Object?>>{};
  bool perderAcuse = false, cache = false, cambiar = false;
  int? corte;
  Future<void> Function()? alEscribir;
  @override
  Future<void> guardarLote(List<DocumentoNube> documentos) async {
    await alEscribir?.call();
    for (final d in documentos) {
      docs[d.ruta] = d.datos;
    }
    if (perderAcuse && documentos.first.ruta.contains('/seguimientos/')) {
      perderAcuse = false;
      throw StateError('Respuesta perdida');
    }
  }

  @override
  Future<PaginaHistorialRemota> leerPagina({
    required String rutaColeccion,
    required int limite,
    Object? cursor,
  }) async {
    final agenda = rutaColeccion.endsWith('/seguimientos');
    final inicio = cursor as int? ?? 0;
    if (agenda && corte == inicio) throw StateError('sin conexión');
    if (agenda && cambiar) uid = 'luis';
    final rutas =
        docs.keys.where((r) => r.startsWith('$rutaColeccion/')).toList()
          ..sort();
    final fin = math.min(inicio + limite, rutas.length);
    return PaginaHistorialRemota(
      documentos: [
        for (final ruta in rutas.sublist(inicio, fin))
          DocumentoHistorialRemoto(
            id: ruta.split('/').last,
            datos: docs[ruta]!,
          ),
      ],
      cursor: fin,
      tieneMas: fin < rutas.length,
      origen: agenda && cache
          ? OrigenLecturaRemota.cache
          : OrigenLecturaRemota.servidor,
    );
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = DbNutriLaGuajira.instance;
  late Directory temp;
  late Repositorio repo;
  late _Nube nube;
  late int id;
  final fecha = DateTime.now().add(const Duration(days: 4));
  Future<void> instalar(String nombre) async {
    await db.cerrar();
    db.configurarParaPruebas(
      ruta: '${temp.path}/$nombre.db',
      referencias: [],
      referenciasEdad: [],
      omitirSemilla: true,
    );
    repo = Repositorio(db: db, autorActual: 'ana');
  }

  Future<int> ficha(String doc) => repo.insertarNino(
    Nino(
      nombres: 'Niño',
      apellidos: 'Demo',
      documento: doc,
      fechaNacimiento: DateTime(2025),
      sexo: 'M',
      tutor: 'Demo',
      comunidad: 'Ejemplo',
    ),
  );
  Future<void> guardar(AccionVisita accion, {DateTime? proxima}) async {
    final actual = (await repo.movimientos(id)).firstOrNull;
    await repo.registrarVisita(
      ninoId: id,
      uid: 'ana',
      anterior: actual?.id,
      accion: accion,
      responsable: 'Responsable de prueba',
      nota: 'Nota ficticia',
      fecha: proxima,
    );
  }

  Future<ResultadoSincronizacion> subir() => FirestoreStrategy(
    repo: repo,
    almacen: nube,
    tamanoLote: 1,
  ).sincronizar(forzar: true, autorUid: 'ana');
  Future<ResultadoRecuperacionHistorial> bajar() =>
      RecuperacionHistorialService(
        repo: repo,
        lector: nube,
        tamanoPagina: 1,
      ).recuperar(autorUid: 'ana');
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('respaldo');
    nube = _Nube();
    await instalar('A');
    id = await ficha('1');
    await guardar(AccionVisita.programar, proxima: fecha);
  });
  tearDown(() async {
    await db.cerrar();
    await temp.delete(recursive: true);
  });
  test(
    'v13 convierte el diario existente sin cambiar IDs ni responsables',
    () async {
      await guardar(AccionVisita.intervenir);
      final base = await db.bd;
      await base.execute(
        'CREATE TABLE viejo AS SELECT id,nino_id,autor_uid,accion,responsable,nota,registrada,proxima FROM seguimientos',
      );
      await base.execute('DROP TABLE seguimientos');
      await base.execute('ALTER TABLE viejo RENAME TO seguimientos');
      await base.setVersion(13);
      await db.cerrar();
      final eventos = await repo.agendaPendiente('ana');
      expect(eventos.length, 2);
      expect(eventos.last.datos['anteriorUuid'], eventos.first.uuid);
      expect(
        (await repo.movimientos(id)).first.responsable,
        'Responsable de prueba',
      );
      expect((await subir()).movimientos, 2);
      expect(await repo.contarPendientes(), 0);
    },
  );
  test(
    'A → B → A, id ocupado, reprogramación, intervención y cierre',
    () async {
      final nueva = fecha.add(const Duration(days: 1));
      await guardar(AccionVisita.intervenir);
      await guardar(AccionVisita.reprogramar, proxima: nueva);
      expect(await repo.contarPendientes(), 4);
      expect((await subir()).movimientos, 3);
      expect(await repo.contarPendientes(), 0);
      await instalar('B');
      final ocupado = await ficha('otro');
      expect((await bajar()).movimientosInsertados, 3);
      final visita = (await repo.visitasPendientes()).single;
      expect(visita.proxima, nueva);
      expect(visita.ninoId, isNot(ocupado));
      id = visita.ninoId;
      expect((await repo.movimientos(id))[1].nota, 'Nota ficticia');
      expect((await bajar()).movimientosInsertados, 0);
      expect(await repo.agendaPendiente('ana'), isEmpty);
      expect(await repo.ultimaSubidaConfirmada('ana'), isNull);
      await guardar(AccionVisita.completar);
      expect((await subir()).movimientos, 1);
      await instalar('A');
      expect((await bajar()).movimientosInsertados, 1);
      expect(await repo.visitasPendientes(), isEmpty);
      expect((await repo.movimientos(1)).length, 4);
    },
  );
  test(
    'acuse perdido conserva pendientes y el reintento usa el mismo documento',
    () async {
      nube.perderAcuse = true;
      expect((await subir()).parcial, isTrue);
      expect(await repo.contarPendientes(), 1);
      expect(await repo.agendaPendiente('luis'), isEmpty);
      expect(await repo.agendaPendiente('local:demo'), isEmpty);
      expect((await subir()).movimientos, 1);
      expect(nube.docs.length, 2);
      expect(nube.docs.values.last.containsKey('nino_id'), isFalse);
      expect((await subir()).escriturasConfirmadas, 0);
    },
  );
  test(
    'corte, caché y cambio de sesión no reactivan una cita cancelada',
    () async {
      await guardar(AccionVisita.cancelar);
      await subir();
      await instalar('B');
      nube.corte = 1;
      expect((await bajar()).exito, isFalse);
      expect(await repo.movimientos(1), isEmpty);
      nube.corte = null;
      nube.cache = true;
      expect((await bajar()).exito, isFalse);
      expect(await repo.movimientos(1), isEmpty);
      nube.cache = false;
      nube.cambiar = true;
      expect((await bajar()).interrumpidoPorSesion, isTrue);
      expect(await repo.movimientos(1), isEmpty);
      nube.cambiar = false;
      nube.uid = 'ana';
      expect((await bajar()).movimientosInsertados, 2);
      expect(await repo.visitasPendientes(), isEmpty);
    },
  );
  test('respeta una modificación local y rechaza una autoría ajena', () async {
    await subir();
    await instalar('B');
    await bajar();
    await guardar(AccionVisita.intervenir);
    await instalar('A');
    await guardar(AccionVisita.cancelar);
    await subir();
    await instalar('B');
    expect((await bajar()).conflictos, hasLength(1));
    expect(
      (await repo.visitasPendientes()).single.accion,
      AccionVisita.intervenir,
    );
    nube.docs.values.last['promotorUid'] = 'luis';
    expect((await bajar()).requierenRevision, hasLength(1));
    expect(await repo.contarPendientes(), 1);
  });

  test(
    'dos ramas remotas no eligen una cita al azar en un teléfono nuevo',
    () async {
      await subir();
      await instalar('B');
      await bajar();
      await guardar(AccionVisita.cancelar);
      await subir();
      await instalar('A');
      await guardar(
        AccionVisita.reprogramar,
        proxima: fecha.add(const Duration(days: 2)),
      );
      await subir();
      await instalar('C');
      final resultado = await bajar();
      expect(resultado.conflictos, hasLength(1));
      expect(resultado.movimientosInsertados, 0);
      expect(await repo.visitasPendientes(), isEmpty);
    },
  );

  test('una intervención durante la subida obtiene una nueva pasada', () async {
    final estrategia = FirestoreStrategy(
      repo: repo,
      almacen: nube,
      conectividad: _Red(),
    );
    final sync = SyncManager(
      estrategia: estrategia,
      repo: repo,
      conectividad: _Red(),
    );
    await sync.cambiarCuenta('ana');
    final listo = Completer<void>();
    sync.estado.addListener(() {
      if (!listo.isCompleted &&
          !sync.estado.value.sincronizando &&
          sync.estado.value.pendientes == 0) {
        listo.complete();
      }
    });
    nube.alEscribir = () async {
      nube.alEscribir = null;
      await guardar(AccionVisita.intervenir);
      sync.agendaModificada('ana');
    };
    await sync.solicitarSincronizacion();
    await listo.future.timeout(const Duration(seconds: 4));
    expect(nube.docs.length, 3);
    expect(await repo.contarPendientes(), 0);
    await sync.detener();
  });
}
