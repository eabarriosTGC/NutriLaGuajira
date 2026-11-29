import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/preferencias_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// S6.3-S6.4: el alto contraste se guarda en `SharedPreferences` con prefijo
/// propio. La última subida confirmada dejó de ser una preferencia global: vive
/// en SQLite por cuenta y se descarta la clave antigua sin dueño.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el alto contraste inicia apagado', () async {
    SharedPreferences.setMockInitialValues({});

    final preferencias = await PreferenciasApp.cargar();

    expect(preferencias.altoContraste.value, isFalse);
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

  test('descarta la fecha antigua global sin dueño verificable', () async {
    SharedPreferences.setMockInitialValues({
      '${PreferenciasApp.prefijo}ultima_sincronizacion':
          '2026-11-21T09:30:00.000',
    });

    final preferencias = await PreferenciasApp.cargar();
    await preferencias.cargarAlmacen();

    final almacen = await SharedPreferences.getInstance();
    expect(
      almacen.getKeys(),
      isNot(contains('nutrilaguajira.ultima_sincronizacion')),
    );
  });

  test('las claves usan el prefijo nutrilaguajira.', () async {
    SharedPreferences.setMockInitialValues({});

    final preferencias = await PreferenciasApp.cargar();
    await preferencias.activarAltoContraste(true);

    final almacen = await SharedPreferences.getInstance();
    expect(almacen.getKeys(), contains('nutrilaguajira.alto_contraste'));
  });
}
