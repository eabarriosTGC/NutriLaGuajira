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
  @override
  Future<List<Remision>> remisionesPorEvaluacion(String evaluacionUuid) async =>
      const <Remision>[];

  @override
  Future<Nino?> ninoPorId(int id) async => _nino(id);
}

class _ServicioFalso extends RemisionService {
  _ServicioFalso({this.receptores = const <ReceptorHabilitado>[]})
    : super(repo: Repositorio());

  final List<ReceptorHabilitado> receptores;
  final List<ReceptorHabilitado> remitidos = <ReceptorHabilitado>[];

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
    remitidos.add(receptor);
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

  Future<void> montar(WidgetTester tester, RemisionService servicio) async {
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
              repo: _RepoFalso(),
              servicio: servicio,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remitir-evaluacion')));
    await tester.pumpAndSettle();
  }

  testWidgets('el selector muestra el nombre y la institución del receptor', (
    tester,
  ) async {
    entrar();
    final servicio = _ServicioFalso(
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

    await montar(tester, servicio);

    expect(find.text('Luis Ipuana'), findsOneWidget);
    expect(
      find.text('IPS Uribia — ficticia · Uribia · Médico'),
      findsOneWidget,
    );

    await tester.tap(find.text('Luis Ipuana'));
    await tester.pumpAndSettle();

    expect(servicio.remitidos.single.uid, 'uid-luis');
    expect(servicio.remitidos.single.institucion, 'IPS Uribia — ficticia');
  });

  testWidgets('un receptor legado sin institución muestra solo su nombre', (
    tester,
  ) async {
    entrar();
    final servicio = _ServicioFalso(
      receptores: const <ReceptorHabilitado>[
        ReceptorHabilitado(uid: 'uid-legado', nombre: 'Receptor Legado'),
      ],
    );

    await montar(tester, servicio);

    expect(find.text('Receptor Legado'), findsOneWidget);
    expect(find.textContaining(' · '), findsNothing);
  });

  testWidgets(
    'sin receptores el aviso explica que el directorio es del piloto',
    (tester) async {
      entrar();
      await montar(tester, _ServicioFalso());

      expect(find.textContaining('directorio'), findsOneWidget);
      expect(find.textContaining('habilitarse'), findsNothing);
    },
  );
}
