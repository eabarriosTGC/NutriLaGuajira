import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias locales de la app (módulo 6): alto contraste.
///
/// Se guardan en `SharedPreferences` con el prefijo [prefijo] para no chocar con
/// las claves del login offline (`firebase_auth_service.dart`).
///
/// La última subida confirmada **no** vive aquí: es un dato por cuenta y lo
/// persiste `FirestoreStrategy` en SQLite (`estado_sincronizacion`). La clave
/// global antigua, sin dueño verificable, se descarta al arrancar.
///
/// El alto contraste se expone como [ValueNotifier] para que el tema de
/// `main.dart` se reconstruya en caliente al encender/apagar el `Switch`, sin
/// reiniciar la app.
class PreferenciasApp {
  /// [almacen] es inyectable para las pruebas; si es `null` la instancia vive
  /// solo en memoria hasta que [cargarAlmacen] obtiene `SharedPreferences`.
  PreferenciasApp({SharedPreferences? almacen})
    : _almacen = almacen,
      altoContraste = ValueNotifier<bool>(
        almacen?.getBool(claveAltoContraste) ?? false,
      );

  static const String prefijo = 'nutrilaguajira.';

  /// Clave booleana del modo de alto contraste.
  static const String claveAltoContraste = '${prefijo}alto_contraste';

  /// Clave obsoleta de la versión anterior (global, sin propietario). Solo se
  /// usa para borrarla; nunca se muestra como fecha de la cuenta activa.
  static const String _claveLegacyUltimaSincronizacion =
      '${prefijo}ultima_sincronizacion';

  /// Carga las preferencias persistidas en una instancia nueva.
  ///
  /// La app usa [cargarAlmacen] sobre la instancia de `AppServices` para
  /// conservar el mismo [altoContraste] que ya está escuchando el tema.
  static Future<PreferenciasApp> cargar() async =>
      PreferenciasApp(almacen: await SharedPreferences.getInstance());

  SharedPreferences? _almacen;

  /// `true` mientras el usuario tenga activo el modo de alto contraste.
  final ValueNotifier<bool> altoContraste;

  /// Hidrata la instancia desde el disco sin perder los listeners del tema.
  ///
  /// Se llama una vez en `AppServices.init()`, que captura cualquier error para
  /// que el arranque de la app no dependa de las preferencias.
  Future<void> cargarAlmacen() async {
    _almacen ??= await SharedPreferences.getInstance();
    // La fecha antigua era global y no tiene propietario verificable: se
    // elimina para que nunca se muestre como si fuera de la cuenta activa.
    await _almacen!.remove(_claveLegacyUltimaSincronizacion);
    final guardado = _almacen!.getBool(claveAltoContraste);
    if (guardado != null) altoContraste.value = guardado;
  }

  /// Persiste el modo de alto contraste y avisa a la UI.
  Future<void> activarAltoContraste(bool valor) async {
    await _almacen?.setBool(claveAltoContraste, valor);
    altoContraste.value = valor;
  }

  /// Libera el [ValueNotifier]. Lo llama `AppServices.cerrar()`.
  void cerrar() => altoContraste.dispose();
}
