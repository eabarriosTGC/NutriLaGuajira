import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/curva_referencia.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/evolucion_nino_screen.dart';
import 'package:nutrilaguajira/theme/semaforo.dart';
import 'package:nutrilaguajira/theme/tema.dart';

/// Pruebas del gráfico de evolución (S1.2, S1.3, S1.5 y S1.6).
///
/// Se usa un `Repositorio` falso en vez de una base sqflite real: la pantalla
/// solo consume `historial(ninoId:)` y `curvasReferencia(indice:, sexo:)`, y
/// lo que hay que verificar aquí es el árbol de widgets y los datos que recibe
/// `LineChart`. El acceso real a `who_curvas_referencia` ya está cubierto por
/// `db_migracion_test.dart` y `referencias_edad_test.dart`.
///
/// No se comparan píxeles ni capturas: se leen los datos del `LineChart`
/// (`minX`, `maxX`, `lineBarsData`, pintor de puntos), que es estable.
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

/// Curvas Talla/Edad de niño (percentiles OMS aproximados, 0 a 60 meses).
const List<CurvaReferencia> _curvasTallaEdad = <CurvaReferencia>[
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 0,
    p3: 46.3,
    p50: 49.9,
    p97: 53.4,
  ),
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 12,
    p3: 71.0,
    p50: 75.7,
    p97: 80.5,
  ),
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 24,
    p3: 81.0,
    p50: 87.1,
    p97: 93.2,
  ),
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 36,
    p3: 88.7,
    p50: 96.1,
    p97: 103.5,
  ),
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 48,
    p3: 94.9,
    p50: 103.3,
    p97: 111.7,
  ),
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 60,
    p3: 100.7,
    p50: 110.0,
    p97: 119.2,
  ),
];

/// Curvas Talla/Edad recortadas a 12 meses: el niño (26 meses) las supera.
const List<CurvaReferencia> _curvasTallaEdadCortas = <CurvaReferencia>[
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 0,
    p3: 46.3,
    p50: 49.9,
    p97: 53.4,
  ),
  CurvaReferencia(
    indice: 'talla_edad',
    sexo: 'M',
    edadMeses: 12,
    p3: 71.0,
    p50: 75.7,
    p97: 80.5,
  ),
];

const List<CurvaReferencia> _curvasPesoEdad = <CurvaReferencia>[
  CurvaReferencia(
    indice: 'peso_edad',
    sexo: 'M',
    edadMeses: 0,
    p3: 2.5,
    p50: 3.3,
    p97: 4.4,
  ),
  CurvaReferencia(
    indice: 'peso_edad',
    sexo: 'M',
    edadMeses: 12,
    p3: 7.7,
    p50: 9.6,
    p97: 12.0,
  ),
  CurvaReferencia(
    indice: 'peso_edad',
    sexo: 'M',
    edadMeses: 24,
    p3: 9.7,
    p50: 12.2,
    p97: 15.3,
  ),
];

/// Evaluación de 20 meses (verde) y de 26 meses (rojo), como las devuelve
/// `historial`: la más reciente primero.
Evaluacion _evaluacion({
  required int id,
  required int edadMeses,
  required double pesoKg,
  required double tallaCm,
  required String color,
}) => Evaluacion(
  id: id,
  ninoId: 7,
  fecha: DateTime(2026, 11, 21, 10, id),
  edadMeses: edadMeses,
  pesoKg: pesoKg,
  tallaCm: tallaCm,
  muacCm: 13,
  edema: false,
  zPesoTalla: -1.2,
  zTallaEdad: -1.0,
  zPesoEdad: -0.9,
  clasificacion: color.toUpperCase(),
  color: color,
  observacion: 'ok',
  ninoNombre: 'José Ángel Epieyú Uriana',
  comunidad: 'Ranchería El Cardón',
);

final List<Evaluacion> _evaluaciones = <Evaluacion>[
  _evaluacion(id: 2, edadMeses: 26, pesoKg: 10.4, tallaCm: 85, color: 'rojo'),
  _evaluacion(id: 1, edadMeses: 20, pesoKg: 9.5, tallaCm: 80, color: 'verde'),
];

class _RepoEvolucionFalso extends Repositorio {
  _RepoEvolucionFalso({
    this.evaluaciones = const <Evaluacion>[],
    this.curvas = const <String, List<CurvaReferencia>>{},
    this.error,
  });

  final List<Evaluacion> evaluaciones;
  final Map<String, List<CurvaReferencia>> curvas;
  final Object? error;

  /// Consultas recibidas ('indice:sexo'), para comprobar el sexo del niño.
  final List<String> consultas = <String>[];

  @override
  Future<List<Evaluacion>> historial({int? ninoId}) async {
    if (error != null) throw error!;
    return evaluaciones;
  }

  @override
  Future<List<CurvaReferencia>> curvasReferencia({
    required String indice,
    required String sexo,
  }) async {
    if (error != null) throw error!;
    consultas.add('$indice:$sexo');
    return curvas[indice] ?? const <CurvaReferencia>[];
  }
}

Future<void> _montar(
  WidgetTester tester,
  Repositorio repo, {
  Size tamano = const Size(1000, 2200),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MaterialApp(
      theme: construirTema(Brightness.light),
      home: EvolucionNinoScreen(nino: _nino, repo: repo),
    ),
  );
  await tester.pumpAndSettle();
}

LineChartData _datos(WidgetTester tester) =>
    tester.widget<LineChart>(find.byType(LineChart)).data;

void main() {
  testWidgets('la pantalla monta con el selector de los tres indicadores', (
    tester,
  ) async {
    await _montar(
      tester,
      _RepoEvolucionFalso(
        evaluaciones: _evaluaciones,
        curvas: {'talla_edad': _curvasTallaEdad},
      ),
    );

    expect(find.text('Talla/Edad'), findsOneWidget);
    expect(find.text('Peso/Edad'), findsOneWidget);
    expect(find.text('Peso/Talla'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin evaluaciones muestra el estado vacío y no lanza', (
    tester,
  ) async {
    await _montar(
      tester,
      _RepoEvolucionFalso(curvas: {'talla_edad': _curvasTallaEdad}),
    );

    expect(find.text('Sin tamizajes para graficar'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'con evaluaciones y curvas dibuja las tres curvas y los puntos del niño',
    (tester) async {
      final repo = _RepoEvolucionFalso(
        evaluaciones: _evaluaciones,
        curvas: {'talla_edad': _curvasTallaEdad, 'peso_edad': _curvasPesoEdad},
      );
      await _montar(tester, repo);

      // La consulta usa el índice y el sexo reales del niño.
      expect(repo.consultas.first, 'talla_edad:M');

      final datos = _datos(tester);

      // Tres curvas de referencia (P3, P50 y P97) + la serie del niño.
      expect(datos.lineBarsData.length, 4);
      final seriesCurvas = datos.lineBarsData
          .where((serie) => serie.spots.length == _curvasTallaEdad.length)
          .toList();
      expect(seriesCurvas.length, 3);
      for (final serie in seriesCurvas) {
        expect(serie.isCurved, isTrue);
      }

      // Eje X = edad en meses; el eje llega hasta la edad máxima del niño.
      final serieNino = datos.lineBarsData.singleWhere(
        (serie) => serie.spots.length == _evaluaciones.length,
      );
      expect(serieNino.spots.map((spot) => spot.x), <double>[20, 26]);
      expect(datos.maxX, greaterThanOrEqualTo(26));
      expect(datos.minX, lessThanOrEqualTo(20));

      // Eje Y = talla en cm, con margen sobre los datos del niño.
      expect(datos.minY, lessThanOrEqualTo(80));
      expect(datos.maxY, greaterThanOrEqualTo(85));

      // Cada punto usa el color del semáforo de su propia evaluación.
      final colores = <Color>[
        for (var i = 0; i < _evaluaciones.length; i++)
          (serieNino.dotData.getDotPainter(
            serieNino.spots[i],
            0,
            serieNino,
            i,
          ) as FlDotCirclePainter).color,
      ];
      expect(colores, <Color>[Semaforo.verde, Semaforo.rojo]);

      final globo = datos.lineTouchData.touchTooltipData.getTooltipItems([
        LineBarSpot(serieNino, 3, serieNino.spots.first),
      ]).single!;
      expect(globo.text, contains('9.5 kg'));
      expect(globo.text, contains('VERDE'));
      final lista = find.text('Ver mediciones por fecha');
      await tester.ensureVisible(lista);
      await tester.tap(lista);
      await tester.pumpAndSettle();
      expect(find.textContaining('10.4 kg'), findsOneWidget);

      // Leyenda y procedencia de las curvas.
      expect(find.text('P3'), findsOneWidget);
      expect(find.text('P50'), findsOneWidget);
      expect(find.text('P97'), findsOneWidget);
      expect(find.textContaining('OMS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'el eje X se extiende hasta la edad del niño si supera la curva',
    (tester) async {
      await _montar(
        tester,
        _RepoEvolucionFalso(
          evaluaciones: _evaluaciones,
          curvas: {'talla_edad': _curvasTallaEdadCortas},
        ),
      );

      final datos = _datos(tester);
      expect(datos.maxX, greaterThanOrEqualTo(26));
      expect(datos.minX, lessThanOrEqualTo(0));
    },
  );

  testWidgets('el modo Peso/Talla avisa que no hay curvas de referencia', (
    tester,
  ) async {
    await _montar(
      tester,
      _RepoEvolucionFalso(
        evaluaciones: _evaluaciones,
        curvas: {'talla_edad': _curvasTallaEdad},
      ),
    );

    await tester.tap(find.text('Peso/Talla'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Sin curvas de referencia para Peso/Talla'),
      findsOneWidget,
    );

    // Solo los puntos del niño: eje X = talla (cm), eje Y = peso (kg).
    final datos = _datos(tester);
    expect(datos.lineBarsData.length, 1);
    expect(datos.lineBarsData.single.barWidth, 0);
    expect(datos.lineBarsData.single.spots, <FlSpot>[
      const FlSpot(80, 9.5),
      const FlSpot(85, 10.4),
    ]);
    expect(datos.maxX, greaterThanOrEqualTo(85));
    expect(tester.takeException(), isNull);
  });

  testWidgets('no desborda en una pantalla angosta de campo', (tester) async {
    await _montar(
      tester,
      _RepoEvolucionFalso(
        evaluaciones: _evaluaciones,
        curvas: {'talla_edad': _curvasTallaEdad},
      ),
      tamano: const Size(360, 640),
    );

    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un error de carga se informa sin romper la pantalla', (
    tester,
  ) async {
    await _montar(
      tester,
      _RepoEvolucionFalso(error: StateError('base bloqueada')),
    );

    expect(find.text('No se pudo cargar la evolución'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
