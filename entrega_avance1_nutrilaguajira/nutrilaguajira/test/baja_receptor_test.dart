import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/referencia_edad.dart';
import 'package:nutrilaguajira/data/models/referencia_who.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/remisiones_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/remision_service.dart';
import 'package:nutrilaguajira/services/referencias_edad_loader.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// S4.1–S4.3: alcance de una baja de receptor.
///
/// Política fijada en `POLITICA_BAJA_REMISIONES.md`: dar de baja significa
/// **dejar de recibir remisiones nuevas**, y **no** perder el acceso a las ya
/// recibidas. Estas pruebas impiden que la política se erosione.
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

  /// Directorio **vigente** del servidor: quien fue dado de baja ya no
  /// aparece (sea porque se borró el documento o porque quedó `activo: false`,
  /// que la consulta del servidor filtra).
  final List<ReceptorHabilitado> receptores;

  /// Simula que el servidor rechazó la publicación porque el destinatario ya
  /// no está habilitado (S2.1 en las reglas).
  bool rechazarPublicacion = false;
  int intentosCreacion = 0;
  int crearLlamadas = 0;

  /// El servidor sella el acuse con `request.time`, nunca con el reloj del
  /// teléfono (S2.3).
  DateTime fechaServidor = DateTime(2026, 12, 1, 10, 0, 4);
  int acusesConFechaServidor = 0;

  @override
  Future<void> asegurarEvaluacion(Evaluacion evaluacion) async {}

  @override
  Future<Remision> crearOActualizar(Remision remision) async {
    intentosCreacion++;
    if (rechazarPublicacion) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'el destinatario no está habilitado',
      );
    }
    crearLlamadas++;
    final existente = documentos[remision.uuid];
    if (existente != null) return existente;
    final guardada = remision.copyWith(sincronizada: true);
    documentos[remision.uuid] = guardada;
    return guardada;
  }

  @override
  Future<Remision?> leerRemision(String uuid) async => documentos[uuid];

  @override
  Future<List<Remision>> leerAsignadas(String receptorUid) async => documentos
      .values
      .where((remision) => remision.receptorUid == receptorUid)
      .toList();

  @override
  Future<List<Remision>> leerEmitidas(String emisorUid) async => documentos
      .values
      .where((remision) => remision.emisorUid == emisorUid)
      .toList();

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

Remision _remision({
  required String uuid,
  String receptorUid = 'uid-luis',
  String receptorNombre = 'Luis',
  EstadoRemision estado = EstadoRemision.pendiente,
  DateTime? confirmadaEn,
  bool sincronizada = true,
}) => Remision(
  uuid: uuid,
  evaluacionUuid: 'eval-$uuid',
  ninoUuid: 'nino-$uuid',
  emisorUid: 'uid-ana',
  receptorUid: receptorUid,
  emisorNombre: 'Ana',
  receptorNombre: receptorNombre,
  estado: estado,
  creadaEn: DateTime(2026, 12, 1, 9),
  confirmadaEn: confirmadaEn,
  confirmadaPor: confirmadaEn == null ? null : receptorUid,
  confirmadaPorNombre: confirmadaEn == null ? null : receptorNombre,
  sincronizada: sincronizada,
  ninoNombre: 'Niño Remitido',
  comunidad: 'Ranchería Baja',
  fechaEvaluacion: DateTime(2026, 11, 29),
  edadMeses: 26,
  pesoKg: 8.8,
  tallaCm: 85,
  muacCm: 12,
  edema: true,
  clasificacion: 'ROJO',
  color: 'rojo',
  observacion: 'Caso que sigue abierto tras la baja.',
);

// ---------------------------------------------------------------------------
// Widget: bandeja y selector con la cuenta ya fuera del directorio
// ---------------------------------------------------------------------------

class _RepoWidgetFalso extends Repositorio {
  _RepoWidgetFalso({
    this.recibidas = const <Remision>[],
    this.emitidas = const <Remision>[],
  });

  final List<Remision> recibidas;
  final List<Remision> emitidas;

  @override
  Future<List<Remision>> remisionesRecibidas(String receptorUid) async =>
      List<Remision>.of(recibidas);

  @override
  Future<List<Remision>> remisionesEmitidas(String emisorUid) async =>
      List<Remision>.of(emitidas);

  @override
  Future<List<Remision>> remisionesPorEvaluacion(String evaluacionUuid) async =>
      const <Remision>[];

  @override
  Future<Evaluacion?> evaluacionPorUuid(String uuid) async => _evaluacion();

  @override
  Future<Nino?> ninoPorId(int id) async => _nino(id);
}

class _ServicioWidgetFalso extends RemisionService {
  _ServicioWidgetFalso({this.receptores = const <ReceptorHabilitado>[]})
    : super(repo: Repositorio());

  final List<ReceptorHabilitado> receptores;
  int confirmaciones = 0;
  int creaciones = 0;
  String? ultimoReceptor;

  @override
  Future<ResultadoRemisiones> enviarPendientesEmisor(String emisorUid) async =>
      const ResultadoRemisiones(exito: true, detalle: 'Sin pendientes.');

  @override
  Future<ResultadoRemisiones> enviarConfirmacionesPendientes(
    String receptorUid, {
    required String receptorNombre,
  }) async => const ResultadoRemisiones(exito: true, detalle: 'Sin acuses.');

  @override
  Future<ResultadoRemisiones> actualizarBandeja(String receptorUid) async =>
      const ResultadoRemisiones(exito: true, detalle: 'Bandeja lista.');

  @override
  Future<ResultadoRemisiones> actualizarEmitidas(String emisorUid) async =>
      const ResultadoRemisiones(exito: true, detalle: 'Emitidas listas.');

  @override
  Future<ResultadoRemisiones> confirmarRecibida({
    required Remision remision,
    required String receptorUid,
    required String receptorNombre,
  }) async {
    confirmaciones++;
    return ResultadoRemisiones(
      exito: true,
      confirmadas: 1,
      remision: remision,
      detalle: 'Recepción confirmada.',
    );
  }

  @override
  Future<List<ReceptorHabilitado>> listarReceptores({
    bool actualizar = true,
  }) async => receptores;

  @override
  Future<ResultadoRemisiones> reintentarRemision(String uuid) async =>
      const ResultadoRemisiones(exito: true, detalle: 'Se reintentará.');

  @override
  Future<ResultadoRemisiones> crearRemision({
    required Evaluacion evaluacion,
    required Nino nino,
    required ReceptorHabilitado receptor,
    required String emisorUid,
    String? emisorNombre,
    String? origen,
  }) async {
    creaciones++;
    ultimoReceptor = receptor.uid;
    return const ResultadoRemisiones(
      exito: true,
      enviadas: 1,
      detalle: 'Remisión enviada.',
    );
  }
}

Nino _nino(int id) => Nino(
  id: id,
  nombres: 'Ana',
  apellidos: 'Remitente',
  documento: 'UI-${id.toString()}',
  fechaNacimiento: DateTime(2024, 9, 15),
  sexo: 'F',
  tutor: 'Tutora',
  comunidad: 'Ranchería UI',
  uuid: 'nino-ui',
  autorUid: 'uid-ana',
);

Evaluacion _evaluacion() => Evaluacion(
  id: 4,
  ninoId: 7,
  fecha: DateTime(2026, 12, 1, 9),
  edadMeses: 26,
  pesoKg: 8.8,
  tallaCm: 85,
  muacCm: 12,
  edema: true,
  zPesoTalla: -3.1,
  clasificacion: 'ROJO',
  color: 'rojo',
  observacion: 'Caso UI.',
  uuid: 'eval-ui',
  ninoUuid: 'nino-ui',
  autorUid: 'uid-ana',
);

void main() {
  group('S4.1/S4.2 — la baja no revoca lo ya recibido', () {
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

    setUp(() async {
      temporal = await Directory.systemTemp.createTemp('baja_test_');
    });

    tearDown(() async {
      await DbNutriLaGuajira.instance.cerrar();
      if (temporal.existsSync()) {
        await temporal.delete(recursive: true);
      }
    });

    Future<void> abrirInstalacion(
      String nombre, {
      required String autor,
    }) async {
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: '${temporal.path}/$nombre.db',
        referencias: referenciasPt,
        referenciasEdad: referenciasEdad,
        omitirSemilla: true,
      );
      repo = Repositorio(autorActual: autor);
      await repo.contarNinos();
    }

    Future<(Nino, Evaluacion)> crearCaso(String autor) async {
      repo.establecerAutor(autor);
      final idNino = await repo.insertarNino(
        Nino(
          nombres: 'Ana',
          apellidos: 'Remitente',
          documento: 'BAJA-${DateTime.now().microsecondsSinceEpoch}',
          fechaNacimiento: DateTime(2024, 9, 15),
          sexo: 'F',
          tutor: 'Tutora',
          comunidad: 'Ranchería Baja',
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

    /// Teléfono de Luis **después** de la baja: su `uid` ya no está en el
    /// directorio vigente, pero el servidor conserva sus remisiones.
    _AlmacenRemisionesFalso almacenDeLuisSinDirectorio() {
      final pendiente = _remision(uuid: 'rem-pendiente');
      final historica = _remision(
        uuid: 'rem-historica',
        estado: EstadoRemision.recibida,
        confirmadaEn: DateTime(2026, 11, 30, 8, 15),
      );
      return _AlmacenRemisionesFalso(
        uid: 'uid-luis',
        disponible: true,
        documentos: <String, Remision>{
          pendiente.uuid: pendiente,
          historica.uuid: historica,
        },
        // La baja es la ausencia del directorio vigente.
        receptores: const <ReceptorHabilitado>[],
      );
    }

    test(
      'un receptor dado de baja sigue leyendo su bandeja y su histórico',
      () async {
        await abrirInstalacion('luis', autor: 'uid-luis');
        final almacen = almacenDeLuisSinDirectorio();
        final servicio = RemisionService(
          repo: repo,
          almacen: almacen,
          ahora: () => DateTime(2026, 12, 1, 10),
        );

        // El directorio ya no lo ofrece...
        expect(await servicio.listarReceptores(), isEmpty);

        // ...pero la bandeja se actualiza igual: la lectura no depende de
        // `activo`.
        final bandeja = await servicio.actualizarBandeja('uid-luis');
        expect(bandeja.exito, isTrue, reason: bandeja.detalle);
        expect(bandeja.actualizadas, 2, reason: bandeja.detalle);

        final recibidas = await repo.remisionesRecibidas('uid-luis');
        expect(recibidas, hasLength(2));
        final historica = recibidas.firstWhere(
          (remision) => remision.uuid == 'rem-historica',
        );
        expect(historica.estado, EstadoRemision.recibida);
        expect(historica.confirmadaPor, 'uid-luis');
        expect(historica.confirmadaEn, DateTime(2026, 11, 30, 8, 15));
      },
    );

    test('un receptor dado de baja puede acusar una pendiente', () async {
      await abrirInstalacion('luis', autor: 'uid-luis');
      final almacen = almacenDeLuisSinDirectorio();
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 10),
      );
      expect(await servicio.listarReceptores(), isEmpty);
      await servicio.actualizarBandeja('uid-luis');
      final pendiente = (await repo.remisionesRecibidas('uid-luis'))
          .firstWhere((remision) => remision.uuid == 'rem-pendiente');

      final acuse = await servicio.confirmarRecibida(
        remision: pendiente,
        receptorUid: 'uid-luis',
        receptorNombre: 'Luis',
      );

      expect(acuse.exito, isTrue, reason: acuse.detalle);
      expect(acuse.confirmadas, 1, reason: acuse.detalle);
      expect(almacen.acusesConFechaServidor, 1);
      expect(
        almacen.documentos['rem-pendiente']!.estado,
        EstadoRemision.recibida,
        reason: 'el acuse se registró en el servidor',
      );
      final local = (await repo.remisionesRecibidas('uid-luis'))
          .firstWhere((remision) => remision.uuid == 'rem-pendiente');
      expect(local.estado, EstadoRemision.recibida);
      expect(local.confirmadaPor, 'uid-luis');
      expect(local.confirmadaEn, almacen.fechaServidor);
    });

    test('la baja no borra la copia local: el snapshot clínico sigue en el teléfono', () async {
      await abrirInstalacion('luis', autor: 'uid-luis');
      final almacen = almacenDeLuisSinDirectorio();
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 10),
      );
      await servicio.actualizarBandeja('uid-luis');

      // Se ejerce la baja renovando el directorio vigente sin su uid.
      await repo.guardarReceptores(const <ReceptorHabilitado>[]);

      expect(await repo.listarReceptores(), isEmpty);
      final conservadas = await repo.remisionesRecibidas('uid-luis');
      expect(conservadas, hasLength(2));
      final pendiente = conservadas.firstWhere(
        (remision) => remision.uuid == 'rem-pendiente',
      );
      // S4.2: el snapshot del niño descargado no se purga.
      expect(pendiente.ninoNombre, 'Niño Remitido');
      expect(pendiente.comunidad, 'Ranchería Baja');
      expect(pendiente.clasificacion, 'ROJO');
      expect(pendiente.pesoKg, 8.8);
      expect(pendiente.tallaCm, 85);
      expect(pendiente.muacCm, 12);
      expect(pendiente.observacion, contains('sigue abierto'));
      // La baja tampoco reescribe el estado de la remisión.
      expect(pendiente.estado, EstadoRemision.pendiente);
      expect(pendiente.sincronizada, isTrue);
    });

    test('el servidor rechaza remitir a quien fue dado de baja y el borrador '
        'queda RECHAZADA sin cambiar de destinatario', () async {
      await abrirInstalacion('ana', autor: 'uid-ana');
      final (nino, evaluacion) = await crearCaso('uid-ana');
      final almacen = _AlmacenRemisionesFalso(
        uid: 'uid-ana',
        // El directorio vigente ya no tiene al receptor dado de baja: la
        // regla `receptorHabilitado()` del `create` niega la escritura.
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(
            uid: 'uid-pedro',
            nombre: 'Pedro',
            institucion: 'IPS Piloto — ficticia',
          ),
        ],
      )..rechazarPublicacion = true;
      final servicio = RemisionService(
        repo: repo,
        almacen: almacen,
        ahora: () => DateTime(2026, 12, 1, 9),
      );

      final creada = await servicio.crearRemision(
        evaluacion: evaluacion,
        nino: nino,
        receptor: const ReceptorHabilitado(
          uid: 'uid-luis',
          nombre: 'Luis',
          institucion: 'IPS Piloto — ficticia',
        ),
        emisorUid: 'uid-ana',
        emisorNombre: 'Ana',
      );

      expect(creada.exito, isTrue);
      expect(creada.rechazadas, 1, reason: creada.detalle);
      expect(creada.detalle, contains('permission-denied'));
      // El servidor nunca tuvo el documento y el borrador se conserva.
      expect(almacen.documentos, isEmpty);
      final uuid = creada.remision!.uuid;
      final local = (await repo.remisionPorUuid(uuid))!;
      expect(local.estado, EstadoRemision.rechazada);
      expect(local.rechazoMotivo, contains('permission-denied'));
      expect(local.rechazoMotivo, contains('habilitad'));
      expect(local.receptorUid, 'uid-luis');
      expect(local.sincronizada, isFalse);
      // S3.3: la cola no reintenta un rechazo definitivo.
      expect(await repo.remisionesPendientesEnvio('uid-ana'), isEmpty);
    });

    testWidgets('la bandeja sigue visible y se puede acusar sin estar en el '
        'directorio', (tester) async {
      final recibida = _remision(
        uuid: 'rem-bandeja',
        estado: EstadoRemision.recibida,
        confirmadaEn: DateTime(2026, 11, 30, 8, 15),
      );
      final pendiente = _remision(uuid: 'rem-pendiente');
      final repoFalso = _RepoWidgetFalso(
        recibidas: <Remision>[pendiente, recibida],
      );
      // El servicio no ofrece a Luis: fue dado de baja del directorio.
      final servicio = _ServicioWidgetFalso(
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(
            uid: 'uid-pedro',
            nombre: 'Pedro',
            institucion: 'IPS Piloto — ficticia',
          ),
        ],
      );
      Sesion.aplicar(
        ResultadoAutenticacion(
          exito: true,
          enLinea: true,
          uid: 'uid-luis',
          usuario: Usuario(
            usuario: 'luis@test.local',
            clave: '',
            nombre: 'Luis',
          ),
        ),
      );
      addTearDown(Sesion.cerrar);

      await _montarPantalla(
        tester,
        RemisionesScreen(repo: repoFalso, servicio: servicio),
      );

      // La bandeja no se esconde por no estar habilitado (S4.1).
      expect(find.text('Recibidas'), findsOneWidget);
      expect(find.byKey(const Key('remision-rem-pendiente')), findsOneWidget);
      expect(find.byKey(const Key('remision-rem-bandeja')), findsOneWidget);

      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar-rem-pendiente')));
      await tester.pumpAndSettle();
      expect(servicio.confirmaciones, 1);
    });
  });

  group('S4.1 — el selector no ofrece a quien fue dado de baja', () {
    setUp(Sesion.cerrar);
    tearDown(Sesion.cerrar);

    testWidgets('un receptor con activo:false no aparece al elegir otro '
        'receptor', (tester) async {
      Sesion.aplicar(
        ResultadoAutenticacion(
          exito: true,
          enLinea: true,
          uid: 'uid-ana',
          usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
        ),
      );
      final rechazada = _remision(
        uuid: 'rem-rechazada',
        estado: EstadoRemision.rechazada,
        sincronizada: false,
      );
      final servicio = _ServicioWidgetFalso(
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(uid: 'uid-ana', nombre: 'Ana Emisora'),
          // Fixture de la baja: el documento sigue, con `activo: false`.
          ReceptorHabilitado(
            uid: 'uid-luis',
            nombre: 'Luis Ipuana',
            institucion: 'IPS Piloto — ficticia',
            activo: false,
          ),
          ReceptorHabilitado(
            uid: 'uid-pedro',
            nombre: 'Pedro',
            institucion: 'IPS Piloto — ficticia',
          ),
        ],
      );

      await _montarPantalla(
        tester,
        RemisionesScreen(
          repo: _RepoWidgetFalso(emitidas: <Remision>[rechazada]),
          servicio: servicio,
        ),
      );

      await tester.tap(find.text('Elegir otro receptor'));
      await tester.pumpAndSettle();

      expect(find.byType(SimpleDialogOption), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Pedro'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Luis Ipuana'),
        ),
        findsNothing,
      );

      await tester.tap(find.text('Pedro'));
      await tester.pumpAndSettle();
      expect(servicio.ultimoReceptor, 'uid-pedro');
    });

    testWidgets('sin receptores vigentes el selector avisa que el directorio '
        'está vacío', (tester) async {
      Sesion.aplicar(
        ResultadoAutenticacion(
          exito: true,
          enLinea: true,
          uid: 'uid-ana',
          usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
        ),
      );
      final rechazada = _remision(
        uuid: 'rem-rechazada',
        estado: EstadoRemision.rechazada,
        sincronizada: false,
      );
      // Toda la lista está dada de baja: no hay a quién remitir.
      final servicio = _ServicioWidgetFalso(
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis', activo: false),
        ],
      );

      await _montarPantalla(
        tester,
        RemisionesScreen(
          repo: _RepoWidgetFalso(emitidas: <Remision>[rechazada]),
          servicio: servicio,
        ),
      );

      await tester.tap(find.text('Elegir otro receptor'));
      await tester.pumpAndSettle();

      expect(find.byType(SimpleDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(servicio.creaciones, 0);
    });
  });
}

Future<void> _montarPantalla(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(1000, 2200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(theme: construirTema(Brightness.light), home: home),
  );
  await tester.pumpAndSettle();
}
