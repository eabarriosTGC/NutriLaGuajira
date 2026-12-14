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
import 'package:nutrilaguajira/screens/recuperar_historial_screen.dart';
import 'package:nutrilaguajira/screens/seleccion_nino_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:nutrilaguajira/services/sync_manager.dart';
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
    this.fichasLocales = 0,
    this.ultimoTamizaje,
    List<ResumenZona>? zonas,
    this.error,
  }) : zonas = zonas ?? const <ResumenZona>[];

  final int tamizajesSemana;
  final int casosRojos;
  final int pendientes;

  /// Fichas guardadas en el teléfono (`Repositorio.contarNinos`).
  final int fichasLocales;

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
  Future<int> contarPendientes({String? autorUid}) async {
    _quizasFalla();
    return pendientes;
  }

  @override
  Future<int> contarNinos() async {
    _quizasFalla();
    return fichasLocales;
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

/// Servicio de recuperación sin Firestore ni SQLite, para observar qué publica
/// la pantalla de recuperación desde cada puerta (S6).
class _ServicioRecuperacionFijo extends RecuperacionHistorialService {
  _ServicioRecuperacionFijo(this.resultado) : super(repo: Repositorio());

  final ResultadoRecuperacionHistorial resultado;

  @override
  Future<ResultadoRecuperacionHistorial> recuperar({String? autorUid}) async =>
      resultado;
}

/// Captura lo que la recuperación publica en el panel.
class _Publicacion {
  int llamadas = 0;
  String? autorUid;
  bool? confirmada;
  String? mensaje;

  void registrar({
    required String autorUid,
    required bool confirmada,
    String? mensaje,
  }) {
    llamadas++;
    this.autorUid = autorUid;
    this.confirmada = confirmada;
    this.mensaje = mensaje;
  }
}

/// Ana recupera un niño y dos visitas en un teléfono nuevo (S4 y S6).
const ResultadoRecuperacionHistorial _resultadoDosVisitas =
    ResultadoRecuperacionHistorial(
      autorUid: 'uid-ana',
      exito: true,
      desdeServidor: true,
      ninosInsertados: 1,
      evaluacionesInsertadas: 2,
      detalle: 'Recuperadas 3 fichas/evaluaciones nuevas o actualizadas.',
    );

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
      home: HomeScreen(repo: repo ?? _RepoFalso(), estadoSync: estadoSync),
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
      expect(find.text('Registros pendientes por sincronizar'), findsOneWidget);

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

      expect(find.text('Sin pendientes de tu cuenta'), findsOneWidget);
      expect(find.text('Todo sincronizado'), findsNothing);
      expect(find.text('Datos solo en este teléfono'), findsNothing);
    });
  });

  group('recuperar fichas de otro teléfono (S1)', () {
    const etiqueta = 'Recuperar mis fichas de otro teléfono';

    /// Inicia sesión sin red como [uid] (Firebase si no lleva el prefijo demo).
    void entrar(String uid, [String nombre = 'Ana Uriana']) {
      Sesion.aplicar(
        ResultadoAutenticacion(
          exito: true,
          usuario: Usuario(
            usuario: 'promotora',
            clave: 'clave',
            nombre: nombre,
          ),
          uid: uid,
        ),
      );
    }

    testWidgets(
      'con cuenta Firebase y cero fichas ofrece recuperar el historial',
      (tester) async {
        entrar('uid-ana');
        final observador = await _montar(tester, repo: _RepoFalso());

        expect(find.text(etiqueta), findsOneWidget);
        await _verificarDestino(
          tester,
          observador,
          find.text(etiqueta),
          isA<RecuperarHistorialScreen>(),
        );
      },
    );

    testWidgets('con fichas locales no ofrece recuperar', (tester) async {
      entrar('uid-ana');
      await _montar(tester, repo: _RepoFalso(fichasLocales: 2));

      expect(find.text(etiqueta), findsNothing);
    });

    testWidgets('la cuenta demo no ofrece recuperar', (tester) async {
      entrar('local:promotora');
      await _montar(tester, repo: _RepoFalso());

      expect(find.text(etiqueta), findsNothing);
    });

    testWidgets('sin sesión no ofrece recuperar', (tester) async {
      await _montar(tester, repo: _RepoFalso());

      expect(find.text(etiqueta), findsNothing);
    });

    // T8: la envoltura `_RecuperacionObservada` desapareció, así que el inicio
    // abre la pantalla de recuperación sin inyectarle nada y no existe una
    // segunda instancia del servicio.
    testWidgets('abre la pantalla de recuperación sin envolver el servicio', (
      tester,
    ) async {
      entrar('uid-ana');
      final observador = await _montar(tester, repo: _RepoFalso());

      await tester.tap(find.text(etiqueta));
      await tester.pump();

      final ruta = observador.rutas.last as MaterialPageRoute<dynamic>;
      final destino = ruta.builder(tester.element(find.byType(HomeScreen)));

      expect(destino, isA<RecuperarHistorialScreen>());
      final pantalla = destino as RecuperarHistorialScreen;
      expect(pantalla.servicio, isNull);
      expect(pantalla.registrarLectura, isNull);
    });

    // S6: la puerta del inicio no publica por su cuenta; lo hace la pantalla de
    // recuperación, el único punto de paso. Aquí se comprueba que esa pantalla
    // publica el mismo literal desde esta puerta.
    testWidgets('desde el inicio publica el mismo resultado (S6)', (
      tester,
    ) async {
      entrar('uid-ana');
      final observador = await _montar(tester, repo: _RepoFalso());

      await tester.tap(find.text(etiqueta));
      await tester.pump();

      final ruta = observador.rutas.last as MaterialPageRoute<dynamic>;
      final destino = ruta.builder(tester.element(find.byType(HomeScreen)));
      expect(destino, isA<RecuperarHistorialScreen>());

      final publicado = _Publicacion();
      await tester.pumpWidget(
        MaterialApp(
          theme: construirTema(Brightness.light),
          home: RecuperarHistorialScreen(
            servicio: _ServicioRecuperacionFijo(_resultadoDosVisitas),
            registrarLectura: publicado.registrar,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(publicado.llamadas, 1);
      expect(publicado.autorUid, 'uid-ana');
      expect(publicado.confirmada, isTrue);
      expect(publicado.mensaje, '2 visitas recuperadas en este teléfono');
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

  // La fecha ya no se persiste desde el dashboard: `FirestoreStrategy` la
  // guarda en SQLite por cuenta y `SyncManager` la restaura. El dashboard solo
  // pinta el estado que observa.
  group('última subida confirmada por cuenta (S8.4)', () {
    testWidgets('muestra la fecha que publica el estado de sincronización', (
      tester,
    ) async {
      final momento = DateTime(2026, 11, 28, 15, 45);
      await _montar(
        tester,
        estadoSync: ValueNotifier<EstadoSync>(
          EstadoSync(enLinea: true, ultimaSubidaConfirmada: momento),
        ),
      );

      expect(find.text('Última subida confirmada'), findsOneWidget);
      expect(find.text('28/11/2026 15:45'), findsOneWidget);
    });

    testWidgets('sin subida confirmada lo dice explícitamente', (tester) async {
      await _montar(
        tester,
        estadoSync: ValueNotifier<EstadoSync>(const EstadoSync(enLinea: true)),
      );

      expect(find.text('Nunca se subió desde esta cuenta'), findsOneWidget);
      // S2: la fila anterior no puede convivir con un título triunfalista.
      expect(find.text('Todo sincronizado'), findsNothing);
      expect(find.text('Sin pendientes de tu cuenta'), findsOneWidget);
    });
  });
}
