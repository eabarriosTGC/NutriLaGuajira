import 'dart:io';

import 'package:nutrilaguajira/screens/seguimiento_screen.dart';
import 'package:nutrilaguajira/data/models/remision.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/agenda_screen.dart';
import 'package:nutrilaguajira/services/avisos_visitas.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = DbNutriLaGuajira.instance;
  late Directory temp;
  late Repositorio repo;
  late int id;
  final cita = DateTime.now().add(const Duration(days: 1));
  const canal = MethodChannel('nutri/visitas');
  final mensajero =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('agenda');
    db.configurarParaPruebas(
      ruta: '${temp.path}/visitas.db',
      referencias: [],
      referenciasEdad: [],
      omitirSemilla: true,
    );
    repo = Repositorio(db: db, autorActual: 'ana');
    id = await repo.insertarNino(
      Nino(
        nombres: 'Ejemplo',
        apellidos: 'Ficticio',
        documento: 'demo',
        fechaNacimiento: DateTime(2025),
        sexo: 'F',
        tutor: 'Demo',
        comunidad: 'Prueba',
      ),
    );
  });
  tearDown(() async {
    mensajero.setMockMethodCallHandler(canal, null);
    await db.cerrar();
    await temp.delete(recursive: true);
  });
  Future<void> guardar(
    AccionVisita accion, {
    int? anterior,
    DateTime? fecha,
    String uid = 'ana',
    String nota = 'Prueba',
  }) => repo.registrarVisita(
    ninoId: id,
    uid: uid,
    anterior: anterior,
    accion: accion,
    responsable: 'Ana',
    nota: nota,
    fecha: fecha,
  );

  test('v12 conserva la ficha y abre la agenda vacía', () async {
    final base = await db.bd;
    await base.execute('DROP TABLE seguimientos');
    await base.setVersion(12);
    await db.cerrar();
    expect((await repo.ninoPorId(id))!.nombreCompleto, 'Ejemplo Ficticio');
    expect(await repo.visitasPendientes(), isEmpty);
    await guardar(AccionVisita.programar, fecha: cita);
    expect(await (await db.bd).getVersion(), 19);
  });

  test(
    'reapertura, nota, cambio de hora, vencimiento y cierre sin duplicados',
    () async {
      await guardar(AccionVisita.programar, fecha: cita);
      await db.cerrar();
      final v = (await repo.visitasPendientes()).single;
      expect(v.vencida(cita.subtract(const Duration(seconds: 1))), isFalse);
      expect(v.vencida(cita.add(const Duration(seconds: 1))), isTrue);
      await guardar(AccionVisita.intervenir, anterior: v.id);
      final nota = (await repo.visitasPendientes()).single;
      expect(nota.proxima, cita);
      final nueva = cita.add(const Duration(hours: 2));
      await guardar(AccionVisita.reprogramar, anterior: nota.id, fecha: nueva);
      final actual = (await repo.visitasPendientes()).single;
      expect(actual.proxima, nueva);
      await expectLater(
        guardar(AccionVisita.completar, anterior: nota.id),
        throwsStateError,
      );
      await expectLater(
        guardar(AccionVisita.completar, anterior: actual.id, nota: ' '),
        throwsArgumentError,
      );
      await guardar(AccionVisita.completar, anterior: actual.id);
      expect(await repo.visitasPendientes(), isEmpty);
      expect((await repo.movimientos(id)).length, 4);
    },
  );

  test(
    'otra cuenta y sesión cerrada no leen ni modifican una cita por ID',
    () async {
      await guardar(AccionVisita.programar, fecha: cita);
      final v = (await repo.visitasPendientes()).single;
      for (final user in ['luis', 'local:demo', null]) {
        repo.establecerAutor(user);
        expect(await repo.visitasPendientes(), isEmpty);
        expect(await repo.movimientos(id), isEmpty);
        await expectLater(
          guardar(AccionVisita.cancelar, uid: user ?? 'ana', anterior: v.id),
          throwsStateError,
        );
      }
      repo.establecerAutor('ana');
      expect((await repo.visitasPendientes()).single.id, v.id);
    },
  );

  test(
    'canal Android solo recibe horas y se vacía al cancelar o salir',
    () async {
      final llamadas = <MethodCall>[];
      mensajero.setMockMethodCallHandler(canal, (call) async {
        llamadas.add(call);
        return false;
      });
      await expectLater(
        guardar(AccionVisita.programar, fecha: DateTime(2020)),
        throwsArgumentError,
      );
      await guardar(AccionVisita.programar, fecha: cita);
      expect(await AvisosVisitas.actualizar(repo, pedir: true), isFalse);
      expect(llamadas.first.arguments, {
        'horas': [cita.millisecondsSinceEpoch],
      });
      expect(llamadas.last.method, 'permitir');
      await guardar(
        AccionVisita.cancelar,
        anterior: (await repo.visitasPendientes()).single.id,
      );
      await AvisosVisitas.actualizar(repo);
      expect(llamadas.last.arguments, {'horas': []});
      await AvisosVisitas.actualizar(null);
      expect(llamadas.last.arguments, {'horas': []});
    },
  );

  testWidgets('agenda estrecha muestra vencidas y permite filtrar por día', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await guardar(AccionVisita.programar, fecha: cita);
      await (await db.bd).update('seguimientos', {
        'proxima': DateTime(2020).toIso8601String(),
      });
    });
    await tester.pumpWidget(MaterialApp(home: AgendaScreen(repo: repo)));
    for (
      var i = 0;
      i < 60 && find.text('Vencidas · 1').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump();
    }
    expect(find.text('Vencidas · 1'), findsOneWidget);
    await tester.ensureVisible(find.text('Vencidas · 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vencidas · 1'));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).last.selected,
      isTrue,
    );
    expect(find.text('Ejemplo Ficticio'), findsOneWidget);
    await tester.ensureVisible(find.text('10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(find.text('Ejemplo Ficticio'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'una intervención conserva la cita y muestra el acuse de la ficha',
    (tester) async {
      late Nino nino;
      await tester.runAsync(() async {
        nino = (await repo.ninoPorId(id))!;
        await guardar(AccionVisita.programar, fecha: cita);
        await repo.insertarRemision(
          Remision(
            uuid: 'r',
            evaluacionUuid: 'e',
            ninoUuid: nino.uuid!,
            emisorUid: 'ana',
            receptorUid: 'luis',
            receptorNombre: 'Luis',
            creadaEn: DateTime(2026),
            confirmadaEn: DateTime(2026, 1, 2),
            estado: EstadoRemision.recibida,
            sincronizada: true,
            ninoNombre: 'Ejemplo',
            comunidad: 'Prueba',
            fechaEvaluacion: DateTime(2026),
          ),
        );
      });
      Future<void> esperar(Finder finder) async {
        for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump();
        }
        expect(finder, findsOneWidget);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: SeguimientoScreen(repo: repo, nino: nino),
        ),
      );
      final boton = find.text('Registrar intervención');
      await esperar(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Completa los campos obligatorios.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).last,
        'Llamada de seguimiento',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await esperar(find.textContaining('Llamada de seguimiento'));
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.text('Luis · Recibida'), findsOneWidget);
      expect(find.textContaining('Acuse: 02/01/2026'), findsOneWidget);
      await tester.runAsync(() async {
        final v = (await repo.visitasPendientes()).single;
        expect(v.proxima, cita);
        expect(v.accion, AccionVisita.intervenir);
      });
      await tester.pumpWidget(const SizedBox());
    },
  );
}
