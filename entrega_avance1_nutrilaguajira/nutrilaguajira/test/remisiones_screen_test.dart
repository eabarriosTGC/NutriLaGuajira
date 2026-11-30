import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/remisiones_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/remision_service.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/remisiones_widgets.dart';

class _RepoFalso extends Repositorio {
  _RepoFalso({this.recibidas = const [], this.emitidas = const []});

  List<Remision> recibidas;
  List<Remision> emitidas;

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

class _ServicioFalso extends RemisionService {
  _ServicioFalso({
    this.receptores = const <ReceptorHabilitado>[
      ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
    ],
  }) : super(repo: Repositorio());

  final List<ReceptorHabilitado> receptores;
  int confirmaciones = 0;
  int creaciones = 0;
  int reintentos = 0;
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
  Future<ResultadoRemisiones> reintentarRemision(String uuid) async {
    reintentos++;
    return const ResultadoRemisiones(
      exito: true,
      pendientes: 1,
      detalle: 'Se reintentará al mismo receptor.',
    );
  }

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
    final remision = Remision(
      uuid: 'rem-nueva',
      evaluacionUuid: evaluacion.uuid!,
      ninoUuid: nino.uuid!,
      emisorUid: emisorUid,
      receptorUid: receptor.uid,
      emisorNombre: emisorNombre,
      receptorNombre: receptor.nombre,
      creadaEn: DateTime(2026, 12, 1, 10),
      ninoNombre: nino.nombreCompleto,
      comunidad: nino.comunidad,
      fechaEvaluacion: evaluacion.fecha,
    );
    return ResultadoRemisiones(
      exito: true,
      enviadas: 1,
      remision: remision,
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

Remision _remision({
  required String uuid,
  EstadoRemision estado = EstadoRemision.pendiente,
  String receptorUid = 'uid-luis',
  String? rechazoMotivo,
  bool sincronizada = true,
}) => Remision(
  uuid: uuid,
  evaluacionUuid: 'eval-ui',
  ninoUuid: 'nino-ui',
  emisorUid: 'uid-ana',
  receptorUid: receptorUid,
  emisorNombre: 'Ana',
  receptorNombre: 'Luis',
  estado: estado,
  rechazoMotivo: rechazoMotivo,
  creadaEn: DateTime(2026, 12, 1, 10),
  confirmadaEn: estado == EstadoRemision.recibida
      ? DateTime(2026, 12, 1, 11)
      : null,
  confirmadaPor: estado == EstadoRemision.recibida ? 'uid-luis' : null,
  confirmadaPorNombre: estado == EstadoRemision.recibida ? 'Luis' : null,
  sincronizada: sincronizada,
  ninoNombre: 'Niño de Ana',
  comunidad: 'Ranchería UI',
  fechaEvaluacion: DateTime(2026, 12, 1, 9),
);

void main() {
  setUp(Sesion.cerrar);
  tearDown(Sesion.cerrar);

  void entrar({String uid = 'uid-luis'}) {
    Sesion.aplicar(
      ResultadoAutenticacion(
        exito: true,
        enLinea: true,
        uid: uid,
        usuario: Usuario(
          usuario: '$uid@test.local',
          clave: '',
          nombre: uid == 'uid-luis' ? 'Luis' : 'Ana',
        ),
      ),
    );
  }

  Future<void> montar(WidgetTester tester, Widget home) async {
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

  testWidgets('la bandeja muestra la remisión asignada y permite confirmar', (
    tester,
  ) async {
    entrar();
    final repo = _RepoFalso(recibidas: [_remision(uuid: 'rem-recibida')]);
    final servicio = _ServicioFalso();
    await montar(tester, RemisionesScreen(repo: repo, servicio: servicio));

    expect(find.text('Niño de Ana'), findsOneWidget);
    expect(find.text('Recibida'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmar-rem-recibida')));
    await tester.pumpAndSettle();
    expect(servicio.confirmaciones, 1);
  });

  testWidgets('la bandeja muestra el acuse en las remisiones emitidas', (
    tester,
  ) async {
    entrar(uid: 'uid-ana');
    final repo = _RepoFalso(
      emitidas: [_remision(uuid: 'rem-ana', estado: EstadoRemision.recibida)],
    );
    await montar(
      tester,
      RemisionesScreen(repo: repo, servicio: _ServicioFalso()),
    );

    expect(find.text('Emitidas por mí'), findsOneWidget);
    expect(find.text('Recibida'), findsOneWidget);
    expect(find.textContaining('confirmada por Luis'), findsOneWidget);
  });

  testWidgets('Ana puede remitir una evaluación a un receptor habilitado', (
    tester,
  ) async {
    entrar(uid: 'uid-ana');
    final servicio = _ServicioFalso();
    await montar(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: RemisionEvaluacionCard(
            evaluacion: _evaluacion(),
            repo: _RepoFalso(),
            servicio: servicio,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('remitir-evaluacion')));
    await tester.pumpAndSettle();
    expect(find.text('Luis'), findsOneWidget);
    await tester.tap(find.text('Luis'));
    await tester.pumpAndSettle();

    expect(servicio.creaciones, 1);
  });

  testWidgets(
    'una remisión rechazada se conserva con su motivo y ofrece otro receptor',
    (tester) async {
      entrar(uid: 'uid-ana');
      final rechazada = _remision(
        uuid: 'rem-rechazada',
        estado: EstadoRemision.rechazada,
        rechazoMotivo:
            'El servidor rechazó esta remisión (permission-denied): el '
            'destinatario ya no está habilitado para recibirla.',
        sincronizada: false,
      );
      final repo = _RepoFalso(emitidas: <Remision>[rechazada]);
      final servicio = _ServicioFalso(
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(uid: 'uid-ana', nombre: 'Ana Emisora'),
          ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
          ReceptorHabilitado(uid: 'uid-pedro', nombre: 'Pedro'),
        ],
      );
      await montar(tester, RemisionesScreen(repo: repo, servicio: servicio));

      // S3.2: el borrador sigue visible en «Emitidas por mí» con su motivo.
      expect(find.text('Emitidas por mí'), findsOneWidget);
      expect(find.text('Rechazada'), findsOneWidget);
      expect(find.textContaining('permission-denied'), findsOneWidget);

      // La acción principal elegida es «Elegir otro receptor», que lista solo
      // habilitados distintos del emisor y del destinatario original.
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

      await tester.tap(find.text('Pedro'));
      await tester.pumpAndSettle();

      expect(servicio.creaciones, 1);
      expect(servicio.ultimoReceptor, 'uid-pedro');
    },
  );

  testWidgets('«Reintentar al mismo» reabre la rechazada y reintenta la cola', (
    tester,
  ) async {
    entrar(uid: 'uid-ana');
    final rechazada = _remision(
      uuid: 'rem-rechazada',
      estado: EstadoRemision.rechazada,
      rechazoMotivo: 'El servidor rechazó esta remisión.',
      sincronizada: false,
    );
    final servicio = _ServicioFalso();
    await montar(
      tester,
      RemisionesScreen(
        repo: _RepoFalso(emitidas: <Remision>[rechazada]),
        servicio: servicio,
      ),
    );

    await tester.tap(find.text('Reintentar al mismo'));
    await tester.pumpAndSettle();

    expect(servicio.reintentos, 1);
  });
}
