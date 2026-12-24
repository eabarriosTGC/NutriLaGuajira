import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/main.dart';
import 'package:nutrilaguajira/screens/configuracion_screen.dart';
import 'package:nutrilaguajira/screens/recuperar_historial_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/preferencias_app.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ObservadorRutas extends NavigatorObserver {
  final List<Route<dynamic>> rutas = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    rutas.add(route);
  }
}

/// Recupera sin Firestore ni SQLite para observar qué publica la pantalla.
class _ServicioRecuperacionFijo extends RecuperacionHistorialService {
  _ServicioRecuperacionFijo(this.resultado) : super(repo: Repositorio());

  final ResultadoRecuperacionHistorial resultado;

  @override
  Future<ResultadoRecuperacionHistorial> recuperar({String? autorUid}) async =>
      resultado;
}

/// S6.3-S6.4: el interruptor de alto contraste de la pantalla de configuración
/// lee y escribe la preferencia persistida.
void main() {
  setUp(Sesion.cerrar);
  tearDown(Sesion.cerrar);

  Future<PreferenciasApp> montar(
    WidgetTester tester, {
    NavigatorObserver? observador,
  }) async {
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
        navigatorObservers: observador == null
            ? const <NavigatorObserver>[]
            : <NavigatorObserver>[observador],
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

  testWidgets('cambiar el tema conserva la ruta y restaura el valor guardado', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final anterior = AppServices.preferencias;
    final prefs = await PreferenciasApp.cargar();
    AppServices.preferencias = prefs;
    addTearDown(() {
      AppServices.preferencias = anterior;
      prefs.cerrar();
    });

    const app = NutriLaGuajiraApp(home: Scaffold(body: Text('Inicio')));
    await tester.pumpWidget(app);
    final navegador = tester.state<NavigatorState>(find.byType(Navigator));
    navegador.push(
      MaterialPageRoute<void>(builder: (_) => const ConfiguracionScreen()),
    );
    await tester.pumpAndSettle();

    for (final activo in [true, false, true]) {
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      final contexto = tester.element(find.byType(SwitchListTile));
      expect(ModalRoute.of(contexto)!.isCurrent, isTrue);
      expect(Navigator.of(contexto), same(navegador));
      expect(interruptor(tester).value, activo);
      expect(
        Theme.of(contexto).scaffoldBackgroundColor == Colors.white,
        activo,
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const SizedBox.shrink());
    final restauradas = PreferenciasApp();
    addTearDown(restauradas.cerrar);
    AppServices.preferencias = restauradas;
    await tester.pumpWidget(app);
    await restauradas.cargarAlmacen();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      Theme.of(tester.element(find.text('Inicio'))).scaffoldBackgroundColor,
      Colors.white,
    );
  });

  testWidgets('la pantalla explica el modo y muestra la vista previa', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await montar(tester);

    // Texto de ayuda: para qué sirve (uso en exteriores con mucha luz).
    expect(find.textContaining('luz'), findsWidgets);

    // Vista previa de los tres colores del semáforo (S7.1-S7.2).
    expect(find.text('Sin alerta de déficit'), findsOneWidget);
    expect(find.text('En riesgo, vigilar de cerca'), findsOneWidget);
    expect(find.text('Requiere atención urgente'), findsOneWidget);
  });

  testWidgets('con cuenta Firebase ofrece recuperar el historial', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    Sesion.aplicar(
      const ResultadoAutenticacion(
        exito: true,
        enLinea: true,
        uid: 'uid-ana',
        usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
      ),
    );

    await montar(tester);

    expect(find.byKey(const Key('abrir-recuperar-historial')), findsOneWidget);
    expect(find.text('Recuperar mi historial'), findsOneWidget);
  });

  testWidgets('la cuenta demo no muestra la recuperación remota', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    Sesion.aplicar(
      const ResultadoAutenticacion(
        exito: true,
        uid: 'local:promotor',
        usuario: Usuario(usuario: 'promotor', clave: 'demo123', nombre: 'Demo'),
      ),
    );

    await montar(tester);

    expect(find.byKey(const Key('abrir-recuperar-historial')), findsNothing);
  });

  // S6: esta puerta no publica por su cuenta, abre el único punto de paso y es
  // esa pantalla la que informa el mismo resultado que las otras dos.
  testWidgets('desde Configuración publica el mismo resultado (S6)', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    Sesion.aplicar(
      const ResultadoAutenticacion(
        exito: true,
        enLinea: true,
        uid: 'uid-ana',
        usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
      ),
    );
    final observador = _ObservadorRutas();
    await montar(tester, observador: observador);

    await tester.tap(find.byKey(const Key('abrir-recuperar-historial')));
    await tester.pump();

    final ruta = observador.rutas.last as MaterialPageRoute<dynamic>;
    final destino = ruta.builder(
      tester.element(find.byType(ConfiguracionScreen)),
    );
    expect(destino, isA<RecuperarHistorialScreen>());
    expect((destino as RecuperarHistorialScreen).registrarLectura, isNull);

    String? autorPublicado;
    bool? confirmadaPublicada;
    String? mensajePublicado;
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: RecuperarHistorialScreen(
          servicio: _ServicioRecuperacionFijo(
            const ResultadoRecuperacionHistorial(
              autorUid: 'uid-ana',
              exito: true,
              desdeServidor: true,
              ninosInsertados: 1,
              evaluacionesInsertadas: 2,
              detalle:
                  'Recuperadas 3 fichas/evaluaciones nuevas o actualizadas.',
            ),
          ),
          registrarLectura:
              ({
                required String autorUid,
                required bool confirmada,
                String? mensaje,
              }) {
                autorPublicado = autorUid;
                confirmadaPublicada = confirmada;
                mensajePublicado = mensaje;
              },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(autorPublicado, 'uid-ana');
    expect(confirmadaPublicada, isTrue);
    expect(mensajePublicado, '2 visitas recuperadas en este teléfono');
  });
}
