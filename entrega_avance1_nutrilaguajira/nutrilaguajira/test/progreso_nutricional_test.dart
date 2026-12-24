import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/theme/semaforo.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/componentes.dart';
import 'package:nutrilaguajira/widgets/progreso_nutricional.dart';

/// Evaluación mínima: solo importa la fecha y el Z P/T para el progreso.
/// El color y la clasificación se derivan de los mismos umbrales para que el
/// fixture sea coherente con lo que la app persistiría.
Evaluacion _evaluacion({
  required int id,
  required DateTime fecha,
  required double z,
}) {
  final zona = zonaDesdeZ(z);
  return Evaluacion(
    id: id,
    ninoId: 7,
    fecha: fecha,
    edadMeses: 26,
    pesoKg: 8.8,
    tallaCm: 85,
    muacCm: 12,
    edema: false,
    zPesoTalla: z,
    clasificacion: zona.toUpperCase(),
    color: zona,
    observacion: '',
  );
}

Future<void> _montar(WidgetTester tester, List<Evaluacion> evaluaciones) async {
  tester.view.physicalSize = const Size(1000, 1200);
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
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: TarjetaProgresoNutricional(evaluaciones: evaluaciones),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Posición relativa (0..1) del centro del marcador respecto de la barra.
double _posicionRelativaMarcador(WidgetTester tester) {
  final barra = tester.getRect(find.byKey(const Key('progreso-barra')));
  final marcador = tester.getRect(find.byKey(const Key('progreso-marcador')));
  return (marcador.center.dx - barra.left) / barra.width;
}

void main() {
  group('posicionEnBarra mapea Z -4..+1 a 0.0..1.0', () {
    test('los extremos del eje caen en 0.0 y 1.0', () {
      expect(posicionEnBarra(zBarraMinimo), 0.0);
      expect(posicionEnBarra(zBarraMaximo), 1.0);
    });

    test('los cortes del semáforo caen en 0.4 (-2) y 0.6 (-1)', () {
      expect(posicionEnBarra(-2), closeTo(0.4, 1e-9));
      expect(posicionEnBarra(-1), closeTo(0.6, 1e-9));
    });

    test('la interpolación es lineal', () {
      expect(posicionEnBarra(-3), closeTo(0.2, 1e-9));
      expect(posicionEnBarra(0), closeTo(0.8, 1e-9));
    });

    test('los valores fuera de rango se clampean a 0..1', () {
      expect(posicionEnBarra(-5), 0.0);
      expect(posicionEnBarra(-9.9), 0.0);
      expect(posicionEnBarra(3), 1.0);
      expect(posicionEnBarra(99), 1.0);
    });
  });

  group('zonaDesdeZ respeta los umbrales congelados del motor', () {
    test('Z = -2,00 exacto cae en AMARILLO (no en rojo)', () {
      expect(zonaDesdeZ(-2), 'amarillo');
    });

    test('Z = -1,00 exacto cae en VERDE', () {
      expect(zonaDesdeZ(-1), 'verde');
    });

    test('-2,01 es ROJO y -1,01 es AMARILLO', () {
      expect(zonaDesdeZ(-2.01), 'rojo');
      expect(zonaDesdeZ(-1.01), 'amarillo');
    });
  });

  group('tendenciaEntre compara actual contra anterior', () {
    test('sin evaluación anterior no hay tendencia', () {
      expect(tendenciaEntre(anterior: null, actual: -2), isNull);
    });

    test('actual mayor que anterior es Z P/T subió', () {
      expect(
        tendenciaEntre(anterior: -2.5, actual: -1.5),
        TendenciaProgreso.mejorando,
      );
    });

    test('actual menor que anterior es Z P/T bajó', () {
      expect(
        tendenciaEntre(anterior: -1.5, actual: -2.5),
        TendenciaProgreso.enRiesgo,
      );
    });

    test('empate exacto es Estable', () {
      expect(
        tendenciaEntre(anterior: -2.1, actual: -2.1),
        TendenciaProgreso.estable,
      );
    });

    test('una diferencia igual a la tolerancia (0,05) es Estable', () {
      expect(
        tendenciaEntre(anterior: -2.05, actual: -2),
        TendenciaProgreso.estable,
      );
      expect(
        tendenciaEntre(anterior: -2, actual: -2.05),
        TendenciaProgreso.estable,
      );
    });

    test('una diferencia mayor a la tolerancia sí marca tendencia', () {
      expect(
        tendenciaEntre(anterior: -2.06, actual: -2),
        TendenciaProgreso.mejorando,
      );
      expect(
        tendenciaEntre(anterior: -2, actual: -2.06),
        TendenciaProgreso.enRiesgo,
      );
    });

    test('el gris de Estable no se confunde con verde ni rojo', () {
      expect(TendenciaProgreso.estable.color, isNot(Semaforo.verde));
      expect(TendenciaProgreso.estable.color, isNot(Semaforo.rojo));
      expect(TendenciaProgreso.mejorando.color, grisTendencia);
      expect(TendenciaProgreso.enRiesgo.color, grisTendencia);
    });
  });

  group('TarjetaProgresoNutricional con historial', () {
    testWidgets('actual > anterior muestra "Z P/T subió" con flecha ↗', (
      tester,
    ) async {
      await _montar(tester, [
        _evaluacion(id: 2, fecha: DateTime(2026, 3, 10), z: -1.2),
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: -2.4),
      ]);

      expect(find.text('Z P/T subió'), findsOneWidget);
      expect(find.text('↗'), findsOneWidget);
      expect(find.text('→'), findsNothing);
      expect(find.text('↘'), findsNothing);

      final flecha = tester.widget<Text>(find.text('↗'));
      expect(flecha.style?.color, grisTendencia);
    });

    testWidgets('actual < anterior muestra "Z P/T bajó" con flecha ↘', (
      tester,
    ) async {
      await _montar(tester, [
        _evaluacion(id: 2, fecha: DateTime(2026, 3, 10), z: -2.4),
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: -1.2),
      ]);

      expect(find.text('Z P/T bajó'), findsOneWidget);
      expect(find.text('↘'), findsOneWidget);
      expect(find.text('↗'), findsNothing);
      expect(find.text('→'), findsNothing);

      final flecha = tester.widget<Text>(find.text('↘'));
      expect(flecha.style?.color, grisTendencia);
    });

    testWidgets('diferencia dentro de la tolerancia muestra "Estable" con →', (
      tester,
    ) async {
      await _montar(tester, [
        _evaluacion(id: 2, fecha: DateTime(2026, 3, 10), z: -2.32),
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: -2.35),
      ]);

      expect(find.text('Z P/T estable'), findsOneWidget);
      expect(find.text('→'), findsOneWidget);
      expect(find.text('↗'), findsNothing);
      expect(find.text('↘'), findsNothing);

      final flecha = tester.widget<Text>(find.text('→'));
      expect(flecha.style?.color, TendenciaProgreso.estable.color);
    });

    testWidgets('defiende el orden: acepta el historial del más viejo al más '
        'nuevo', (tester) async {
      await _montar(tester, [
        _evaluacion(id: 9, fecha: DateTime(2026, 1, 10), z: -2.4),
        _evaluacion(id: 8, fecha: DateTime(2026, 3, 10), z: -1.2),
      ]);

      expect(find.text('Z P/T subió'), findsOneWidget);
      expect(find.text('↗'), findsOneWidget);
      // El marcador usa el Z de la evaluación MÁS RECIENTE (-1.2 -> 0.56).
      expect(_posicionRelativaMarcador(tester), closeTo(0.56, 0.01));
    });

    testWidgets('con una sola evaluación dibuja barra y marcador sin '
        'tendencia inventada', (tester) async {
      await _montar(tester, [
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: -2.4),
      ]);

      final segmentos = find.descendant(
        of: find.byKey(const Key('progreso-barra')),
        matching: find.byType(ColoredBox),
      );
      expect(segmentos, findsNWidgets(3));
      for (final segmento in segmentos.evaluate()) {
        expect(
          tester.getSize(find.byElementPredicate((e) => e == segmento)).height,
          18,
        );
      }
      expect(find.byKey(const Key('progreso-marcador')), findsOneWidget);

      // Sin flecha y sin ninguna de las tres etiquetas de tendencia.
      expect(find.text('↗'), findsNothing);
      expect(find.text('→'), findsNothing);
      expect(find.text('↘'), findsNothing);
      expect(find.text('Z P/T subió'), findsNothing);
      expect(find.text('Z P/T estable'), findsNothing);
      expect(find.text('Z P/T bajó'), findsNothing);

      expect(find.textContaining('otra medición'), findsOneWidget);
    });

    testWidgets('un Z extremo (-5) deja el marcador en el borde izquierdo, '
        'dentro de la barra', (tester) async {
      await _montar(tester, [
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: -5),
      ]);

      final posicion = _posicionRelativaMarcador(tester);
      expect(posicion, closeTo(0.0, 0.01));
      expect(posicion, inInclusiveRange(0.0, 1.0));
    });

    testWidgets('el límite (+1) deja el marcador en el borde derecho, '
        'dentro de la barra', (tester) async {
      await _montar(tester, [
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: 1),
      ]);

      final posicion = _posicionRelativaMarcador(tester);
      expect(posicion, closeTo(1.0, 0.01));
      expect(posicion, inInclusiveRange(0.0, 1.0));
    });

    testWidgets('Z +3 no se proyecta en el extremo verde de la barra', (
      tester,
    ) async {
      await _montar(tester, [
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: 3),
      ]);
      expect(find.byKey(const Key('progreso-barra')), findsNothing);
      expect(find.byKey(const Key('progreso-marcador')), findsNothing);
      expect(find.textContaining('P/T por encima de +1'), findsOneWidget);
      expect(find.text('Z P/T: 3.00'), findsOneWidget);
    });

    testWidgets('el marcador se ubica en el corte Z = -2 sin salirse de la '
        'barra', (tester) async {
      await _montar(tester, [
        _evaluacion(id: 1, fecha: DateTime(2026, 1, 10), z: -2),
      ]);

      expect(_posicionRelativaMarcador(tester), closeTo(0.4, 0.01));
    });
  });

  group('TarjetaProgresoNutricional sin historial', () {
    testWidgets('cero evaluaciones muestra PanelVacio y no lanza excepción', (
      tester,
    ) async {
      await _montar(tester, const <Evaluacion>[]);

      expect(tester.takeException(), isNull);
      expect(find.byType(PanelVacio), findsOneWidget);
      expect(find.text('Sin evaluaciones registradas'), findsOneWidget);
      expect(find.byKey(const Key('progreso-barra')), findsNothing);
      expect(find.byKey(const Key('progreso-marcador')), findsNothing);
    });
  });
}
