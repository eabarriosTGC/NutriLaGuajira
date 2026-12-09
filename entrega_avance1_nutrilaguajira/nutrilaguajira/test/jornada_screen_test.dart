import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/jornada_screen.dart';
import 'package:nutrilaguajira/screens/recuperar_historial_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:nutrilaguajira/theme/tema.dart';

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

class _RepoJornadaFalso extends Repositorio {
  _RepoJornadaFalso(this.resumen);

  final ResumenJornada resumen;
  final List<DateTime> consultas = <DateTime>[];

  @override
  Future<ResumenJornada> resumenJornada(DateTime dia) async {
    consultas.add(dia);
    return resumen;
  }
}

void main() {
  setUp(Sesion.cerrar);
  tearDown(Sesion.cerrar);

  testWidgets('La jornada muestra el día y los tres estados de remisión', (
    tester,
  ) async {
    final repo = _RepoJornadaFalso((
      fichas: 12,
      pendientes: 3,
      ninos: 5,
      mediciones: 7,
      porEnviar: 2,
      sinConfirmar: 1,
      recibidas: 4,
    ));

    await tester.pumpWidget(MaterialApp(home: JornadaScreen(repo: repo)));
    await tester.pumpAndSettle();

    expect(find.text('Fichas disponibles en este teléfono'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Pendientes de envío'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Enviadas, sin acuse todavía'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // El cierre del día queda más abajo en la lista: hay que desplazarse.
    await tester.scrollUntilVisible(
      find.text('Con recepción confirmada'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Con recepción confirmada'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);

    // Se consulta el día civil en curso, normalizado a medianoche.
    final dia = repo.consultas.single;
    final ahora = DateTime.now();
    expect(dia.year, ahora.year);
    expect(dia.month, ahora.month);
    expect(dia.day, ahora.day);
    expect(dia.hour, 0);
    expect(dia.minute, 0);
    expect(dia.second, 0);
  });

  // S6: esta puerta no publica por su cuenta, abre el único punto de paso y es
  // esa pantalla la que informa el mismo resultado que las otras dos.
  testWidgets('desde Mi jornada publica el mismo resultado (S6)', (
    tester,
  ) async {
    Sesion.aplicar(
      const ResultadoAutenticacion(
        exito: true,
        enLinea: true,
        uid: 'uid-ana',
        usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
      ),
    );
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repo = _RepoJornadaFalso((
      fichas: 0,
      pendientes: 0,
      ninos: 0,
      mediciones: 0,
      porEnviar: 0,
      sinConfirmar: 0,
      recibidas: 0,
    ));
    final observador = _ObservadorRutas();
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        navigatorObservers: <NavigatorObserver>[observador],
        home: JornadaScreen(repo: repo),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Recuperar mi historial con conexión'));
    await tester.pump();

    final ruta = observador.rutas.last as MaterialPageRoute<dynamic>;
    final destino = ruta.builder(tester.element(find.byType(JornadaScreen)));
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
