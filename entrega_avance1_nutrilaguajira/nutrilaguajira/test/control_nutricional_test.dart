import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/control_nutricional.dart';
import 'package:nutrilaguajira/widgets/formulario_control.dart';

void main() {
  test(
    'Control versionado conserva decimales, ausencia y respuestas negativas',
    () {
      final c = ControlNutricional.desde({
        'modalidad': ControlNutricional.visita,
        'cefalico': '44,5',
        'agua': 'No',
        'tos': '',
      });
      final copia = ControlNutricional.leer(c.json);
      expect(copia.datos['cefalico'], '44.5');
      expect(copia.datos['agua'], 'No');
      expect(copia.datos.containsKey('vomito'), isFalse);
    },
  );
  test('El lector no admite versiones desconocidas ni campos arbitrarios', () {
    for (final v in [
      '{"v":2,"datos":{}}',
      '{"v":1,"datos":{"modalidad":"Visita domiciliaria","otro":0}}',
      '{',
    ]) {
      expect(() => ControlNutricional.leer(v), throwsFormatException);
    }
    expect(
      () => ControlNutricional.desde({
        'modalidad': ControlNutricional.visita,
        'agua': 'texto',
      }),
      throwsFormatException,
    );
  });
  testWidgets(
    'Cambiar a visita excluye recordatorio y el modo rápido no guarda notas',
    (t) async {
      ControlNutricional? control;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FormularioControl(
                edad: 24,
                inicial: null,
                onChanged: (c) => control = c,
              ),
            ),
          ),
        ),
      );
      Future<void> seleccionar(String valor) async {
        final boton = find.byKey(const Key('modalidad-control'));
        await t.ensureVisible(boton);
        await t.pumpAndSettle();
        await t.tap(boton);
        await t.pumpAndSettle();
        await t.tap(find.text(valor).last);
        await t.pumpAndSettle();
      }

      await seleccionar(ControlNutricional.completa);
      final titulo = find.text('Alimentación de las últimas 24 horas');
      await t.ensureVisible(titulo);
      await t.pumpAndSettle();
      await t.tap(titulo);
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('desayuno')),
        'Arepa, media unidad',
      );
      expect(control!.datos['desayuno'], 'Arepa, media unidad');
      await seleccionar(ControlNutricional.visita);
      expect(control!.datos.containsKey('desayuno'), isFalse);
      await seleccionar('Tamizaje rápido');
      expect(control, isNull);
    },
  );
}
