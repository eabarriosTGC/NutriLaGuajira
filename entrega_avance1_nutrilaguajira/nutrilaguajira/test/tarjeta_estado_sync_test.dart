import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/sync_manager.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/tarjeta_estado_sync.dart';

Future<void> _montar(
  WidgetTester tester, {
  required EstadoSync estado,
  DateTime? ultimoTamizaje,
  DateTime? ultimaSubidaConfirmada,
  VoidCallback? onSincronizar,
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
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
          child: TarjetaEstadoSync(
            estado: ultimaSubidaConfirmada == null
                ? estado
                : EstadoSync(
                    enLinea: estado.enLinea,
                    sincronizando: estado.sincronizando,
                    pendientes: estado.pendientes,
                    fichasHeredadas: estado.fichasHeredadas,
                    ultimaSubidaConfirmada: ultimaSubidaConfirmada,
                    mensaje: estado.mensaje,
                  ),
            ultimoTamizaje: ultimoTamizaje,
            onSincronizar: onSincronizar,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

FilledButton _boton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('sync-boton')));

void main() {
  testWidgets('con pendientes avisa que los datos están solo en el teléfono', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true, pendientes: 3),
      onSincronizar: () {},
    );

    expect(find.text('Datos solo en este teléfono'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    expect(find.text('3 registros'), findsOneWidget);
    expect(find.text('Todo sincronizado'), findsNothing);
  });

  testWidgets('sin pendientes y en línea anuncia que todo está sincronizado', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true),
      onSincronizar: () {},
    );

    expect(find.text('Todo sincronizado'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done), findsOneWidget);
    expect(find.text('0 registros'), findsOneWidget);
    expect(find.text('Datos solo en este teléfono'), findsNothing);
  });

  testWidgets('sin pendientes pero sin red no afirma estar sincronizado', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: false),
      onSincronizar: () {},
    );

    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('Todo sincronizado'), findsNothing);
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
  });

  testWidgets('sin sincronización registrada lo dice explícitamente', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true),
      ultimoTamizaje: DateTime(2026, 11, 21, 10, 30),
      onSincronizar: () {},
    );

    expect(find.text('Nunca se subió desde esta cuenta'), findsOneWidget);
    expect(find.text('21/11/2026 10:30'), findsOneWidget);
  });

  testWidgets('sin tamizajes registrados lo dice explícitamente', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true),
      ultimaSubidaConfirmada: DateTime(2026, 11, 22, 15, 5),
      onSincronizar: () {},
    );

    expect(find.text('Sin tamizajes registrados'), findsOneWidget);
    expect(find.text('22/11/2026 15:05'), findsOneWidget);
  });

  testWidgets('con ambas fechas muestra fecha y hora de cada una', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true),
      ultimoTamizaje: DateTime(2026, 11, 21, 10, 30),
      ultimaSubidaConfirmada: DateTime(2026, 11, 22, 15, 5),
      onSincronizar: () {},
    );

    expect(find.text('21/11/2026 10:30'), findsOneWidget);
    expect(find.text('22/11/2026 15:05'), findsOneWidget);
    expect(find.text('Nunca se subió desde esta cuenta'), findsNothing);
    expect(find.text('Sin tamizajes registrados'), findsNothing);
  });

  testWidgets('sin pendientes pero con fichas heredadas muestra solo conteo', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true, fichasHeredadas: 3),
      onSincronizar: () {},
    );

    expect(find.text('Sin pendientes de tu cuenta'), findsOneWidget);
    expect(
      find.text('Fichas heredadas pendientes de revisión'),
      findsOneWidget,
    );
    expect(find.text('3 fichas (solo conteo)'), findsOneWidget);
    expect(find.text('Todo sincronizado'), findsNothing);
  });

  testWidgets('el botón queda deshabilitado mientras sincroniza', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(
        enLinea: true,
        sincronizando: true,
        pendientes: 2,
      ),
      onSincronizar: () {},
    );

    expect(_boton(tester).onPressed, isNull);
  });

  testWidgets('sin callback el botón no se habilita', (tester) async {
    await _montar(tester, estado: const EstadoSync(enLinea: true));

    expect(_boton(tester).onPressed, isNull);
  });

  testWidgets('el botón habilita la sincronización manual', (tester) async {
    var sincronizaciones = 0;
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true, pendientes: 1),
      onSincronizar: () => sincronizaciones++,
    );

    expect(_boton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('sync-boton')));
    await tester.pumpAndSettle();
    expect(sincronizaciones, 1);
  });
}
