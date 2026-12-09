import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/alerta_pendiente.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/conectividad_service.dart';
import 'package:nutrilaguajira/services/firestore_strategy.dart';
import 'package:nutrilaguajira/services/sincronizacion_strategy.dart';
import 'package:nutrilaguajira/services/sync_manager.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/tarjeta_estado_sync.dart';

/// Repositorio sin base: solo los tres conteos que pide `refrescar`.
class _RepoSinBase extends Repositorio {
  @override
  Future<int> contarPendientes({String? autorUid}) async => 0;

  @override
  Future<int> contarFichasHeredadas() async => 0;

  @override
  Future<DateTime?> ultimaSubidaConfirmada(String autorUid) async => null;
}

class _RedFalsa implements Conectividad {
  _RedFalsa(this.hay);

  bool hay;

  @override
  Future<bool> hayRed() async => hay;

  @override
  Stream<bool> cambios() => const Stream<bool>.empty();
}

/// Estrategia controlada: devuelve el resultado indicado, sin tocar Firestore.
class _EstrategiaFalsa implements FirestoreStrategy {
  _EstrategiaFalsa(this.resultado);

  ResultadoSincronizacion resultado;

  @override
  Future<ResultadoSincronizacion> sincronizar({
    bool forzar = false,
    String? autorUid,
  }) async => resultado;

  @override
  Future<ResultadoEnvio> enviar(AlertaPendiente alerta) async =>
      throw UnimplementedError();
}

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
                    lecturaRemota: estado.lecturaRemota,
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
  group('coherencia del mensaje (S2)', () {
    // Estados que la tarjeta puede recibir; el título y la fila de la última
    // subida nunca pueden contradecirse.
    const estados = <EstadoSync>[
      EstadoSync(),
      EstadoSync(enLinea: true),
      EstadoSync(enLinea: false),
      EstadoSync(enLinea: true, sincronizando: true),
      EstadoSync(enLinea: true, fichasHeredadas: 2, pendientes: 1),
      EstadoSync(enLinea: false, fichasHeredadas: 2),
      EstadoSync(enLinea: true, pendientes: 3),
    ];

    testWidgets('«Todo sincronizado» y «Nunca se subió» no co-existen', (
      tester,
    ) async {
      for (final estado in estados) {
        await _montar(tester, estado: estado, onSincronizar: () {});

        final todoSincronizado = find.text('Todo sincronizado');
        final nuncaSubio = find.text('Nunca se subió desde esta cuenta');
        expect(
          todoSincronizado.evaluate().isNotEmpty &&
              nuncaSubio.evaluate().isNotEmpty,
          isFalse,
          reason:
              'co-existen con pendientes=${estado.pendientes}, '
              'enLinea=${estado.enLinea}, '
              'heredadas=${estado.fichasHeredadas}',
        );
      }
    });
  });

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

  // S3: «cero pendientes locales» no es «lectura confirmada del servidor». Sin
  // señal de la nube la tarjeta no puede afirmar que todo esté sincronizado.
  testWidgets('cero pendientes locales no afirma que la nube esté al día', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: true),
      onSincronizar: () {},
    );

    expect(find.text('Sin pendientes de tu cuenta'), findsOneWidget);
    expect(find.text('Todo sincronizado'), findsNothing);
    expect(find.byIcon(Icons.cloud_queue), findsOneWidget);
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

  // S2: el título nunca puede afirmar que todo está sincronizado mientras la
  // fila de la última subida dice que nunca se subió desde esta cuenta.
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
    expect(find.text('Todo sincronizado'), findsNothing);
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

  // S3: los tres hechos se ven como tres estados distintos y no se confunden
  // entre sí ni con «cero pendientes locales».
  group('lectura del servidor (S3)', () {
    testWidgets('una lectura confirmada se anuncia como tal', (tester) async {
      await _montar(
        tester,
        estado: const EstadoSync(
          enLinea: true,
          lecturaRemota: LecturaRemota.confirmada,
        ),
        onSincronizar: () {},
      );

      expect(find.text('Lectura del servidor confirmada'), findsOneWidget);
      expect(find.text('Todo sincronizado'), findsNothing);
      // La cuenta puede haber leído la nube sin haber subido nada este teléfono.
      expect(find.text('Nunca se subió desde esta cuenta'), findsOneWidget);
    });

    testWidgets('con subida y lectura confirmadas sí puede decir todo listo', (
      tester,
    ) async {
      await _montar(
        tester,
        estado: const EstadoSync(
          enLinea: true,
          lecturaRemota: LecturaRemota.confirmada,
        ),
        ultimaSubidaConfirmada: DateTime(2026, 11, 28, 15, 45),
        onSincronizar: () {},
      );

      expect(find.text('Todo sincronizado'), findsOneWidget);
      expect(find.text('28/11/2026 15:45'), findsOneWidget);
      expect(find.text('Nunca se subió desde esta cuenta'), findsNothing);
    });

    testWidgets('una lectura no confirmada se distingue de las otras', (
      tester,
    ) async {
      await _montar(
        tester,
        estado: const EstadoSync(
          enLinea: true,
          lecturaRemota: LecturaRemota.noConfirmada,
        ),
        onSincronizar: () {},
      );

      expect(
        find.text('El servidor no confirmó la última lectura'),
        findsOneWidget,
      );
      expect(find.text('Todo sincronizado'), findsNothing);
      expect(find.text('Lectura del servidor confirmada'), findsNothing);
    });
  });

  // S3: «sin conexión» es un estado propio y no lo tapa el ramal de fichas
  // heredadas, que antes se evaluaba primero.
  testWidgets('sin red y con fichas heredadas sigue diciendo sin conexión', (
    tester,
  ) async {
    await _montar(
      tester,
      estado: const EstadoSync(enLinea: false, fichasHeredadas: 2),
      onSincronizar: () {},
    );

    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('Sin pendientes de tu cuenta'), findsNothing);
    expect(find.text('Todo sincronizado'), findsNothing);
    expect(find.text('2 fichas (solo conteo)'), findsOneWidget);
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

  // S5: la radio puede decir «hay red» y aun así el servidor no responder. El
  // intento fallido es la única evidencia real de que no hay alcance.
  group('estado de red publicado por SyncManager (S5)', () {
    Future<SyncManager> managerCon(
      ResultadoSincronizacion resultado, {
      bool hayRed = false,
    }) async {
      final manager = SyncManager(
        estrategia: _EstrategiaFalsa(resultado),
        repo: _RepoSinBase(),
        conectividad: _RedFalsa(hayRed),
      );
      // Antes del intento la tarjeta mostraba «en línea».
      manager.estado.value = const EstadoSync(enLinea: true);
      await manager.cambiarCuenta('uid-ana');
      return manager;
    }

    test('un fallo de Firestore apaga el estado en línea', () async {
      final manager = await managerCon(
        const ResultadoSincronizacion(
          exito: false,
          detalle: 'No se pudo sincronizar: sin alcance',
        ),
      );
      expect(manager.estado.value.enLinea, isTrue, reason: 'punto de partida');

      await manager.solicitarSincronizacion();

      expect(manager.estado.value.enLinea, isFalse);
      await manager.detener();
    });

    test(
      'una ejecución omitida sin red también apaga el estado en línea',
      () async {
        final manager = await managerCon(
          const ResultadoSincronizacion.omitido(
            'Sin conexión: los datos quedan en el dispositivo',
          ),
        );

        await manager.solicitarSincronizacion();

        expect(manager.estado.value.enLinea, isFalse);
        await manager.detener();
      },
    );
  });

  group('lectura remota publicada por SyncManager (S3)', () {
    Future<SyncManager> managerCon(
      ResultadoSincronizacion resultado, {
      bool hayRed = true,
    }) async {
      final manager = SyncManager(
        estrategia: _EstrategiaFalsa(resultado),
        repo: _RepoSinBase(),
        conectividad: _RedFalsa(hayRed),
      );
      await manager.cambiarCuenta('uid-ana');
      return manager;
    }

    test('una subida confirmada prueba que la nube tiene la copia', () async {
      final manager = await managerCon(
        const ResultadoSincronizacion(
          exito: true,
          ninos: 1,
          escriturasConfirmadas: 1,
          detalle: 'Sincronizado: 1 infantes y 0 evaluaciones',
        ),
      );
      expect(manager.estado.value.lecturaRemota, LecturaRemota.sinLectura);

      await manager.solicitarSincronizacion();

      expect(manager.estado.value.lecturaRemota, LecturaRemota.confirmada);
      await manager.detener();
    });

    test('una ejecución vacía no inventa una lectura confirmada', () async {
      final manager = await managerCon(
        const ResultadoSincronizacion(
          exito: true,
          detalle: 'No hay registros pendientes',
        ),
      );

      await manager.solicitarSincronizacion();

      expect(manager.estado.value.lecturaRemota, LecturaRemota.sinLectura);
      await manager.detener();
    });

    test('la recuperación confirma o niega la lectura de su cuenta', () async {
      final manager = await managerCon(
        const ResultadoSincronizacion.omitido('nada pendiente'),
      );

      manager.registrarLecturaRemota(autorUid: 'uid-ana', confirmada: true);
      expect(manager.estado.value.lecturaRemota, LecturaRemota.confirmada);

      // Una lectura de otra cuenta no cambia el estado de la activa.
      manager.registrarLecturaRemota(autorUid: 'uid-otra', confirmada: false);
      expect(manager.estado.value.lecturaRemota, LecturaRemota.confirmada);

      manager.registrarLecturaRemota(autorUid: 'uid-ana', confirmada: false);
      expect(manager.estado.value.lecturaRemota, LecturaRemota.noConfirmada);
      await manager.detener();
    });

    test('cambiar de cuenta borra la lectura de la cuenta anterior', () async {
      final manager = await managerCon(
        const ResultadoSincronizacion.omitido('nada pendiente'),
      );
      manager.registrarLecturaRemota(autorUid: 'uid-ana', confirmada: true);

      await manager.cambiarCuenta('uid-luis');

      expect(manager.estado.value.lecturaRemota, LecturaRemota.sinLectura);
      await manager.detener();
    });
  });

  // S6 y S8: el mensaje de la recuperación viaja con la lectura y nunca se
  // publica en la cuenta que quedó activa después.
  group('mensaje de la recuperación (S6 y S8)', () {
    Future<SyncManager> managerPara(String uid) async {
      final manager = SyncManager(
        estrategia: _EstrategiaFalsa(
          const ResultadoSincronizacion.omitido('nada pendiente'),
        ),
        repo: _RepoSinBase(),
        conectividad: _RedFalsa(true),
      );
      // Punto de partida: la tarjeta mostraba «en línea» y sin lectura.
      manager.estado.value = const EstadoSync(enLinea: true);
      await manager.cambiarCuenta(uid);
      return manager;
    }

    test('el mensaje acompaña a la lectura de la cuenta', () async {
      final manager = await managerPara('uid-ana');

      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: true,
        mensaje: '2 visitas recuperadas en este teléfono',
      );

      expect(
        manager.estado.value.mensaje,
        '2 visitas recuperadas en este teléfono',
      );
      expect(manager.estado.value.lecturaRemota, LecturaRemota.confirmada);
      await manager.detener();
    });

    test('una lectura fallida no se anuncia como consulta vacía', () async {
      final manager = await managerPara('uid-ana');

      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: false,
        mensaje:
            'No se confirmó la lectura del servidor: revisa la conexión y '
            'reintenta.',
      );

      expect(manager.estado.value.lecturaRemota, LecturaRemota.noConfirmada);
      expect(
        manager.estado.value.mensaje,
        isNot(
          'El servidor respondió y no hay registros nuevos para esta cuenta',
        ),
      );
      await manager.detener();
    });

    test('la cuenta nueva no hereda mensaje ni lectura de Ana (S8)', () async {
      final manager = await managerPara('uid-ana');
      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: true,
        mensaje: '2 visitas recuperadas en este teléfono',
      );

      // Luis inicia sesión mientras termina la descarga de Ana.
      await manager.cambiarCuenta('uid-luis');
      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: true,
        mensaje: '2 visitas recuperadas en este teléfono',
      );

      expect(manager.estado.value.lecturaRemota, LecturaRemota.sinLectura);
      expect(manager.estado.value.mensaje, isNull);
      await manager.detener();
    });

    testWidgets('el panel muestra el mensaje de la recuperación (S6)', (
      tester,
    ) async {
      final manager = await managerPara('uid-ana');
      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: true,
        mensaje: '2 visitas recuperadas en este teléfono',
      );

      await _montar(tester, estado: manager.estado.value, onSincronizar: () {});

      expect(
        find.text('2 visitas recuperadas en este teléfono'),
        findsOneWidget,
      );
      expect(find.text('Lectura del servidor confirmada'), findsOneWidget);
      await manager.detener();
    });

    testWidgets('el panel de Luis no muestra el mensaje de Ana (S8)', (
      tester,
    ) async {
      final manager = await managerPara('uid-ana');
      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: true,
        mensaje: '2 visitas recuperadas en este teléfono',
      );
      await manager.cambiarCuenta('uid-luis');
      manager.registrarLecturaRemota(
        autorUid: 'uid-ana',
        confirmada: true,
        mensaje: '2 visitas recuperadas en este teléfono',
      );

      await _montar(
        tester,
        estado: manager.estado.value.copyWith(enLinea: true),
        onSincronizar: () {},
      );

      expect(find.text('2 visitas recuperadas en este teléfono'), findsNothing);
      expect(find.text('Lectura del servidor confirmada'), findsNothing);
      expect(find.text('Sin pendientes de tu cuenta'), findsOneWidget);
      await manager.detener();
    });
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
