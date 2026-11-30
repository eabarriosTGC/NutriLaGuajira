import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/resumen_zona.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/mapa_riesgo_screen.dart';
import 'package:nutrilaguajira/services/conectividad_service.dart';
import 'package:nutrilaguajira/theme/semaforo.dart';
import 'package:nutrilaguajira/theme/tema.dart';
import 'package:nutrilaguajira/widgets/mapa_lienzo_respaldo.dart';

/// Teselas que nunca terminan de cargar: el mapa monta sin tocar la red y sin
/// dejar temporizadores pendientes en la prueba.
class _TeselasPendientes extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _ImagenPendiente();
}

/// Teselas que fallan al instante: fuerza el lienzo de respaldo.
class _TeselasQueFallan extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _ImagenQueFalla();
}

class _ImagenPendiente extends ImageProvider<_ImagenPendiente> {
  @override
  Future<_ImagenPendiente> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ImagenPendiente>(this);

  @override
  ImageStreamCompleter loadImage(
    _ImagenPendiente key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}

class _ImagenQueFalla extends ImageProvider<_ImagenQueFalla> {
  @override
  Future<_ImagenQueFalla> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ImagenQueFalla>(this);

  @override
  ImageStreamCompleter loadImage(
    _ImagenQueFalla key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(StateError('tesela no disponible')),
  );
}

/// Repositorio en memoria: el mapa solo lee `resumenPorRancheria` (SQLite).
class _RepoMapaFalso extends Repositorio {
  _RepoMapaFalso(this.resumenes, {this.error});

  final List<ResumenZona> resumenes;
  final Object? error;

  @override
  Future<List<ResumenZona>> resumenPorRancheria({DateTime? desde}) async {
    if (error != null) throw error!;
    return List.of(resumenes);
  }
}

/// Red simulada: la pantalla consulta `hayRed()` y escucha `cambios()`.
class _RedFalsa implements Conectividad {
  _RedFalsa({required this.hay});

  final bool hay;

  @override
  Future<bool> hayRed() async => hay;

  @override
  Stream<bool> cambios() => const Stream<bool>.empty();
}

void main() {
  ResumenZona zona(
    String nombre, {
    int rojos = 0,
    int amarillos = 0,
    int verdes = 0,
    DateTime? ultima,
    double? lat,
    double? lng,
  }) => ResumenZona(
    rancheria: nombre,
    rojos: rojos,
    amarillos: amarillos,
    verdes: verdes,
    total: rojos + amarillos + verdes,
    ultimaFecha: ultima ?? DateTime(2026, 11, 17),
    latitudCritico: lat,
    longitudCritico: lng,
  );

  Future<void> montar(
    WidgetTester tester, {
    required _RepoMapaFalso repo,
    required bool hayRed,
    TileProvider Function()? teselas,
    bool asentar = true,
  }) async {
    final anterior = MapaRiesgoScreen.conectividad;
    MapaRiesgoScreen.conectividad = _RedFalsa(hay: hayRed);
    addTearDown(() => MapaRiesgoScreen.conectividad = anterior);
    MapaRiesgoScreen.tileProviderParaPruebas = teselas;
    addTearDown(() => MapaRiesgoScreen.tileProviderParaPruebas = null);

    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: construirTema(Brightness.light),
        home: MapaRiesgoScreen(repo: repo),
      ),
    );
    if (asentar) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  group('criticidadDe (S4.6)', () {
    test('rojo si hay casos rojos, aunque haya amarillos y verdes', () {
      final z = zona('A', rojos: 1, amarillos: 4, verdes: 9);
      expect(criticidadDe(z), ClaveCriticidad.rojo);
    });

    test('amarillo si hay casos en riesgo y ningún rojo', () {
      final z = zona('A', amarillos: 2, verdes: 5);
      expect(criticidadDe(z), ClaveCriticidad.amarillo);
    });

    test('verde si todo es normal', () {
      final z = zona('A', verdes: 3);
      expect(criticidadDe(z), ClaveCriticidad.verde);
    });

    test('cada criticidad usa el color congelado del semáforo', () {
      expect(colorCriticidad(ClaveCriticidad.rojo), Semaforo.rojo);
      expect(colorCriticidad(ClaveCriticidad.amarillo), Semaforo.amarillo);
      expect(colorCriticidad(ClaveCriticidad.verde), Semaforo.verde);
      expect(claveSemaforo(ClaveCriticidad.rojo), 'rojo');
      expect(claveSemaforo(ClaveCriticidad.amarillo), 'amarillo');
      expect(claveSemaforo(ClaveCriticidad.verde), 'verde');
    });
  });

  testWidgets('sin conexión usa el lienzo de respaldo y no lanza excepción', (
    tester,
  ) async {
    final repo = _RepoMapaFalso([
      zona(
        'Ranchería A',
        rojos: 3,
        amarillos: 1,
        verdes: 2,
        lat: 11.5,
        lng: -72.1,
      ),
      zona('Ranchería B', verdes: 1, lat: 11.7, lng: -71.9),
    ]);

    await montar(tester, repo: repo, hayRed: false);

    expect(find.text('Mapa no disponible sin conexión'), findsOneWidget);
    expect(find.byType(MapaLienzoRespaldo), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
    expect(
      find.descendant(
        of: find.byType(MapaLienzoRespaldo),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('con conexión monta el mapa de OpenStreetMap con marcadores', (
    tester,
  ) async {
    final repo = _RepoMapaFalso([
      zona('Ranchería A', rojos: 1, verdes: 1, lat: 11.5, lng: -72.1),
      zona('Ranchería B', amarillos: 2, lat: 11.7, lng: -71.9),
    ]);

    await montar(
      tester,
      repo: repo,
      hayRed: true,
      teselas: _TeselasPendientes.new,
      asentar: false,
    );

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mapa-marcador-Ranchería A')),
      findsOneWidget,
    );
    expect(find.text('Mapa no disponible sin conexión'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('si el TileLayer falla, muestra el lienzo de respaldo', (
    tester,
  ) async {
    final repo = _RepoMapaFalso([
      zona('Ranchería A', rojos: 1, lat: 11.5, lng: -72.1),
    ]);

    await montar(
      tester,
      repo: repo,
      hayRed: true,
      teselas: _TeselasQueFallan.new,
    );

    expect(find.text('Mapa no disponible sin conexión'), findsOneWidget);
    expect(find.byType(MapaLienzoRespaldo), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la ranchería sin coordenadas se lista aparte y no se dibuja', (
    tester,
  ) async {
    final repo = _RepoMapaFalso([
      zona('Ranchería Con GPS', rojos: 1, lat: 11.5, lng: -72.1),
      zona('Ranchería Sin GPS', rojos: 2),
    ]);

    await montar(tester, repo: repo, hayRed: false);

    expect(find.text('Sin ubicación registrada'), findsOneWidget);
    expect(find.text('Ranchería Sin GPS'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('lienzo-punto-Ranchería Sin GPS')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('lienzo-punto-Ranchería Con GPS')),
      findsOneWidget,
    );
  });

  testWidgets('tocar el punto del lienzo muestra el resumen de la comunidad', (
    tester,
  ) async {
    final repo = _RepoMapaFalso([
      zona(
        'Ranchería A',
        rojos: 3,
        amarillos: 1,
        verdes: 2,
        lat: 11.5,
        lng: -72.1,
      ),
      zona('Ranchería B', rojos: 1, verdes: 1, lat: 11.7, lng: -71.9),
    ]);

    await montar(tester, repo: repo, hayRed: false);
    await tester.tap(find.byKey(const ValueKey('lienzo-punto-Ranchería A')));
    await tester.pumpAndSettle();

    // Nombre de la comunidad, niños evaluados (total) y casos rojos (S4.7).
    expect(find.text('Ranchería A'), findsWidgets);
    expect(find.text('Niños evaluados'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('Casos rojos'), findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin rancherías registradas muestra el estado vacío', (
    tester,
  ) async {
    await montar(tester, repo: _RepoMapaFalso(const []), hayRed: false);

    expect(find.text('Sin rancherías registradas'), findsOneWidget);
  });

  testWidgets('un error de carga se muestra como aviso, sin excepción', (
    tester,
  ) async {
    await montar(
      tester,
      repo: _RepoMapaFalso(const [], error: StateError('SQLite no disponible')),
      hayRed: false,
    );

    expect(find.text('No se pudo leer el mapa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
