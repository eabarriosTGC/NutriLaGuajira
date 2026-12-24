import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/screens/evaluacion_form_screen.dart';
import 'package:nutrilaguajira/services/localizacion_service.dart';
import 'package:nutrilaguajira/theme/tema.dart';

/// Stub de localización para no depender del GPS real en las pruebas.
class _LocalizacionFalsa extends LocalizacionService {
  _LocalizacionFalsa(this.resultado);

  final Coordenada? resultado;

  @override
  Future<Coordenada?> obtenerCoordenada() async => resultado;
}

/// Prueba de widget de las validaciones del formulario de evaluación.
///
/// No toca SQLite: los casos usados son inválidos, por lo que el guardado
/// nunca se ejecuta (el motor y la base se prueban en sus propios tests).
void main() {
  const pesoKey = Key('campo-peso');
  const tallaKey = Key('campo-talla');
  const muacKey = Key('campo-muac');
  const botonKey = Key('boton-calcular');

  Nino crearNino({required int mesesDeEdad}) => Nino(
    id: 1,
    nombres: 'Nino',
    apellidos: 'De Prueba',
    documento: 'TEST-1',
    fechaNacimiento: DateTime.now().subtract(Duration(days: mesesDeEdad * 30)),
    sexo: 'F',
    tutor: 'Tutor de Prueba',
    comunidad: 'Rancheria de Prueba',
  );

  Future<void> montar(WidgetTester tester, Nino nino) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: EvaluacionFormScreen(nino: nino),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('el aviso por edema se activa y retira antes de guardar', (
    t,
  ) async {
    await montar(t, crearNino(mesesDeEdad: 18));
    final edema = find.text('Edema bilateral');
    await t.ensureVisible(edema);
    await t.tap(edema);
    await t.pumpAndSettle();
    expect(find.textContaining('Activa ahora la ruta'), findsOneWidget);
    await t.ensureVisible(edema);
    await t.tap(edema);
    await t.pumpAndSettle();
    expect(find.textContaining('Activa ahora la ruta'), findsNothing);
  });

  testWidgets('campos vacíos muestran mensajes de obligatorio', (tester) async {
    await montar(tester, crearNino(mesesDeEdad: 18));

    await tester.ensureVisible(find.byKey(botonKey));
    await tester.tap(find.byKey(botonKey));
    await tester.pumpAndSettle();

    expect(find.text('El peso es obligatorio'), findsOneWidget);
    expect(find.text('La talla es obligatoria'), findsOneWidget);
    expect(find.text('El MUAC es obligatorio'), findsOneWidget);
  });

  testWidgets('rechaza peso negativo, talla imposible y MUAC fuera de rango', (
    tester,
  ) async {
    await montar(tester, crearNino(mesesDeEdad: 18));

    await tester.enterText(find.byKey(pesoKey), '-5');
    await tester.enterText(find.byKey(tallaKey), '200');
    await tester.enterText(find.byKey(muacKey), '2');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(botonKey));
    await tester.tap(find.byKey(botonKey));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('El peso debe estar entre 0.5 y 30 kg'),
      findsOneWidget,
    );
    expect(
      find.textContaining('La talla debe estar entre 30 y 130 cm'),
      findsOneWidget,
    );
    expect(
      find.textContaining('El MUAC debe estar entre 5 y 25 cm'),
      findsOneWidget,
    );
    // No debe navegar al resultado cuando hay errores.
    expect(find.text('Resultado del tamizaje'), findsNothing);
  });

  testWidgets('bloquea el cálculo si el infante tiene 60 meses o más', (
    tester,
  ) async {
    await montar(tester, crearNino(mesesDeEdad: 65));

    expect(
      find.textContaining('el tamizaje de este avance aplica solo de 0 a 59'),
      findsOneWidget,
    );
    final boton = tester.widget<FilledButton>(find.byKey(botonKey));
    expect(boton.onPressed, isNull);
  });

  testWidgets(
    'rechaza de pie antes de 24 meses aunque la talla esté en ambas tablas',
    (tester) async {
      await montar(tester, crearNino(mesesDeEdad: 18));
      await tester.enterText(find.byKey(tallaKey), '80');
      final postura = find.byKey(const Key('postura-observada'));
      await tester.ensureVisible(postura);
      await tester.tap(postura);
      await tester.pumpAndSettle();
      await tester.tap(find.text('De pie').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(botonKey));
      await tester.tap(find.byKey(botonKey));
      await tester.pumpAndSettle();
      expect(find.textContaining('Verifica la edad y repite'), findsOneWidget);
    },
  );

  testWidgets('acepta valores válidos en los campos numéricos', (tester) async {
    await montar(tester, crearNino(mesesDeEdad: 18));

    await tester.tap(find.byKey(const Key('postura-observada')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acostado').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(pesoKey), '9,5');
    await tester.enterText(find.byKey(tallaKey), '80');
    await tester.enterText(find.byKey(muacKey), '13');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(botonKey));
    await tester.tap(find.byKey(botonKey));
    await tester.pumpAndSettle();

    // Sin errores de validación visibles (el guardado no se ejecuta aquí
    // porque la prueba no inicializa la base de datos; se valida que el
    // formulario no marque los campos como inválidos).
    expect(find.textContaining('debe estar entre'), findsNothing);
    expect(find.textContaining('es obligatorio'), findsNothing);
  });

  testWidgets('captura la ubicación GPS y la muestra en el formulario', (
    tester,
  ) async {
    AppServices.localizacion = _LocalizacionFalsa(
      const Coordenada(lat: 11.24712, lng: -72.98765),
    );
    addTearDown(() => AppServices.localizacion = LocalizacionService());

    await montar(tester, crearNino(mesesDeEdad: 18));

    // Estado inicial: sin coordenadas.
    expect(find.textContaining('Sin coordenadas'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('boton-gps')));
    await tester.tap(find.byKey(const Key('boton-gps')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Latitud 11.24712'), findsOneWidget);
    expect(find.textContaining('Longitud -72.98765'), findsOneWidget);
  });

  testWidgets('informa cuando no hay señal y sigue permitiendo guardar', (
    tester,
  ) async {
    AppServices.localizacion = _LocalizacionFalsa(null);
    addTearDown(() => AppServices.localizacion = LocalizacionService());

    await montar(tester, crearNino(mesesDeEdad: 18));

    await tester.ensureVisible(find.byKey(const Key('boton-gps')));
    await tester.tap(find.byKey(const Key('boton-gps')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('No se pudo obtener la ubicación'),
      findsOneWidget,
    );
    // El formulario sigue operativo y sin coordenadas.
    expect(find.textContaining('Sin coordenadas'), findsOneWidget);
  });
  testWidgets(
    'la valoración extensa conserva la validación de medidas fuera de vista',
    (tester) async {
      await montar(tester, crearNino(mesesDeEdad: 24));
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      Future<void> pulsar(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await pulsar(find.byKey(const Key('modalidad-control')));
      await pulsar(find.text('Valoración nutricional').last);
      for (final titulo in [
        'Signos físicos y de alarma',
        'Alimentación de las últimas 24 horas',
        'Plan y atención posterior',
      ]) {
        await pulsar(find.text(titulo));
      }
      await pulsar(find.byKey(botonKey));
      expect(tester.takeException(), isNull);
      expect(find.text('El peso es obligatorio'), findsOneWidget);
      expect(find.text('El MUAC es obligatorio'), findsOneWidget);
    },
  );
}
