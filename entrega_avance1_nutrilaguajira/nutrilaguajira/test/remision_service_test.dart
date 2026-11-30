import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/referencia_edad.dart';
import 'package:nutrilaguajira/data/models/referencia_who.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/remision_service.dart';
import 'package:nutrilaguajira/services/referencias_edad_loader.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _AlmacenRemisionesFalso implements AlmacenRemisiones {
  _AlmacenRemisionesFalso({
    required this.uid,
    this.disponible = true,
    Map<String, Remision>? documentos,
    List<ReceptorHabilitado>? receptores,
  }) : documentos = documentos ?? <String, Remision>{},
       receptores = receptores ?? <ReceptorHabilitado>[];

  @override
  String? uid;

  @override
  bool disponible;

  final Map<String, Remision> documentos;
  final List<ReceptorHabilitado> receptores;
  final List<String> uuidCreados = <String>[];
  int crearLlamadas = 0;
  int? cambiarUidDespuesDeCrear;
  String? nuevoUid;

  /// Evaluaciones que el "servidor" ya tiene (`promotores/{uid}/evaluaciones`).
  final Set<String> evaluacionesSubidas = <String>{};

  /// Simula que la evaluación no se puede subir (sin red o error del servidor).
  bool fallarSubidaEvaluacion = false;
  int subidasEvaluacion = 0;

  /// Simula el corte entre subir la evaluación y publicar la remisión.
  bool fallarPublicacion = false;

  /// Simula que el servidor rechazó la publicación porque el destinatario ya
  /// no está habilitado (el servidor valida el directorio en las reglas).
  bool rechazarPublicacion = false;

  /// Simula una lectura de la lista de emitidas imposible (red parcial): solo
  /// queda la lectura puntual del documento por UUID.
  bool fallarLeidaEmitidas = false;

  /// Lecturas puntuales del documento por UUID (`Source.server`).
  int lecturasPorUuid = 0;

  /// Intentos de publicación, incluidos los rechazados por el servidor.
  int intentosCreacion = 0;

  /// El servidor resuelve la fecha del acuse, igual que
  /// `FieldValue.serverTimestamp()`: el fake nunca usa el reloj del cliente.
  DateTime fechaServidor = DateTime(2026, 11, 30, 10, 7, 32);
  int acusesConFechaServidor = 0;

  @override
  Future<void> asegurarEvaluacion(Evaluacion evaluacion) async {
    subidasEvaluacion++;
    if (fallarSubidaEvaluacion) {
      throw StateError('sin red para subir la evaluación');
    }
    evaluacionesSubidas.add(evaluacion.uuid!);
  }

  @override
  Future<Remision> crearOActualizar(Remision remision) async {
    intentosCreacion++;
    if (fallarPublicacion) {
      throw StateError('corte antes de publicar la remisión');
    }
    if (rechazarPublicacion) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'el destinatario no está habilitado',
      );
    }
    crearLlamadas++;
    uuidCreados.add(remision.uuid);
    if (cambiarUidDespuesDeCrear == crearLlamadas) {
      uid = nuevoUid;
    }
    final existente = documentos[remision.uuid];
    if (existente != null) return existente;
    final guardada = remision.copyWith(sincronizada: true);
    documentos[remision.uuid] = guardada;
    return guardada;
  }

  @override
  Future<Remision?> leerRemision(String uuid) async {
    lecturasPorUuid++;
    return documentos[uuid];
  }

  @override
  Future<List<Remision>> leerAsignadas(String receptorUid) async {
    return documentos.values
        .where((remision) => remision.receptorUid == receptorUid)
        .toList();
  }

  @override
  Future<List<Remision>> leerEmitidas(String emisorUid) async {
    if (fallarLeidaEmitidas) {
      throw StateError('sin red para leer emitidas');
    }
    return documentos.values
        .where((remision) => remision.emisorUid == emisorUid)
        .toList();
  }

  @override
  Future<Remision> confirmarRecibida({
    required String uuid,
    required String receptorUid,
    required String receptorNombre,
  }) async {
    final actual = documentos[uuid];
    if (actual == null) throw StateError('no existe');
    if (actual.receptorUid != receptorUid) throw StateError('otro receptor');
    if (actual.estado == EstadoRemision.recibida) return actual;
    acusesConFechaServidor++;
    final confirmada = actual.copyWith(
      estado: EstadoRemision.recibida,
      confirmadaEn: fechaServidor,
      confirmadaPor: receptorUid,
      confirmadaPorNombre: receptorNombre,
      actualizadaEn: fechaServidor,
    );
    documentos[uuid] = confirmada;
    return confirmada;
  }

  @override
  Future<List<ReceptorHabilitado>> leerReceptores() async =>
      List<ReceptorHabilitado>.of(receptores);
}

void main() {
  late Directory temporal;
  late Repositorio repo;
  late List<ReferenciaWho> referenciasPt;
  late List<ReferenciaEdad> referenciasEdad;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    referenciasPt = ReferenciasLoader.desdeCsv(
      File('assets/who_referencia_pt.csv').readAsStringSync(),
    );
    referenciasEdad = ReferenciasEdadLoader.desdeCsv(
      File('assets/who_referencia_edad.csv').readAsStringSync(),
    );
  });

  Future<void> abrirInstalacion(String nombre, {required String autor}) async {
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: '${temporal.path}/$nombre.db',
      referencias: referenciasPt,
      referenciasEdad: referenciasEdad,
      omitirSemilla: true,
    );
    repo = Repositorio(autorActual: autor);
    await repo.contarNinos();
  }

  setUp(() async {
    temporal = await Directory.systemTemp.createTemp('remision_test_');
  });

  tearDown(() async {
    await DbNutriLaGuajira.instance.cerrar();
    if (temporal.existsSync()) {
      await temporal.delete(recursive: true);
    }
  });

  Future<(Nino, Evaluacion)> crearCaso(String autor) async {
    repo.establecerAutor(autor);
    final idNino = await repo.insertarNino(
      Nino(
        nombres: 'Ana',
        apellidos: 'Remitente',
        documento: 'REM-${DateTime.now().microsecondsSinceEpoch}',
        fechaNacimiento: DateTime(2024, 9, 15),
        sexo: 'F',
        tutor: 'Tutora',
        comunidad: 'Ranchería Remota',
      ),
    );
    final nino = (await repo.ninoPorId(idNino))!;
    final idEval = await repo.insertarEvaluacion(
      Evaluacion(
        ninoId: idNino,
        fecha: DateTime(2026, 11, 28, 10),
        edadMeses: 26,
        pesoKg: 8.8,
        tallaCm: 85,
        muacCm: 12,
        edema: true,
        zPesoTalla: -3.1,
        clasificacion: 'ROJO',
        color: 'rojo',
        observacion: 'Caso remitido.',
        autorUid: autor,
      ),
    );
    final evaluacion = (await repo.evaluacionPorId(idEval))!;
    return (nino, evaluacion);
  }

  test(
    'A/C. cola offline, envío, bandeja, acuse offline y segunda confirmación',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final receptor = const ReceptorHabilitado(
        uid: 'uid-luis',
        nombre: 'Luis',
      );
      final almacen = _AlmacenRemisionesFalso(
        uid: 'uid-luis',
        disponible: false,
      );
      final servicioAna = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 11, 30, 9),
      );

      final creada = await servicioAna.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: receptor,
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );

      expect(creada.exito, isTrue);
      expect(creada.errorRecuperable, isTrue);
      final pendiente = (await repo.remisionesEmitidas('uid-ana')).single;
      expect(pendiente.sincronizada, isFalse);
      expect(pendiente.uuid, creada.remision!.uuid);
      expect(almacen.documentos, isEmpty);

      // Simula reinicio: se reabre la misma base.
      await DbNutriLaGuajira.instance.cerrar();
      await abrirInstalacion('ana', autor: 'uid-ana');
      expect(
        (await repo.remisionesEmitidas('uid-ana')).single.uuid,
        pendiente.uuid,
      );

      // Reconecta y reintenta con el mismo UUID.
      almacen
        ..uid = 'uid-ana'
        ..disponible = true;
      final envio = await servicioAna.enviarPendientesEmisor('uid-ana');
      expect(envio.exito, isTrue);
      expect(envio.enviadas, 1);
      expect(almacen.documentos.keys, <String>{pendiente.uuid});
      expect(
        (await repo.remisionPorUuid(pendiente.uuid))!.sincronizada,
        isTrue,
      );

      // Luis en otra instalación ve solo la remisión asignada.
      await abrirInstalacion('luis', autor: 'uid-luis');
      almacen.uid = 'uid-luis';
      final servicioLuis = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 11, 30, 10),
      );
      final bandeja = await servicioLuis.actualizarBandeja('uid-luis');
      expect(bandeja.exito, isTrue);
      expect(bandeja.actualizadas, 1);
      final recibida = (await repo.remisionesRecibidas('uid-luis')).single;
      expect(recibida.evaluacionUuid, evaluacion.uuid);
      expect(recibida.ninoNombre, 'Ana Remitente');
      expect(recibida.pesoKg, 8.8);
      expect(recibida.emisorUid, 'uid-ana');
      expect(recibida.receptorUid, 'uid-luis');
      expect(recibida.recibida, isFalse);

      // Confirma sin conexión; queda pendiente y conserva la fecha.
      almacen.disponible = false;
      final acuseOffline = await servicioLuis.confirmarRecibida(
        remision: recibida,
        receptorUid: 'uid-luis',
        receptorNombre: 'Luis',
      );
      expect(acuseOffline.exito, isTrue);
      expect(acuseOffline.errorRecuperable, isTrue);
      final acuseLocal = (await repo.remisionesRecibidas('uid-luis')).single;
      expect(acuseLocal.recibida, isTrue);
      expect(acuseLocal.sincronizada, isFalse);
      final estimacionLocal = acuseLocal.confirmadaEn!;
      expect(acuseLocal.confirmadaPor, 'uid-luis');
      expect(acuseLocal.confirmadaPorNombre, 'Luis');

      // Repetir el acuse antes de sincronizar no cambia la fecha.
      final repetido = await servicioLuis.confirmarRecibida(
        remision: acuseLocal,
        receptorUid: 'uid-luis',
        receptorNombre: 'Luis',
      );
      expect(repetido.remision!.confirmadaEn, estimacionLocal);

      // Reconecta y envía la confirmación pendiente. La fecha confirmada la
      // resuelve el servidor: el reloj del teléfono era solo una estimación.
      almacen.disponible = true;
      final envioAcuse = await servicioLuis.enviarConfirmacionesPendientes(
        'uid-luis',
        receptorNombre: 'Luis',
      );
      expect(envioAcuse.confirmadas, 1);
      expect(almacen.documentos[pendiente.uuid]!.recibida, isTrue);
      expect(
        almacen.documentos[pendiente.uuid]!.confirmadaEn,
        almacen.fechaServidor,
      );
      final primeraFecha = almacen.fechaServidor;
      expect(primeraFecha, isNot(estimacionLocal));
      expect(
        (await repo.remisionesRecibidas('uid-luis')).single.confirmadaEn,
        primeraFecha,
      );

      // Ana descarga el acuse y lo conserva al reabrir.
      await abrirInstalacion('ana', autor: 'uid-ana');
      almacen.uid = 'uid-ana';
      final servicioAna2 = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 11, 30, 11),
      );
      final actualizacion = await servicioAna2.actualizarEmitidas('uid-ana');
      expect(actualizacion.exito, isTrue);
      final enAna = (await repo.remisionesEmitidas('uid-ana')).single;
      expect(enAna.recibida, isTrue);
      expect(enAna.confirmadaPorNombre, 'Luis');
      expect(enAna.confirmadaEn, primeraFecha);

      await DbNutriLaGuajira.instance.cerrar();
      await abrirInstalacion('ana', autor: 'uid-ana');
      expect(
        (await repo.remisionesEmitidas('uid-ana')).single.recibida,
        isTrue,
      );
    },
  );

  test(
    'D. una subida tardía de Ana no revierte una remisión recibida',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana');
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 11, 30, 9),
      );
      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );
      final uuid = creada.remision!.uuid;
      almacen.documentos[uuid] = almacen.documentos[uuid]!.copyWith(
        estado: EstadoRemision.recibida,
        confirmadaEn: DateTime(2026, 11, 30, 10),
        confirmadaPor: 'uid-luis',
        confirmadaPorNombre: 'Luis',
      );

      // Fuerza una copia local atrasada y reintenta.
      final db = await DbNutriLaGuajira.instance.bd;
      await db.update(
        DbNutriLaGuajira.tablaRemisiones,
        {'estado': 'PENDIENTE', 'sincronizada': 0},
        where: 'uuid = ?',
        whereArgs: [uuid],
      );
      final envio = await servicio.enviarPendientesEmisor('uid-ana');
      expect(envio.exito, isTrue);
      final local = (await repo.remisionPorUuid(uuid))!;
      expect(local.recibida, isTrue);
      expect(local.confirmadaPorNombre, 'Luis');
      expect(local.confirmadaEn, DateTime(2026, 11, 30, 10));
    },
  );

  test('E. sesión cambiada a mitad conserva la atribución de Ana', () async {
    await abrirInstalacion('ana', autor: 'uid-ana');
    final (nino1, eval1) = await crearCaso('uid-ana');
    final (nino2, eval2) = await crearCaso('uid-ana');
    final almacen = _AlmacenRemisionesFalso(uid: 'uid-luis', disponible: false);
    final servicio = RemisionService(repo: repo, almacen: almacen);
    final receptor = const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis');
    await servicio.crearRemision(
      evaluacion: eval1,
      nino: nino1,
      receptor: receptor,
      emisorUid: 'uid-ana',
      emisorNombre: 'Ana',
    );
    await servicio.crearRemision(
      evaluacion: eval2,
      nino: nino2,
      receptor: receptor,
      emisorUid: 'uid-ana',
      emisorNombre: 'Ana',
    );
    almacen
      ..uid = 'uid-ana'
      ..disponible = true
      ..cambiarUidDespuesDeCrear = 1
      ..nuevoUid = 'uid-luis';

    final resultado = await servicio.enviarPendientesEmisor('uid-ana');

    expect(resultado.exito, isFalse);
    expect(resultado.omitido, isTrue);
    expect(resultado.enviadas, 1);
    expect(await repo.remisionesPendientesEnvio('uid-ana'), hasLength(1));
    expect(almacen.crearLlamadas, 1);
  });

  test(
    'F. el receptor solo recibe su remisión, no las de otra cuenta',
    () async {
      await abrirInstalacion('luis', autor: 'uid-luis');
      final ana = Remision(
        uuid: 'rem-ana',
        evaluacionUuid: 'eval-ana',
        ninoUuid: 'nino-ana',
        emisorUid: 'uid-ana',
        receptorUid: 'uid-luis',
        emisorNombre: 'Ana',
        receptorNombre: 'Luis',
        creadaEn: DateTime(2026, 11, 30, 9),
        ninoNombre: 'Niño de Ana',
        comunidad: 'Comunidad A',
        fechaEvaluacion: DateTime(2026, 11, 29),
      );
      final otra = Remision(
        uuid: 'rem-otra',
        evaluacionUuid: 'eval-otra',
        ninoUuid: 'nino-otra',
        emisorUid: 'uid-otra',
        receptorUid: 'uid-tercero',
        emisorNombre: 'Otra',
        receptorNombre: 'Tercero',
        creadaEn: DateTime(2026, 11, 30, 9),
        ninoNombre: 'Niño ajeno',
        comunidad: 'Comunidad B',
        fechaEvaluacion: DateTime(2026, 11, 30),
      );
      final almacen = _AlmacenRemisionesFalso(
        uid: 'uid-luis',
        documentos: <String, Remision>{
          ana.uuid: ana.copyWith(sincronizada: true),
          otra.uuid: otra.copyWith(sincronizada: true),
        },
      );
      final servicio = RemisionService(repo: repo, almacen: almacen);

      final bandeja = await servicio.actualizarBandeja('uid-luis');

      expect(bandeja.actualizadas, 1);
      final recibidas = await repo.remisionesRecibidas('uid-luis');
      expect(recibidas, hasLength(1));
      expect(recibidas.single.uuid, 'rem-ana');
      expect(await repo.remisionPorUuid('rem-otra'), isNull);
    },
  );

  test(
    'G. el directorio del servidor llega a la caché con institución',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final almacen = _AlmacenRemisionesFalso(
        uid: 'uid-ana',
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(
            uid: 'uid-luis',
            nombre: 'Luis Ipuana',
            institucion: 'IPS Uribia — ficticia',
            municipio: 'Uribia',
            cargo: 'Médico',
          ),
        ],
      );
      final servicio = RemisionService(repo: repo, almacen: almacen);

      final remotos = await servicio.listarReceptores();
      expect(remotos.single.institucion, 'IPS Uribia — ficticia');

      // Sin red, la caché local conserva los datos del directorio.
      almacen.disponible = false;
      final cacheados = await servicio.listarReceptores();
      expect(cacheados, hasLength(1));
      expect(cacheados.single.nombre, 'Luis Ipuana');
      expect(cacheados.single.institucion, 'IPS Uribia — ficticia');
      expect(cacheados.single.municipio, 'Uribia');
      expect(cacheados.single.cargo, 'Médico');
      expect(cacheados.single.etiquetaSecundaria, contains('IPS Uribia'));
    },
  );

  test('H. no publica la remisión si la evaluación no se pudo subir', () async {
    await abrirInstalacion('ana', autor: 'uid-ana');
    final (nino, evaluacion) = await crearCaso('uid-ana');
    final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
      ..fallarSubidaEvaluacion = true;
    final servicio = RemisionService(
      repo: repo,
      almacen: almacen,
      ahora: () => DateTime(2026, 12, 1, 9),
    );

    final resultado = await servicio.crearRemision(
      evaluacion: evaluacion,
      nino: nino,
      receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
      emisorUid: 'uid-ana',
      emisorNombre: 'Ana',
    );

    expect(resultado.exito, isTrue);
    expect(resultado.errorRecuperable, isTrue);
    expect(resultado.detalle, contains('evaluación'));
    expect(almacen.crearLlamadas, 0);
    expect(almacen.documentos, isEmpty);
    final borrador = (await repo.remisionesEmitidas('uid-ana')).single;
    expect(borrador.uuid, resultado.remision!.uuid);
    expect(borrador.sincronizada, isFalse);
    expect(
      (await repo.evaluacionPorUuid(evaluacion.uuid!))!.sincronizado,
      isFalse,
    );
  });

  test(
    'I. publica sin volver a subir una evaluación que ya está en el servidor',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      await repo.marcarSincronizados(
        autorUid: 'uid-ana',
        evaluaciones: <int>[evaluacion.id!],
      );
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
        ..fallarSubidaEvaluacion = true;
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );

      final resultado = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );

      expect(resultado.enviadas, 1, reason: resultado.detalle);
      expect(almacen.subidasEvaluacion, 0);
      expect(almacen.crearLlamadas, 1);
      expect(almacen.documentos.keys, <String>{resultado.remision!.uuid});
    },
  );

  test(
    'J. sube la evaluación pendiente antes de publicar la remisión',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana');
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );

      final resultado = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );

      expect(resultado.enviadas, 1, reason: resultado.detalle);
      expect(almacen.subidasEvaluacion, 1);
      expect(almacen.evaluacionesSubidas, <String>{evaluacion.uuid!});
      expect(
        (await repo.evaluacionPorUuid(evaluacion.uuid!))!.sincronizado,
        isTrue,
      );
      expect(almacen.documentos.keys, <String>{resultado.remision!.uuid});
    },
  );

  test('K. corte tras subir la evaluación: el reintento publica una sola remisión', () async {
    await abrirInstalacion('ana', autor: 'uid-ana');
    final (nino, evaluacion) = await crearCaso('uid-ana');
    final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
      ..fallarPublicacion = true;
    final servicio = RemisionService(
      repo: repo,
      almacen: almacen,
      ahora: () => DateTime(2026, 12, 1, 9),
    );

    final corte = await servicio.crearRemision(
      evaluacion: evaluacion,
      nino: nino,
      receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
      emisorUid: 'uid-ana',
      emisorNombre: 'Ana',
    );
    final uuid = corte.remision!.uuid;
    expect(corte.errorRecuperable, isTrue);
    expect(almacen.evaluacionesSubidas, <String>{evaluacion.uuid!});
    expect(almacen.documentos, isEmpty);
    expect(
      (await repo.evaluacionPorUuid(evaluacion.uuid!))!.sincronizado,
      isTrue,
    );

    // El reintento detecta la evaluación ya subida y publica solo la remisión.
    almacen
      ..fallarPublicacion = false
      ..fallarSubidaEvaluacion = true;
    final reintento = await servicio.enviarPendientesEmisor('uid-ana');

    expect(reintento.exito, isTrue, reason: reintento.detalle);
    expect(reintento.enviadas, 1, reason: reintento.detalle);
    expect(almacen.subidasEvaluacion, 1);
    expect(almacen.documentos.keys, <String>{uuid});
    expect(almacen.uuidCreados, <String>[uuid]);
    expect((await repo.remisionPorUuid(uuid))!.sincronizada, isTrue);
  });

  test(
    'L. corte tras publicar: el reintento reconcilia por UUID sin re-publicar',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana');
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );
      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );
      final uuid = creada.remision!.uuid;
      expect(almacen.documentos.keys, <String>{uuid});

      // El proceso murió después de publicar y antes de marcar la fila local.
      final db = await DbNutriLaGuajira.instance.bd;
      await db.update(
        DbNutriLaGuajira.tablaRemisiones,
        <String, Object?>{'sincronizada': 0},
        where: 'uuid = ?',
        whereArgs: <Object?>[uuid],
      );
      expect((await repo.remisionPorUuid(uuid))!.sincronizada, isFalse);

      final publicacionesAntes = almacen.crearLlamadas;
      final reintento = await servicio.enviarPendientesEmisor('uid-ana');

      expect(reintento.exito, isTrue, reason: reintento.detalle);
      expect(reintento.enviadas, 1, reason: reintento.detalle);
      expect(almacen.crearLlamadas, publicacionesAntes);
      expect(almacen.documentos.keys, <String>{uuid});
      final local = (await repo.remisionPorUuid(uuid))!;
      expect(local.sincronizada, isTrue);
      expect(local.receptorUid, 'uid-luis');
      expect(almacen.documentos[uuid]!.receptorUid, 'uid-luis');
    },
  );

  test(
    'M. el acuse usa la fecha del servidor y no el reloj del teléfono',
    () async {
      await abrirInstalacion('luis', autor: 'uid-luis');
      final remota = Remision(
        uuid: 'rem-k',
        evaluacionUuid: 'eval-k',
        ninoUuid: 'nino-k',
        emisorUid: 'uid-ana',
        receptorUid: 'uid-luis',
        emisorNombre: 'Ana',
        receptorNombre: 'Luis',
        creadaEn: DateTime(2026, 11, 30, 9),
        ninoNombre: 'Niño Remitido',
        comunidad: 'Comunidad K',
        fechaEvaluacion: DateTime(2026, 11, 29),
      );
      final almacen =
          _AlmacenRemisionesFalso(
              uid: 'uid-luis',
              documentos: <String, Remision>{
                remota.uuid: remota.copyWith(sincronizada: true),
              },
            )
            // El servidor resolvió la marca un poco después del reloj del teléfono:
            // si se conservara la estimación local, esta prueba fallaría.
            ..fechaServidor = DateTime(2026, 12, 1, 10, 0, 4);
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 10),
      );
      await servicio.actualizarBandeja('uid-luis');
      final recibida = (await repo.remisionesRecibidas('uid-luis')).single;

      final acuse = await servicio.confirmarRecibida(
        remision: recibida,
        receptorUid: 'uid-luis',
        receptorNombre: 'Luis',
      );

      expect(acuse.exito, isTrue, reason: acuse.detalle);
      expect(almacen.acusesConFechaServidor, 1);
      expect(
        almacen.documentos[remota.uuid]!.confirmadaEn,
        almacen.fechaServidor,
      );
      final local = (await repo.remisionesRecibidas('uid-luis')).single;
      expect(
        local.confirmadaEn,
        almacen.fechaServidor,
        reason: 'la fecha confirmada la resuelve el servidor, no el teléfono',
      );
      expect(local.sincronizada, isTrue);
    },
  );

  test(
    'N. sin red la remisión queda de borrador local y la cola la conserva',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
        ..fallarPublicacion = true;
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );

      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );

      // S3.1: el borrador se guarda en el teléfono, sin escrituras remotas y
      // con un texto que lo dice.
      expect(creada.exito, isTrue);
      expect(creada.errorRecuperable, isTrue);
      expect(creada.detalle, contains('este teléfono'));
      expect(almacen.documentos, isEmpty);
      final uuid = creada.remision!.uuid;
      final borrador = (await repo.remisionPorUuid(uuid))!;
      expect(borrador.estado, EstadoRemision.pendiente);
      expect(borrador.sincronizada, isFalse);
      expect(borrador.rechazoMotivo, isNull);
      expect(await repo.remisionesPendientesEnvio('uid-ana'), hasLength(1));

      // Un fallo sin código es transitorio: nunca se marca RECHAZADA.
      await servicio.enviarPendientesEmisor('uid-ana');
      final trasIntento = (await repo.remisionPorUuid(uuid))!;
      expect(trasIntento.estado, EstadoRemision.pendiente);
      expect(trasIntento.rechazoMotivo, isNull);
      expect(await repo.remisionesPendientesEnvio('uid-ana'), hasLength(1));
    },
  );

  test(
    'O. receptor deshabilitado: rechazo local con motivo y borrador conservado',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
        ..rechazarPublicacion = true;
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );

      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );
      final uuid = creada.remision!.uuid;

      expect(creada.exito, isTrue);
      expect(creada.detalle, contains('rechaz'));
      final local = (await repo.remisionPorUuid(uuid))!;
      expect(local.estado, EstadoRemision.rechazada);
      expect(local.rechazoMotivo, isNotNull);
      expect(local.rechazoMotivo, contains('permission-denied'));
      expect(local.rechazoMotivo, contains('habilitad'));
      expect(local.sincronizada, isFalse);
      // El rechazo es local: el servidor nunca tuvo el documento.
      expect(almacen.documentos, isEmpty);
      // S3.2: el borrador se conserva y sigue visible en «Emitidas por mí».
      final emitidas = await repo.remisionesEmitidas('uid-ana');
      expect(emitidas, hasLength(1));
      expect(emitidas.single.uuid, uuid);
      expect(emitidas.single.ninoNombre, 'Ana Remitente');
      // S3.3: la cola no la reintenta automáticamente.
      expect(await repo.remisionesPendientesEnvio('uid-ana'), isEmpty);
    },
  );

  test('P. tras un rechazo, dos envíos de la cola no crean nada', () async {
    await abrirInstalacion('ana', autor: 'uid-ana');
    final (nino, evaluacion) = await crearCaso('uid-ana');
    final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
      ..rechazarPublicacion = true;
    final servicio = RemisionService(
      repo: repo,
      almacen: almacen,
      ahora: () => DateTime(2026, 12, 1, 9),
    );
    final creada = await servicio.crearRemision(
      evaluacion: evaluacion,
      nino: nino,
      receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
      emisorUid: 'uid-ana',
      emisorNombre: 'Ana',
    );
    expect(
      (await repo.remisionPorUuid(creada.remision!.uuid))!.estado,
      EstadoRemision.rechazada,
    );
    final intentosAntes = almacen.intentosCreacion;

    final primero = await servicio.enviarPendientesEmisor('uid-ana');
    final segundo = await servicio.enviarPendientesEmisor('uid-ana');

    expect(primero.enviadas, 0);
    expect(segundo.enviadas, 0);
    expect(almacen.intentosCreacion, intentosAntes);
    expect(almacen.documentos, isEmpty);
    final local = (await repo.remisionPorUuid(creada.remision!.uuid))!;
    expect(local.estado, EstadoRemision.rechazada);
    expect(local.rechazoMotivo, isNotNull);
  });

  test(
    'Q. respuesta perdida en el primer envío: reconcilia por UUID sin crear',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(
        uid: 'uid-luis',
        disponible: false,
      );
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );
      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );
      final uuid = creada.remision!.uuid;
      expect(almacen.documentos, isEmpty);

      // El servidor ya aceptó la remisión y la respuesta se perdió antes de
      // marcar la fila local. Solo se puede leer el documento puntualmente.
      almacen.documentos[uuid] = creada.remision!.copyWith(sincronizada: true);
      almacen
        ..uid = 'uid-ana'
        ..disponible = true
        ..fallarLeidaEmitidas = true;

      final envio = await servicio.enviarPendientesEmisor('uid-ana');

      expect(envio.exito, isTrue, reason: envio.detalle);
      expect(envio.reconciliadas, 1, reason: envio.detalle);
      expect(envio.enviadas, 1, reason: envio.detalle);
      expect(almacen.lecturasPorUuid, greaterThanOrEqualTo(1));
      expect(almacen.intentosCreacion, 0);
      expect(almacen.crearLlamadas, 0);
      final local = (await repo.remisionPorUuid(uuid))!;
      expect(local.sincronizada, isTrue);
      expect(local.estado, EstadoRemision.pendiente);
      expect(local.receptorUid, 'uid-luis');
      expect(almacen.documentos[uuid]!.receptorUid, 'uid-luis');
      expect(await repo.remisionesPendientesEnvio('uid-ana'), isEmpty);
    },
  );

  test(
    'R. reintentarRemision limpia el motivo y devuelve la fila a la cola',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana')
        ..rechazarPublicacion = true;
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );
      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );
      final uuid = creada.remision!.uuid;
      expect(
        (await repo.remisionPorUuid(uuid))!.estado,
        EstadoRemision.rechazada,
      );
      expect(await repo.remisionesPendientesEnvio('uid-ana'), isEmpty);

      final reintento = await servicio.reintentarRemision(uuid);

      expect(reintento.exito, isTrue, reason: reintento.detalle);
      final reabierta = (await repo.remisionPorUuid(uuid))!;
      expect(reabierta.estado, EstadoRemision.pendiente);
      expect(reabierta.rechazoMotivo, isNull);
      expect(reabierta.sincronizada, isFalse);
      expect(reabierta.receptorUid, 'uid-luis');
      final cola = await repo.remisionesPendientesEnvio('uid-ana');
      expect(cola, hasLength(1));
      expect(cola.single.uuid, uuid);

      // Con el destinatario habilitado de nuevo, el envío sí se publica.
      almacen.rechazarPublicacion = false;
      final envio = await servicio.enviarPendientesEmisor('uid-ana');
      expect(envio.enviadas, 1, reason: envio.detalle);
      expect(almacen.documentos.keys, <String>{uuid});
    },
  );

  test(
    'S. elegir otro receptor crea otra remisión sin tocar la de Luis (S3.5)',
    () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(uid: 'uid-ana');
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );
      final aLuis = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );
      final uuidLuis = aLuis.remision!.uuid;

      // Luis confirma la suya.
      almacen.documentos[uuidLuis] = almacen.documentos[uuidLuis]!.copyWith(
        estado: EstadoRemision.recibida,
        confirmadaEn: DateTime(2026, 12, 1, 10),
        confirmadaPor: 'uid-luis',
        confirmadaPorNombre: 'Luis',
      );
      await servicio.actualizarEmitidas('uid-ana');
      expect((await repo.remisionPorUuid(uuidLuis))!.recibida, isTrue);

      final aPedro = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(uid: 'uid-pedro', nombre: 'Pedro'),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );

      expect(aPedro.enviadas, 1, reason: aPedro.detalle);
      expect(aPedro.remision!.uuid, isNot(uuidLuis));
      expect(aPedro.remision!.receptorUid, 'uid-pedro');
      final emitidas = await repo.remisionesEmitidas('uid-ana');
      expect(emitidas, hasLength(2));
      final luisLocal = (await repo.remisionPorUuid(uuidLuis))!;
      expect(luisLocal.receptorUid, 'uid-luis');
      expect(luisLocal.recibida, isTrue);
      expect(luisLocal.confirmadaPorNombre, 'Luis');
      expect(almacen.documentos, hasLength(2));
      expect(almacen.documentos[uuidLuis]!.receptorUid, 'uid-luis');
      expect(
        almacen.uuidCreados,
        containsAll(<String>[uuidLuis, aPedro.remision!.uuid]),
      );
    },
  );
}
