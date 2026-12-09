import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/alerta_pendiente.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/nino_detalle_screen.dart';
import 'package:nutrilaguajira/theme/tema.dart';

final Nino _nino = Nino(
  id: 7,
  nombres: 'José Ángel',
  apellidos: 'Epieyú Uriana',
  documento: 'TI-1001',
  fechaNacimiento: DateTime(2024, 9, 15),
  sexo: 'M',
  tutor: 'María Uriana',
  comunidad: 'Ranchería El Cardón',
  createdAt: DateTime(2026, 1, 1),
);

Evaluacion _evaluacion(int id) => Evaluacion(
  id: id,
  ninoId: 7,
  fecha: DateTime(2026, 11, 21, 10, id),
  edadMeses: 26,
  pesoKg: 8.8,
  tallaCm: 85,
  muacCm: 12,
  edema: false,
  zPesoTalla: -2.27,
  zTallaEdad: -1.4,
  zPesoEdad: -1.1,
  clasificacion: 'ROJO',
  color: 'rojo',
  observacion: 'ok',
  ninoNombre: 'José Ángel Epieyú Uriana',
  comunidad: 'Ranchería El Cardón',
);

class _RepoFichaFalso extends Repositorio {
  _RepoFichaFalso({this.evaluaciones, this.error, this.nino});

  final List<Evaluacion>? evaluaciones;
  final Object? error;
  final Nino? nino;
  int consultasNino = 0;

  @override
  Future<List<Evaluacion>> historial({int? ninoId}) async {
    if (error != null) throw error!;
    return evaluaciones ?? <Evaluacion>[];
  }

  @override
  Future<List<AlertaPendiente>> alertasPorInfante(int idInfante) async =>
      const <AlertaPendiente>[];

  @override
  Future<Nino?> ninoPorId(int id) async {
    consultasNino++;
    return nino ?? _nino;
  }

  @override
  Future<List<Remision>> remisionesPorNino(
    String ninoUuid, {
    String? emisorUid,
  }) async => <Remision>[
    Remision(
      uuid: 'rem-1',
      evaluacionUuid: 'eval-1',
      ninoUuid: ninoUuid,
      emisorUid: emisorUid ?? 'uid-ana',
      receptorUid: 'uid-luis',
      creadaEn: DateTime(2026, 12, 6, 10),
      estado: EstadoRemision.pendiente,
      sincronizada: false,
      ninoNombre: 'José Ángel Epieyú Uriana',
      comunidad: 'Ranchería El Cardón',
      fechaEvaluacion: DateTime(2026, 12, 6, 10),
    ),
  ];
}

void main() {
  testWidgets(
    'actualizar el estado de una remisión recarga la ficha sin excepción',
    (tester) async {
      // Regresión: `setState(() => _futuro = _cargar())` devolvía el Future de
      // la asignación y Flutter abortaba con "setState() callback argument
      // returned a Future", dejando la ficha con los datos viejos.
      final conRemision = Nino(
        id: 7,
        uuid: 'nino-uuid-1',
        autorUid: 'uid-ana',
        nombres: 'José Ángel',
        apellidos: 'Epieyú Uriana',
        documento: 'TI-1001',
        fechaNacimiento: DateTime(2024, 9, 15),
        sexo: 'M',
        tutor: 'María Uriana',
        comunidad: 'Ranchería El Cardón',
        createdAt: DateTime(2026, 1, 1),
      );
      final repo = _RepoFichaFalso(
        evaluaciones: [_evaluacion(1)],
        nino: conRemision,
      );
      // Superficie alta: la tarjeta de remisiones vive abajo y la lista
      // construye sus hijos de forma perezosa.
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: NinoDetalleScreen(nino: conRemision, repo: repo),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.consultasNino, 1);

      final actualizar = find.byTooltip('Actualizar estado');
      expect(actualizar, findsOneWidget);
      await tester.tap(actualizar);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        repo.consultasNino,
        2,
        reason: 'la ficha tiene que volver a leer el niño desde la base',
      );
    },
  );

  testWidgets(
    'nueva medición abre campos vacíos y cancelar conserva la ficha',
    (tester) async {
      final repo = _RepoFichaFalso(
        evaluaciones: [_evaluacion(1), _evaluacion(2)],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: NinoDetalleScreen(nino: _nino, repo: repo),
        ),
      );
      await tester.pumpAndSettle();
      final nueva = find.text('Nueva medición');
      await tester.ensureVisible(nueva);
      await tester.tap(nueva);
      await tester.pumpAndSettle();
      for (final key in ['campo-peso', 'campo-talla', 'campo-muac']) {
        final campo = find.byKey(Key(key));
        await tester.ensureVisible(campo);
        final editable = find.descendant(
          of: campo,
          matching: find.byType(EditableText),
        );
        expect(tester.widget<EditableText>(editable).controller.text, isEmpty);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Ficha del niño'), findsOneWidget);
      expect(repo.evaluaciones, hasLength(2));
      expect(find.text('Visita guardada en este teléfono'), findsNothing);
    },
  );

  testWidgets('la ficha muestra el nombre del niño y los tres bloques', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: NinoDetalleScreen(
          nino: _nino,
          repo: _RepoFichaFalso(evaluaciones: [_evaluacion(1)]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Cabecera: nombre completo, edad, comunidad y sexo.
    expect(find.text('José Ángel Epieyú Uriana'), findsOneWidget);
    expect(find.textContaining('meses'), findsWidgets);
    expect(find.text('Ranchería El Cardón'), findsOneWidget);
    expect(find.text('Masculino'), findsOneWidget);

    // Los tres bloques compuestos en orden: progreso, evolución y timeline.
    expect(find.text('Progreso nutricional'), findsOneWidget);
    expect(find.text('Ver evolución'), findsOneWidget);
    expect(find.text('Línea de tiempo'), findsOneWidget);
  });

  testWidgets('la ficha sin tamizajes muestra el estado vacío', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: NinoDetalleScreen(nino: _nino, repo: _RepoFichaFalso()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sin tamizajes todavía'), findsOneWidget);
    expect(find.text('Progreso nutricional'), findsNothing);
  });

  testWidgets('la ficha informa cuando no se puede leer la base local', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: NinoDetalleScreen(
          nino: _nino,
          repo: _RepoFichaFalso(error: StateError('base bloqueada')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No se pudo leer la ficha del niño'), findsOneWidget);
  });
}
