import 'package:flutter/material.dart';

import '../services/sync_manager.dart';

/// Tarjeta de estado de sincronización enriquecida (módulo 8, S8.1-S8.4).
///
/// Contrato fijo para el módulo 8: el dashboard le pasa el estado ya resuelto
/// (sin consultar Firestore) y la tarjeta dibuja nube/check, pendientes, último
/// tamizaje y última sincronización exitosa.
class TarjetaEstadoSync extends StatelessWidget {
  const TarjetaEstadoSync({
    super.key,
    required this.estado,
    this.ultimoTamizaje,
    this.ultimaSincronizacion,
    this.onSincronizar,
  });

  final EstadoSync estado;

  /// Fecha del último tamizaje registrado (`Repositorio.ultimaEvaluacionFecha`).
  final DateTime? ultimoTamizaje;

  /// Última sincronización exitosa persistida (`PreferenciasApp`).
  final DateTime? ultimaSincronizacion;

  final VoidCallback? onSincronizar;

  @override
  Widget build(BuildContext context) {
    // TODO(T6): nube con check / nube tachada, pendientes por subir y fechas.
    return const SizedBox.shrink();
  }
}
