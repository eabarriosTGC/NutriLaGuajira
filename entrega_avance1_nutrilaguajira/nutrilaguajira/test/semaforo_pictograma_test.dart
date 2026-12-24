import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/semaforo_pictograma.dart';

/// S7.1-S7.3: el semáforo nutricional muestra un pictograma grande y un texto
/// claro en negrita legible a plena luz del día.
void main() {
  /// Estilo realmente resuelto del `Text` (ya fusionado con el `DefaultTextStyle`
  /// del árbol), no solo lo que declara el widget.
  TextStyle estiloResuelto(WidgetTester tester, String texto) {
    final parrafo = tester.renderObject<RenderParagraph>(find.text(texto));
    return parrafo.text.style!;
  }

  Future<void> montar(
    WidgetTester tester, {
    required String claveColor,
    required String etiqueta,
    bool compacto = false,
  }) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: Scaffold(
          body: Center(
            child: SemaforoNutricional(
              claveColor: claveColor,
              etiqueta: etiqueta,
              compacto: compacto,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('verde muestra ✅ y "Sin alerta de déficit" en negrita', (
    tester,
  ) async {
    await montar(tester, claveColor: 'verde', etiqueta: 'VERDE');

    expect(find.text('✅'), findsOneWidget);
    expect(find.text('Sin alerta de déficit'), findsOneWidget);
    expect(
      estiloResuelto(tester, 'Sin alerta de déficit').fontWeight,
      FontWeight.w700,
    );
  });

  testWidgets('amarillo muestra ⚠️ y "En riesgo, vigilar de cerca"', (
    tester,
  ) async {
    await montar(tester, claveColor: 'amarillo', etiqueta: 'AMARILLO');

    expect(find.text('⚠️'), findsOneWidget);
    expect(find.text('En riesgo, vigilar de cerca'), findsOneWidget);
    expect(
      estiloResuelto(tester, 'En riesgo, vigilar de cerca').fontWeight,
      FontWeight.w700,
    );
  });

  testWidgets('rojo muestra 🚨 y "Requiere atención urgente"', (tester) async {
    await montar(tester, claveColor: 'rojo', etiqueta: 'ROJO');

    expect(find.text('🚨'), findsOneWidget);
    expect(find.text('Requiere atención urgente'), findsOneWidget);
    expect(
      estiloResuelto(tester, 'Requiere atención urgente').fontWeight,
      FontWeight.w700,
    );
  });

  testWidgets('el pictograma es grande y se reduce en modo compacto', (
    tester,
  ) async {
    await montar(tester, claveColor: 'rojo', etiqueta: 'ROJO');
    final normal = estiloResuelto(tester, '🚨').fontSize!;

    await montar(tester, claveColor: 'rojo', etiqueta: 'ROJO', compacto: true);
    final compacto = estiloResuelto(tester, '🚨').fontSize!;

    expect(normal, greaterThanOrEqualTo(60));
    expect(compacto, lessThan(normal));
  });

  testWidgets('el texto claro se mantiene legible sobre el fondo del bloque', (
    tester,
  ) async {
    await montar(tester, claveColor: 'amarillo', etiqueta: 'AMARILLO');

    // El texto va sobre el fondo del semáforo: negro sobre ámbar (S7.3).
    final estilo = estiloResuelto(tester, 'En riesgo, vigilar de cerca');
    expect(estilo.color, const Color(0xFF1A1A1A));
  });

  testWidgets('una clave desconocida no crashea y cae en estado explícito', (
    tester,
  ) async {
    await montar(tester, claveColor: 'morado', etiqueta: 'MORADO');

    expect(tester.takeException(), isNull);
    expect(find.text('Estado no reconocido'), findsOneWidget);
    expect(
      estiloResuelto(tester, 'Estado no reconocido').fontWeight,
      FontWeight.w700,
    );
  });
}
