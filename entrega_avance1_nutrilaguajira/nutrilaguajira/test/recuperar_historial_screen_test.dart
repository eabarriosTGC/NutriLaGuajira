import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/recuperar_historial_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:nutrilaguajira/theme/tema.dart';

class _ServicioFalso extends RecuperacionHistorialService {
  _ServicioFalso(this.respuestas) : super(repo: Repositorio());

  final List<ResultadoRecuperacionHistorial> respuestas;
  int llamadas = 0;

  @override
  Future<ResultadoRecuperacionHistorial> recuperar({String? autorUid}) async {
    final indice = llamadas < respuestas.length
        ? llamadas
        : respuestas.length - 1;
    final respuesta = respuestas[indice];
    llamadas++;
    return respuesta;
  }
}

class _ServicioConEspera extends RecuperacionHistorialService {
  _ServicioConEspera(this.completer) : super(repo: Repositorio());

  final Completer<ResultadoRecuperacionHistorial> completer;

  @override
  Future<ResultadoRecuperacionHistorial> recuperar({String? autorUid}) =>
      completer.future;
}

ResultadoRecuperacionHistorial _resultado({bool exito = true}) =>
    ResultadoRecuperacionHistorial(
      autorUid: 'uid-ana',
      exito: exito,
      desdeServidor: true,
      ninosInsertados: 1,
      evaluacionesInsertadas: 2,
      detalle: exito ? 'Recuperación completada' : 'Fallo de red recuperable',
    );

void main() {
  setUp(Sesion.cerrar);
  tearDown(Sesion.cerrar);

  void entrarComoAna() {
    Sesion.aplicar(
      const ResultadoAutenticacion(
        exito: true,
        enLinea: true,
        uid: 'uid-ana',
        usuario: Usuario(usuario: 'ana@test.local', clave: '', nombre: 'Ana'),
      ),
    );
  }

  Future<void> montar(
    WidgetTester tester,
    RecuperacionHistorialService servicio,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: RecuperarHistorialScreen(servicio: servicio),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('muestra el resultado de la recuperación', (tester) async {
    entrarComoAna();
    await montar(tester, _ServicioFalso([_resultado()]));

    expect(find.byKey(const Key('recuperacion-resultado')), findsOneWidget);
    expect(find.text('Recuperación completada'), findsWidgets);
    expect(find.text('Fichas nuevas'), findsOneWidget);
    expect(find.text('Evaluaciones nuevas'), findsOneWidget);
    expect(find.text('Confirmada por el servidor'), findsOneWidget);
  });

  testWidgets('un error recuperable ofrece reintento', (tester) async {
    entrarComoAna();
    final servicio = _ServicioFalso([_resultado(exito: false), _resultado()]);
    await montar(tester, servicio);

    expect(find.byKey(const Key('recuperacion-error')), findsOneWidget);
    expect(find.byKey(const Key('recuperacion-reintentar')), findsOneWidget);

    await tester.tap(find.byKey(const Key('recuperacion-reintentar')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('recuperacion-resultado')), findsOneWidget);
    expect(servicio.llamadas, 2);
  });

  testWidgets('si cambia la sesión no muestra el resultado de Ana', (
    tester,
  ) async {
    entrarComoAna();
    final completer = Completer<ResultadoRecuperacionHistorial>();
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: RecuperarHistorialScreen(servicio: _ServicioConEspera(completer)),
      ),
    );
    await tester.pump();

    Sesion.aplicar(
      const ResultadoAutenticacion(
        exito: true,
        enLinea: true,
        uid: 'uid-luis',
        usuario: Usuario(usuario: 'luis@test.local', clave: '', nombre: 'Luis'),
      ),
    );
    completer.complete(_resultado());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('recuperacion-resultado')), findsNothing);
    expect(find.text('Fichas nuevas'), findsNothing);
    expect(
      find.text('La sesión cambió durante la recuperación.'),
      findsOneWidget,
    );
  });
}
