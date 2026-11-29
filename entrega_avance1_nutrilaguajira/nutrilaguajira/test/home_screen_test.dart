import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/resumen_zona.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/configuracion_screen.dart';
import 'package:nutrilaguajira/screens/home_screen.dart';
import 'package:nutrilaguajira/screens/mapa_riesgo_screen.dart';
import 'package:nutrilaguajira/screens/seleccion_nino_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/preferencias_app.dart';
import 'package:nutrilaguajira/services/sync_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/tarjeta_estado_sync.dart';

/// Repositorio en memoria: el dashboard solo lee los agregados locales
/// (S5.2.2 y S5.2.4), así que se sustituyen sin tocar SQLite.
///
/// Se prefiere esto a `sqflite_common_ffi` porque estas pruebas verifican el
/// dashboard (presentación y armado de consultas), no el SQL: cada agregado
/// tiene su propia prueba de base en `db_*_test.dart` y el esquema ya está
/// cubierto. Así la prueba es rápida y no depende del estado global de la base.
class _RepoFalso extends Repositorio {
  _RepoFalso({
    this.tamizajesSemana = 0,
    this.casosRojos = 0,
    this.pendientes = 0,
    this.ultimoTamizaje,
    List<ResumenZona>? zonas,
    this.error,
  }) : zonas = zonas ?? const <ResumenZona>[];

  final int tamizajesSemana;
  final int casosRojos;
  final int pendientes;
  final DateTime? ultimoTamizaje;
  final List<ResumenZona> zonas;
  final Object? error;

  /// Fechas de corte con las que se consultó "esta semana".
  final List<DateTime> cortesSemana = <DateTime>[];

  void _quizasFalla() {
    if (error != null) throw error!;
  }

  @override
  Future<int> contarEvaluacionesDesde(DateTime desde) async {
    cortesSemana.add(desde);
    _quizasFalla();
    return tamizajesSemana;
  }

  @override
  Future<int> contarCasosRojos() async {
    _quizasFalla();
    return casosRojos;
  }

  @override
  Future<int> contarPendientes() async {
    _quizasFalla();
    return pendientes;
  }

  @override
  Future<DateTime?> ultimaEvaluacionFecha() async {
    _quizasFalla();
    return ultimoTamizaje;
  }

  @override
  Future<List<ResumenZona>> resumenPorRancheria({DateTime? desde}) async {
    _quizasFalla();
    return List<ResumenZona>.of(zonas);
  }
}

class _ObservadorRutas extends NavigatorObserver {
  final List<Route<dynamic>> rutas = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    rutas.add(route);
  }
}

ResumenZona _zona(
  String nombre, {
  int rojos = 0,
  int amarillos = 0,
  int verdes = 0,
}) => ResumenZona(
  rancheria: nombre,
  rojos: rojos,
  amarillos: amarillos,
  verdes: verdes,
  total: rojos + amarillos + verdes,
  ultimaFecha: DateTime(2026, 11, 20),
);

/// Monta el inicio con un repositorio y un estado de sync inyectados.
Future<_ObservadorRutas> _montar(
  WidgetTester tester, {
  _RepoFalso? repo,
  ValueListenable<EstadoSync>? estadoSync,
  PreferenciasApp? preferencias,
}) async {
  final observador = _ObservadorRutas();
  tester.view.physicalSize = const Size(1200, 4200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MaterialApp(
      theme: construirTema(Brightness.light),
      navigatorObservers: <NavigatorObserver>[observador],
      home: HomeScreen(
        repo: repo ?? _RepoFalso(),
        estadoSync: estadoSync,
        preferencias: preferencias,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return observador;
}

/// Comprueba hacia dónde navega [boton] sin construir la pantalla destino.
///
/// Las pantallas destino leen `AppServices.repo` en `initState`, y estas
/// pruebas no inicializan Firebase ni la base: se inspecciona el `builder` de
/// la ruta (el widget que se abriría) en lugar de montarlo.
Future<void> _verificarDestino(
  WidgetTester tester,
  _ObservadorRutas observador,
  Finder boton,
  Matcher esperado,
) async {
  final rutasPrevias = observador.rutas.length;
  await tester.tap(boton);
  expect(observador.rutas.length, rutasPrevias + 1);

  final ruta = observador.rutas.last;
  expect(ruta, isA<MaterialPageRoute<dynamic>>());
  final contexto = tester.element(find.byType(HomeScreen));
  final destino = (ruta as MaterialPageRoute<dynamic>).builder(contexto);
  expect(destino, esperado);
}

void main() {
  setUp(Sesion.cerrar);
  tearDown(Sesion.cerrar);

  group('saludo del promotor (S5.2.1)', () {
    testWidgets('muestra el nombre del usuario autenticado', (tester) async {
      Sesion.aplicar(
        const ResultadoAutenticacion(
          exito: true,
          usuario: Usuario(
            usuario: 'yuliana',
            clave: 'clave',
            nombre: 'Yuliana Uriana',
          ),
          uid: 'local:yuliana',
        ),
      );

      await _montar(tester);

      expect(find.text('Hola, Yuliana Uriana'), findsOneWidget);
    });

    testWidgets('sin sesión no rompe y saluda como promotor', (tester) async {
      await _montar(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Hola, Promotor(a)'), findsOneWidget);
    });
  });

  group('tarjetas de resumen (S5.2.2)', () {
    testWidgets('muestra los rótulos literales con los valores del repo', (
      tester,
    ) async {
      await _montar(
        tester,
        repo: _RepoFalso(tamizajesSemana: 7, casosRojos: 3, pendientes: 4),
      );

      expect(find.text('Tamizajes esta semana'), findsOneWidget);
      expect(find.text('Casos Rojos detectados'), findsOneWidget);
      expect(find.text('Alertas pendientes por sincronizar'), findsOneWidget);

      expect(find.text('7'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('"esta semana" son los últimos 7 días desde hoy', (
      tester,
    ) async {
      final repo = _RepoFalso(tamizajesSemana: 2);
      await _montar(tester, repo: repo);

      expect(repo.cortesSemana, hasLength(1));
      final corte = repo.cortesSemana.single;
      final transcurrido = DateTime.now().difference(corte);
      expect(transcurrido.inHours, inInclusiveRange(167, 168));
    });

    testWidgets('sin datos locales muestra ceros y estados vacíos', (
      tester,
    ) async {
      await _montar(tester, repo: _RepoFalso());

      expect(find.text('0'), findsNWidgets(3));
      expect(find.text('Aún no hay tamizajes por ranchería.'), findsOneWidget);
      expect(find.text('Sin tamizajes registrados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('si una consulta falla avisa sin romper la pantalla', (
      tester,
    ) async {
      await _montar(
        tester,
        repo: _RepoFalso(error: StateError('base bloqueada')),
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('dashboard-error')), findsOneWidget);
      expect(find.text('Hola, Promotor(a)'), findsOneWidget);
    });
  });

  group('acceso rápido (S5.2.3)', () {
    testWidgets('Nuevo Tamizaje navega a SeleccionNinoScreen', (tester) async {
      final observador = await _montar(tester);

      await _verificarDestino(
        tester,
        observador,
        find.byKey(const Key('nuevo-tamizaje')),
        isA<SeleccionNinoScreen>(),
      );
    });
  });

  group('termómetro de rancherías (S5.2.4)', () {
    _RepoFalso repoConRiesgo() => _RepoFalso(
      zonas: <ResumenZona>[
        _zona('Bahía Honda', amarillos: 1, verdes: 9),
        _zona('Macuira', verdes: 3),
        _zona('Arena', rojos: 1, amarillos: 5, verdes: 6),
        _zona('Carraipía', verdes: 1),
        _zona('Soledad', rojos: 2, amarillos: 4, verdes: 1),
        _zona('Media Luna', rojos: 3, verdes: 2),
      ],
    );

    testWidgets('ordena rojos primero, después amarillos, y corta el top', (
      tester,
    ) async {
      await _montar(tester, repo: repoConRiesgo());

      final orden = <String>['Media Luna', 'Soledad', 'Arena', 'Bahía Honda'];
      final alturas = <double>[
        for (final nombre in orden) tester.getTopLeft(find.text(nombre)).dy,
      ];
      for (var i = 1; i < alturas.length; i++) {
        expect(
          alturas[i],
          greaterThan(alturas[i - 1]),
          reason: '${orden[i]} debe ir debajo de ${orden[i - 1]}',
        );
      }

      expect(find.text('Macuira'), findsOneWidget);
      expect(find.text('Carraipía'), findsNothing);
      expect(find.text('Ver mapa completo'), findsOneWidget);
    });

    testWidgets('"Ver mapa completo" navega a MapaRiesgoScreen', (
      tester,
    ) async {
      final observador = await _montar(tester, repo: repoConRiesgo());

      await _verificarDestino(
        tester,
        observador,
        find.text('Ver mapa completo'),
        isA<MapaRiesgoScreen>(),
      );
    });
  });

  group('tarjeta de estado de sincronización (S5.2.5)', () {
    testWidgets('refleja el estado actual y el último tamizaje del repo', (
      tester,
    ) async {
      await _montar(
        tester,
        repo: _RepoFalso(ultimoTamizaje: DateTime(2026, 11, 20, 9, 30)),
        estadoSync: ValueNotifier<EstadoSync>(
          const EstadoSync(enLinea: true, pendientes: 2),
        ),
      );

      expect(find.byType(TarjetaEstadoSync), findsOneWidget);
      expect(find.text('Datos solo en este teléfono'), findsOneWidget);
      expect(find.text('2 registros'), findsOneWidget);
      expect(find.text('20/11/2026 09:30'), findsOneWidget);
    });

    testWidgets('sin evaluaciones informa que no hay tamizajes', (
      tester,
    ) async {
      await _montar(
        tester,
        estadoSync: ValueNotifier<EstadoSync>(const EstadoSync(enLinea: true)),
      );

      expect(find.text('Sin tamizajes registrados'), findsOneWidget);
    });

    testWidgets('se actualiza sola al cambiar el notifier, sin polling', (
      tester,
    ) async {
      final estado = ValueNotifier<EstadoSync>(
        const EstadoSync(enLinea: true, pendientes: 2),
      );
      addTearDown(estado.dispose);

      await _montar(tester, estadoSync: estado);
      expect(find.text('Datos solo en este teléfono'), findsOneWidget);

      estado.value = const EstadoSync(enLinea: true);
      await tester.pumpAndSettle();

      expect(find.text('Todo sincronizado'), findsOneWidget);
      expect(find.text('Datos solo en este teléfono'), findsNothing);
    });
  });

  group('menú (S5.1)', () {
    testWidgets('conserva las entradas previas y agrega las nuevas', (
      tester,
    ) async {
      await _montar(tester);

      expect(find.text('Nuevo Tamizaje'), findsOneWidget);
      expect(find.text('Historial'), findsOneWidget);
      expect(find.text('Reportes'), findsOneWidget);
      expect(find.text('Alertas SMS'), findsOneWidget);
      expect(find.text('Zonas en riesgo'), findsOneWidget);
      expect(find.text('Mapa de riesgo'), findsOneWidget);
      expect(find.text('Configuración'), findsOneWidget);
      expect(find.text('Acerca de'), findsOneWidget);
    });

    testWidgets('Mapa de riesgo navega a MapaRiesgoScreen', (tester) async {
      final observador = await _montar(tester);

      await _verificarDestino(
        tester,
        observador,
        find.text('Mapa de riesgo'),
        isA<MapaRiesgoScreen>(),
      );
    });

    testWidgets('Configuración navega a ConfiguracionScreen', (tester) async {
      final observador = await _montar(tester);

      await _verificarDestino(
        tester,
        observador,
        find.text('Configuración'),
        isA<ConfiguracionScreen>(),
      );
    });
  });

  // S8.4: `EstadoSync` vive en memoria, así que el dashboard debe volcar el
  // momento exitoso a `SharedPreferences` o la tarjeta vuelve a decir "Nunca se
  // sincronizó" en cada arranque.
  group('persistencia de la última sincronización (S8.4)', () {
    testWidgets('guarda el momento exitoso y sobrevive a una recarga', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferencias = await PreferenciasApp.cargar();
      final momento = DateTime(2026, 11, 28, 15, 45);
      final estado = ValueNotifier<EstadoSync>(
        const EstadoSync(enLinea: true, pendientes: 0),
      );

      await _montar(tester, estadoSync: estado, preferencias: preferencias);
      expect(preferencias.ultimaSincronizacion, isNull);

      estado.value = EstadoSync(
        enLinea: true,
        pendientes: 1,
        ultimaSincronizacion: momento,
      );
      await tester.pumpAndSettle();

      expect(preferencias.ultimaSincronizacion, momento);

      final recargada = await PreferenciasApp.cargar();
      expect(recargada.ultimaSincronizacion, momento);
    });

    testWidgets('sin sincronización previa no inventa una fecha', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferencias = await PreferenciasApp.cargar();
      final estado = ValueNotifier<EstadoSync>(
        const EstadoSync(enLinea: true, pendientes: 2),
      );

      await _montar(tester, estadoSync: estado, preferencias: preferencias);
      estado.value = const EstadoSync(enLinea: true, pendientes: 0);
      await tester.pumpAndSettle();

      expect(preferencias.ultimaSincronizacion, isNull);
    });
  });
}
