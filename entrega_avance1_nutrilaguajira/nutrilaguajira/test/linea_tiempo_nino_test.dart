import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/alerta_pendiente.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/componentes.dart';
import 'package:nutrilaguajira/widgets/linea_tiempo_nino.dart';

/// Evaluación mínima para el timeline: solo importan fecha, peso y Z P/T.
Evaluacion _evaluacion({
  int? id,
  required DateTime fecha,
  double pesoKg = 8.8,
  double z = -2.27,
  String color = 'rojo',
  String clasificacion = 'ROJO',
}) => Evaluacion(
  id: id,
  ninoId: 7,
  fecha: fecha,
  edadMeses: 26,
  pesoKg: pesoKg,
  tallaCm: 85,
  muacCm: 12,
  edema: false,
  zPesoTalla: z,
  clasificacion: clasificacion,
  color: color,
  observacion: '',
);

AlertaPendiente _alerta({
  int? id,
  required DateTime fechaCreacion,
  EstadoAlerta estado = EstadoAlerta.pendiente,
  DateTime? fechaEnvio,
  String severidad = 'ROJO',
}) => AlertaPendiente(
  id: id,
  idInfante: 7,
  idEvaluacion: 1,
  severidad: severidad,
  fechaCreacion: fechaCreacion,
  estado: estado,
  mensaje: 'NutriLaGuajira - ALERTA DESNUTRICION AGUDA',
  fechaEnvio: fechaEnvio,
);

Future<void> _montar(
  WidgetTester tester, {
  required List<Evaluacion> evaluaciones,
  required List<AlertaPendiente> alertas,
}) async {
  tester.view.physicalSize = const Size(1000, 2400);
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
          child: LineaTiempoNino(evaluaciones: evaluaciones, alertas: alertas),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('fusionarYOrdenar', () {
    test('mezcla evaluaciones y alertas del más reciente al más antiguo', () {
      final eventos = fusionarYOrdenar(
        evaluaciones: [
          _evaluacion(id: 1, fecha: DateTime(2026, 1, 10, 9)),
          _evaluacion(id: 2, fecha: DateTime(2026, 3, 15, 11)),
        ],
        alertas: [_alerta(id: 1, fechaCreacion: DateTime(2026, 2, 1, 8, 30))],
      );

      expect(eventos, hasLength(3));
      expect(eventos.map((evento) => evento.tipo).toList(), [
        TipoEventoTimeline.tamizaje,
        TipoEventoTimeline.alerta,
        TipoEventoTimeline.tamizaje,
      ]);
      expect(eventos.first.fecha, DateTime(2026, 3, 15, 11));
      expect(eventos.last.fecha, DateTime(2026, 1, 10, 9));
      for (var i = 1; i < eventos.length; i++) {
        expect(
          eventos[i - 1].fecha.isAfter(eventos[i].fecha) ||
              eventos[i - 1].fecha.isAtSameMomentAs(eventos[i].fecha),
          isTrue,
          reason: 'El timeline debe ir del más reciente al más antiguo',
        );
      }
    });

    test('la nota del tamizaje incluye el peso y el Z', () {
      final eventos = fusionarYOrdenar(
        evaluaciones: [_evaluacion(id: 1, fecha: DateTime(2026, 1, 10, 9))],
        alertas: const [],
      );

      expect(eventos, hasLength(1));
      final tamizaje = eventos.single;
      expect(tamizaje.tipo, TipoEventoTimeline.tamizaje);
      expect(tamizaje.nota, contains('Peso 8.80 kg'));
      expect(tamizaje.nota, contains('Z: -2.27'));
      expect(tamizaje.colorSemaforo, 'rojo');
      expect(tamizaje.etiquetaSemaforo, 'ROJO');
    });

    test('la nota de la alerta muestra la severidad y el estado', () {
      final eventos = fusionarYOrdenar(
        evaluaciones: const [],
        alertas: [
          _alerta(
            id: 1,
            fechaCreacion: DateTime(2026, 2, 1, 8, 30),
            estado: EstadoAlerta.pendiente,
          ),
        ],
      );

      final alerta = eventos.single;
      expect(alerta.tipo, TipoEventoTimeline.alerta);
      expect(alerta.nota, contains('ROJO'));
      expect(alerta.nota, contains('Pendiente'));
      expect(alerta.fecha, DateTime(2026, 2, 1, 8, 30));
      expect(alerta.colorSemaforo, 'rojo');
    });

    test('solo registra cambios de estado que existen en los datos', () {
      // Alerta todavía pendiente: no hay cambio de estado que mostrar.
      final pendientes = fusionarYOrdenar(
        evaluaciones: const [],
        alertas: [
          _alerta(
            id: 1,
            fechaCreacion: DateTime(2026, 2, 1, 8, 30),
            estado: EstadoAlerta.pendiente,
          ),
        ],
      );
      expect(pendientes, hasLength(1));
      expect(
        pendientes.where((e) => e.tipo == TipoEventoTimeline.cambioEstado),
        isEmpty,
      );

      // Alerta ya enviada: el envío es el cambio de estado registrado.
      final enviada = fusionarYOrdenar(
        evaluaciones: const [],
        alertas: [
          _alerta(
            id: 2,
            fechaCreacion: DateTime(2026, 2, 1, 8, 30),
            estado: EstadoAlerta.enviada,
            fechaEnvio: DateTime(2026, 2, 1, 8, 45),
          ),
        ],
      );
      expect(enviada, hasLength(2));
      final cambio = enviada.firstWhere(
        (e) => e.tipo == TipoEventoTimeline.cambioEstado,
      );
      expect(cambio.fecha, DateTime(2026, 2, 1, 8, 45));
      expect(cambio.nota, contains('Enviada'));
    });
  });

  group('LineaTiempoNino', () {
    testWidgets('sin eventos muestra el panel vacío', (tester) async {
      await _montar(tester, evaluaciones: const [], alertas: const []);

      expect(find.byType(PanelVacio), findsOneWidget);
      expect(find.text('Línea de tiempo'), findsOneWidget);
    });

    testWidgets('dibuja los eventos en orden vertical descendente', (
      tester,
    ) async {
      await _montar(
        tester,
        evaluaciones: [
          _evaluacion(id: 1, fecha: DateTime(2026, 1, 10, 9)),
          _evaluacion(id: 2, fecha: DateTime(2026, 3, 15, 11)),
        ],
        alertas: [_alerta(id: 1, fechaCreacion: DateTime(2026, 2, 1, 8, 30))],
      );

      expect(find.text('Tamizaje'), findsNWidgets(2));
      expect(find.text('Alerta SMS'), findsOneWidget);
      expect(find.textContaining('Peso 8.80 kg'), findsNWidgets(2));
      expect(find.textContaining('Severidad: ROJO'), findsOneWidget);
      expect(find.byType(ChipSemaforo), findsNWidgets(3));

      final masReciente = tester.getTopLeft(find.text('15/03/2026 11:00'));
      final intermedio = tester.getTopLeft(find.text('01/02/2026 08:30'));
      final masAntiguo = tester.getTopLeft(find.text('10/01/2026 09:00'));

      expect(masReciente.dy, lessThan(intermedio.dy));
      expect(intermedio.dy, lessThan(masAntiguo.dy));
    });

    testWidgets('funciona con una sola fuente de eventos', (tester) async {
      // Solo evaluaciones.
      await _montar(
        tester,
        evaluaciones: [_evaluacion(id: 1, fecha: DateTime(2026, 1, 10, 9))],
        alertas: const [],
      );
      expect(find.text('Tamizaje'), findsOneWidget);
      expect(find.text('Alerta SMS'), findsNothing);

      // Solo alertas.
      await _montar(
        tester,
        evaluaciones: const [],
        alertas: [_alerta(id: 1, fechaCreacion: DateTime(2026, 2, 1, 8, 30))],
      );
      expect(find.text('Alerta SMS'), findsOneWidget);
      expect(find.text('Tamizaje'), findsNothing);
    });
  });
}
