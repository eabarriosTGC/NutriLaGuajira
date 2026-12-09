import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/remision_service.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/remisiones_widgets.dart';

class _RepoFalso extends Repositorio {
  _RepoFalso(this.remisiones);

  List<Remision> remisiones;

  @override
  Future<List<Remision>> remisionesPorEvaluacion(String evaluacionUuid) async =>
      List<Remision>.of(remisiones);

  @override
  Future<Nino?> ninoPorId(int id) async => _nino(id);
}

class _ServicioFalso extends RemisionService {
  _ServicioFalso({this.receptores = const <ReceptorHabilitado>[]})
    : super(repo: Repositorio());

  final List<ReceptorHabilitado> receptores;
  final List<String> remitidos = <String>[];
  int reintentos = 0;
  int envios = 0;

  @override
  Future<List<ReceptorHabilitado>> listarReceptores({
    bool actualizar = true,
  }) async => receptores;

  @override
  Future<ResultadoRemisiones> crearRemision({
    required Evaluacion evaluacion,
    required Nino nino,
    required ReceptorHabilitado receptor,
    required String emisorUid,
    String? emisorNombre,
    String? origen,
  }) async {
    remitidos.add(receptor.uid);
    return const ResultadoRemisiones(
      exito: true,
      enviadas: 1,
      detalle: 'Remisión enviada.',
    );
  }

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
  Future<ResultadoRemisiones> enviarPendientesEmisor(String emisorUid) async {
    envios++;
    return const ResultadoRemisiones(
      exito: true,
      enviadas: 1,
      detalle: 'Remisiones enviadas: 1.',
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
  String? receptorNombre = 'Luis',
  String? rechazoMotivo,
  bool sincronizada = true,
}) => Remision(
  uuid: uuid,
  evaluacionUuid: 'eval-ui',
  ninoUuid: 'nino-ui',
  emisorUid: 'uid-ana',
  receptorUid: receptorUid,
  emisorNombre: 'Ana',
  receptorNombre: receptorNombre,
  estado: estado,
  rechazoMotivo: rechazoMotivo,
  creadaEn: DateTime(2026, 12, 1, 10),
  confirmadaEn: estado == EstadoRemision.recibida
      ? DateTime(2026, 12, 1, 11)
      : null,
  confirmadaPor: estado == EstadoRemision.recibida ? receptorUid : null,
  confirmadaPorNombre: estado == EstadoRemision.recibida
      ? receptorNombre
      : null,
  sincronizada: sincronizada,
  ninoNombre: 'Niño de Ana',
  comunidad: 'Ranchería UI',
  fechaEvaluacion: DateTime(2026, 12, 1, 9),
);

void main() {
  group('clasificarErrorEnvio (S3.3)', () {
    test('permission-denied es un rechazo definitivo del servidor', () {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'receptor no habilitado',
      );

      expect(clasificarErrorEnvio(error), ClasificacionEnvio.definitivo);
    });

    test('unavailable, deadline-exceeded y un error sin código son '
        'transitorios', () {
      for (final codigo in <String>['unavailable', 'deadline-exceeded']) {
        expect(
          clasificarErrorEnvio(
            FirebaseException(plugin: 'cloud_firestore', code: codigo),
          ),
          ClasificacionEnvio.transitorio,
          reason: codigo,
        );
      }
      expect(
        clasificarErrorEnvio(StateError('sin red')),
        ClasificacionEnvio.transitorio,
      );
    });

    test('el motivo del rechazo es legible e incluye el código', () {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );

      final motivo = motivoRechazoDefinitivo(error);

      expect(motivo, contains('permission-denied'));
      expect(motivo, contains('rechazó'));
    });

    test('RECHAZADA es local: el servidor nunca la publica', () {
      expect(EstadoRemision.desdeClave('RECHAZADA'), EstadoRemision.rechazada);
      expect(
        EstadoRemision.desdeServidor('PENDIENTE'),
        EstadoRemision.pendiente,
      );
      expect(EstadoRemision.desdeServidor('RECIBIDA'), EstadoRemision.recibida);
      expect(
        EstadoRemision.desdeServidor('ESTADO-FUTURO'),
        EstadoRemision.pendiente,
      );
      expect(
        EstadoRemision.desdeServidor('RECHAZADA'),
        EstadoRemision.pendiente,
        reason: 'un documento del servidor no puede declarar un rechazo local',
      );
    });
  });

  group('RemisionEvaluacionCard con rechazo (S3.2)', () {
    setUp(Sesion.cerrar);
    tearDown(Sesion.cerrar);

    void entrar() {
      Sesion.aplicar(
        ResultadoAutenticacion(
          exito: true,
          enLinea: true,
          uid: 'uid-ana',
          usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
        ),
      );
    }

    Future<void> montar(
      WidgetTester tester, {
      required _RepoFalso repo,
      required _ServicioFalso servicio,
    }) async {
      tester.view.physicalSize = const Size(1000, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: construirTema(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RemisionEvaluacionCard(
                evaluacion: _evaluacion(),
                repo: repo,
                servicio: servicio,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('muestra el motivo y las dos acciones, con «Elegir otro '
        'receptor» como principal', (tester) async {
      entrar();
      final rechazada = _remision(
        uuid: 'rem-rechazada',
        estado: EstadoRemision.rechazada,
        rechazoMotivo:
            'El servidor rechazó esta remisión (permission-denied): el '
            'destinatario ya no está habilitado para recibirla.',
      );
      await montar(
        tester,
        repo: _RepoFalso(<Remision>[rechazada]),
        servicio: _ServicioFalso(),
      );

      expect(find.text('Rechazada'), findsOneWidget);
      expect(find.textContaining('permission-denied'), findsOneWidget);
      expect(find.text('Elegir otro receptor'), findsOneWidget);
      expect(find.text('Reintentar al mismo'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is FilledButton),
        findsWidgets,
        reason: 'la acción principal va destacada',
      );
      expect(
        find.ancestor(
          of: find.text('Elegir otro receptor'),
          matching: find.byType(FilledButton),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('Reintentar al mismo'),
          matching: find.byType(OutlinedButton),
        ),
        findsOneWidget,
      );
    });

    testWidgets('«Elegir otro receptor» lista solo habilitados distintos del '
        'emisor y del destinatario original', (tester) async {
      entrar();
      final rechazada = _remision(
        uuid: 'rem-rechazada',
        estado: EstadoRemision.rechazada,
        rechazoMotivo: 'El servidor rechazó esta remisión.',
      );
      final servicio = _ServicioFalso(
        receptores: const <ReceptorHabilitado>[
          ReceptorHabilitado(uid: 'uid-ana', nombre: 'Ana Emisora'),
          ReceptorHabilitado(uid: 'uid-luis', nombre: 'Luis'),
          ReceptorHabilitado(uid: 'uid-pedro', nombre: 'Pedro'),
        ],
      );
      await montar(
        tester,
        repo: _RepoFalso(<Remision>[rechazada]),
        servicio: servicio,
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

      await tester.tap(find.text('Pedro'));
      await tester.pumpAndSettle();

      expect(servicio.remitidos, <String>['uid-pedro']);
    });

    testWidgets('«Reintentar al mismo» reabre la rechazada y la reenvía', (
      tester,
    ) async {
      entrar();
      final rechazada = _remision(
        uuid: 'rem-rechazada',
        estado: EstadoRemision.rechazada,
        rechazoMotivo: 'El servidor rechazó esta remisión.',
      );
      final servicio = _ServicioFalso();
      await montar(
        tester,
        repo: _RepoFalso(<Remision>[rechazada]),
        servicio: servicio,
      );

      await tester.tap(find.text('Reintentar al mismo'));
      await tester.pumpAndSettle();

      expect(servicio.reintentos, 1);
      expect(servicio.envios, 1);
    });

    testWidgets('un borrador offline dice que quedó guardado en el teléfono', (
      tester,
    ) async {
      entrar();
      final borrador = _remision(uuid: 'rem-borrador', sincronizada: false);
      await montar(
        tester,
        repo: _RepoFalso(<Remision>[borrador]),
        servicio: _ServicioFalso(),
      );

      expect(find.textContaining('guardado en este teléfono'), findsOneWidget);
      expect(find.textContaining('cuando haya red'), findsOneWidget);
      expect(find.text('Elegir otro receptor'), findsNothing);
    });

    testWidgets('una remisión ya entregada no ofrece cambiar de destinatario', (
      tester,
    ) async {
      entrar();
      final entregada = _remision(
        uuid: 'rem-entregada',
        estado: EstadoRemision.recibida,
      );
      await montar(
        tester,
        repo: _RepoFalso(<Remision>[entregada]),
        servicio: _ServicioFalso(),
      );

      expect(find.textContaining('fue entregada y confirmada'), findsOneWidget);
      expect(find.textContaining('confirmada por Luis'), findsOneWidget);
      expect(find.text('Elegir otro receptor'), findsNothing);
    });
  });
}
