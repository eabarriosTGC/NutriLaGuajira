import 'package:flutter/services.dart';

import '../data/repositorio.dart';

class AvisosVisitas {
  static const _canal = MethodChannel('nutri/visitas');
  static int _version = 0;

  /// Una lectura lenta de la sesión anterior nunca rearma sus alarmas.
  static Future<bool> actualizar(
    Repositorio? repo, {
    bool pedir = false,
  }) async {
    final turno = ++_version;
    final uid = repo?.autorActual;
    try {
      final lista = await repo?.visitasPendientes() ?? <Seguimiento>[];
      if (turno != _version || repo?.autorActual != uid) return false;
      final ahora = DateTime.now();
      final horas = lista
          .map((v) => v.proxima!)
          .where((f) => f.isAfter(ahora))
          .map((f) => f.millisecondsSinceEpoch)
          .toList();
      final activo =
          await _canal.invokeMethod<bool>('programar', {'horas': horas}) ??
          false;
      if (!activo && pedir && turno == _version) {
        return await _canal.invokeMethod<bool>('permitir') ?? false;
      }
      return activo;
    } catch (_) {
      // SQLite sigue disponible aunque el sistema no pueda programar alarmas.
      return false;
    }
  }
}
