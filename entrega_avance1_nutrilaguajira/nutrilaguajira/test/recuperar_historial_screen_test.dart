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

ResultadoRecuperacionHistorial _resultado({
  bool exito = true,
  bool desdeServidor = true,
  int ninosInsertados = 1,
  int ninosActualizados = 0,
  int evaluacionesInsertadas = 2,
  int evaluacionesActualizadas = 0,
  String detalle = 'Recuperación completada',
}) => ResultadoRecuperacionHistorial(
  autorUid: 'uid-ana',
  exito: exito,
  desdeServidor: desdeServidor,
  ninosInsertados: ninosInsertados,
  ninosActualizados: ninosActualizados,
  evaluacionesInsertadas: evaluacionesInsertadas,
  evaluacionesActualizadas: evaluacionesActualizadas,
  detalle: detalle,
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
    RecuperacionHistorialService servicio, {
    RegistroLecturaRemota? registrarLectura,
  }) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: RecuperarHistorialScreen(
          servicio: servicio,
          registrarLectura: registrarLectura,
        ),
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

  // S6 y S7: el resultado tiene que decir qué cambió de verdad y no confundir
  // una consulta vacía confirmada con un intento que falló.
  group('resultado de la recuperación (S6 y S7)', () {
    testWidgets('dos visitas recuperadas se informan en plural', (
      tester,
    ) async {
      entrarComoAna();
      await montar(
        tester,
        _ServicioFalso([_resultado(evaluacionesInsertadas: 2)]),
      );

      expect(
        find.text('2 visitas recuperadas en este teléfono'),
        findsOneWidget,
      );
    });

    testWidgets('una sola visita se informa en singular', (tester) async {
      entrarComoAna();
      await montar(
        tester,
        _ServicioFalso([_resultado(evaluacionesInsertadas: 1)]),
      );

      expect(find.text('1 visita recuperada en este teléfono'), findsOneWidget);
    });

    testWidgets('sin visitas nuevas informa las fichas que sí cambiaron', (
      tester,
    ) async {
      entrarComoAna();
      await montar(
        tester,
        _ServicioFalso([
          _resultado(
            ninosInsertados: 0,
            ninosActualizados: 2,
            evaluacionesInsertadas: 0,
          ),
        ]),
      );

      // No se anuncia un conteo de visitas que el resultado no respalda.
      expect(
        find.text('2 fichas recuperadas en este teléfono'),
        findsOneWidget,
      );
      expect(find.textContaining('visitas recuperadas'), findsNothing);
    });

    testWidgets('una lectura confirmada vacía no parece un fallo de red', (
      tester,
    ) async {
      entrarComoAna();
      await montar(
        tester,
        _ServicioFalso([
          _resultado(
            ninosInsertados: 0,
            evaluacionesInsertadas: 0,
            detalle: 'Recuperadas 0 fichas/evaluaciones nuevas o actualizadas.',
          ),
        ]),
      );

      expect(find.byKey(const Key('recuperacion-error')), findsNothing);
      expect(
        find.text(
          'El servidor respondió y no hay registros nuevos para esta cuenta',
        ),
        findsOneWidget,
      );
    });

    testWidgets('un intento fallido dice que no hubo confirmación', (
      tester,
    ) async {
      entrarComoAna();
      await montar(
        tester,
        _ServicioFalso([
          _resultado(
            exito: false,
            desdeServidor: false,
            ninosInsertados: 0,
            evaluacionesInsertadas: 0,
            detalle: 'No se pudo recuperar el historial: sin red',
          ),
        ]),
      );

      expect(find.byKey(const Key('recuperacion-error')), findsOneWidget);
      expect(
        find.text(
          'No se confirmó la lectura del servidor: revisa la conexión y '
          'reintenta.',
        ),
        findsOneWidget,
      );
      // Una lectura fallida nunca se anuncia como consulta vacía confirmada.
      expect(
        find.text(
          'El servidor respondió y no hay registros nuevos para esta cuenta',
        ),
        findsNothing,
      );
    });
  });

  // S6 y S7: la pantalla es el único punto de paso de las tres puertas, así que
  // aquí se publica lo que verá el panel al volver.
  group('publicación en el panel (S6, S7 y S8)', () {
    testWidgets('publica las visitas recuperadas de la cuenta que leyó', (
      tester,
    ) async {
      entrarComoAna();
      final publicado = _Publicacion();
      await montar(
        tester,
        _ServicioFalso([_resultado(evaluacionesInsertadas: 2)]),
        registrarLectura: publicado.registrar,
      );

      expect(publicado.llamadas, 1);
      expect(publicado.autorUid, 'uid-ana');
      expect(publicado.confirmada, isTrue);
      expect(publicado.mensaje, '2 visitas recuperadas en este teléfono');
    });

    testWidgets('una lectura confirmada vacía se publica como confirmada', (
      tester,
    ) async {
      entrarComoAna();
      final publicado = _Publicacion();
      await montar(
        tester,
        _ServicioFalso([
          _resultado(ninosInsertados: 0, evaluacionesInsertadas: 0),
        ]),
        registrarLectura: publicado.registrar,
      );

      expect(publicado.confirmada, isTrue);
      expect(
        publicado.mensaje,
        'El servidor respondió y no hay registros nuevos para esta cuenta',
      );
    });

    testWidgets('un intento fallido se publica como no confirmado', (
      tester,
    ) async {
      entrarComoAna();
      final publicado = _Publicacion();
      await montar(
        tester,
        _ServicioFalso([
          _resultado(
            exito: false,
            desdeServidor: false,
            ninosInsertados: 0,
            evaluacionesInsertadas: 0,
          ),
        ]),
        registrarLectura: publicado.registrar,
      );

      expect(publicado.confirmada, isFalse);
      expect(
        publicado.mensaje,
        'No se confirmó la lectura del servidor: revisa la conexión y '
        'reintenta.',
      );
    });

    testWidgets('si cambia la cuenta no se publica el resultado de Ana', (
      tester,
    ) async {
      entrarComoAna();
      final publicado = _Publicacion();
      final completer = Completer<ResultadoRecuperacionHistorial>();
      await tester.pumpWidget(
        MaterialApp(
          theme: construirTema(Brightness.light),
          home: RecuperarHistorialScreen(
            servicio: _ServicioConEspera(completer),
            registrarLectura: publicado.registrar,
          ),
        ),
      );
      await tester.pump();

      Sesion.aplicar(
        const ResultadoAutenticacion(
          exito: true,
          enLinea: true,
          uid: 'uid-luis',
          usuario: Usuario(
            usuario: 'luis@test.local',
            clave: '',
            nombre: 'Luis',
          ),
        ),
      );
      completer.complete(_resultado(evaluacionesInsertadas: 2));
      await tester.pumpAndSettle();

      // S8: la lectura y el mensaje de Ana nunca llegan a la cuenta nueva.
      expect(publicado.llamadas, 0);
      expect(publicado.mensaje, isNull);
    });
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
