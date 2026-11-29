import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/preferencias_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// S6.3-S6.4: el alto contraste y la última sincronización se guardan en
/// `SharedPreferences` con prefijo propio.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el alto contraste inicia apagado', () async {
    SharedPreferences.setMockInitialValues({});

    final preferencias = await PreferenciasApp.cargar();

    expect(preferencias.altoContraste.value, isFalse);
    expect(preferencias.ultimaSincronizacion, isNull);
  });

  test('activarAltoContraste persiste y notifica a los listeners', () async {
    SharedPreferences.setMockInitialValues({});

    final preferencias = await PreferenciasApp.cargar();
    var notificaciones = 0;
    preferencias.altoContraste.addListener(() => notificaciones++);

    await preferencias.activarAltoContraste(true);

    expect(preferencias.altoContraste.value, isTrue);
    expect(notificaciones, 1);

    final recargadas = await PreferenciasApp.cargar();
    expect(recargadas.altoContraste.value, isTrue);
  });

  test('apagar el alto contraste también se persiste', () async {
    SharedPreferences.setMockInitialValues({
      PreferenciasApp.claveAltoContraste: true,
    });

    final preferencias = await PreferenciasApp.cargar();
    expect(preferencias.altoContraste.value, isTrue);

    await preferencias.activarAltoContraste(false);

    final recargadas = await PreferenciasApp.cargar();
    expect(recargadas.altoContraste.value, isFalse);
  });

  test('registrarSincronizacion sobrevive a una recarga', () async {
    SharedPreferences.setMockInitialValues({});

    final preferencias = await PreferenciasApp.cargar();
    final momento = DateTime(2026, 11, 21, 9, 30);
    await preferencias.registrarSincronizacion(momento);

    final recargadas = await PreferenciasApp.cargar();

    expect(recargadas.ultimaSincronizacion, momento);
  });

  test('las claves usan el prefijo nutrilaguajira.', () async {
    SharedPreferences.setMockInitialValues({});

    final preferencias = await PreferenciasApp.cargar();
    await preferencias.activarAltoContraste(true);
    await preferencias.registrarSincronizacion(DateTime(2026, 11, 21, 9, 30));

    final almacen = await SharedPreferences.getInstance();
    expect(almacen.getKeys(), contains('nutrilaguajira.alto_contraste'));
    expect(almacen.getKeys(), contains('nutrilaguajira.ultima_sincronizacion'));
  });
}
