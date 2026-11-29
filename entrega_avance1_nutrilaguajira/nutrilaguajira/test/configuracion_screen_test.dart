import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/screens/configuracion_screen.dart';
import 'package:nutrilaguajira/services/preferencias_app.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// S6.3-S6.4: el interruptor de alto contraste de la pantalla de configuración
/// lee y escribe la preferencia persistida.
void main() {
  Future<PreferenciasApp> montar(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final preferencias = await PreferenciasApp.cargar();
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: ConfiguracionScreen(preferencias: preferencias),
      ),
    );
    await tester.pumpAndSettle();
    return preferencias;
  }

  SwitchListTile interruptor(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile));

  testWidgets('el interruptor arranca apagado y persiste al encenderlo', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await montar(tester);

    expect(find.text('Modo alto contraste'), findsOneWidget);
    expect(interruptor(tester).value, isFalse);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(interruptor(tester).value, isTrue);

    final recargadas = await PreferenciasApp.cargar();
    expect(recargadas.altoContraste.value, isTrue);
  });

  testWidgets('apagarlo de nuevo también se persiste', (tester) async {
    SharedPreferences.setMockInitialValues({
      PreferenciasApp.claveAltoContraste: true,
    });

    await montar(tester);
    expect(interruptor(tester).value, isTrue);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(interruptor(tester).value, isFalse);
    final recargadas = await PreferenciasApp.cargar();
    expect(recargadas.altoContraste.value, isFalse);
  });

  testWidgets('el interruptor refleja la preferencia ya guardada', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      PreferenciasApp.claveAltoContraste: true,
    });

    await montar(tester);

    expect(interruptor(tester).value, isTrue);
    expect(find.text('Modo alto contraste'), findsOneWidget);
  });

  testWidgets('la pantalla explica el modo y muestra la vista previa', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await montar(tester);

    // Texto de ayuda: para qué sirve (uso en exteriores con mucha luz).
    expect(find.textContaining('luz'), findsWidgets);

    // Vista previa de los tres colores del semáforo (S7.1-S7.2).
    expect(find.text('Crecimiento adecuado'), findsOneWidget);
    expect(find.text('En riesgo, vigilar de cerca'), findsOneWidget);
    expect(find.text('Requiere atención urgente'), findsOneWidget);
  });
}
