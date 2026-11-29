import 'package:flutter/material.dart';

import '../data/models/alerta_pendiente.dart';
import '../data/models/evaluacion.dart';
import 'componentes.dart';

/// Línea de tiempo vertical de la ficha del niño (módulo 3, S3.1-S3.3).
///
/// Contrato fijo para el módulo 3: recibe las evaluaciones del infante (más
/// reciente primero) y sus alertas SMS; el timeline las intercala con los
/// cambios de estado.
class LineaTiempoNino extends StatelessWidget {
  const LineaTiempoNino({
    super.key,
    required this.evaluaciones,
    required this.alertas,
  });

  final List<Evaluacion> evaluaciones;
  final List<AlertaPendiente> alertas;

  @override
  Widget build(BuildContext context) {
    // TODO(T6): eventos (tamizajes, alertas SMS y cambios de estado) con fecha,
    // ícono, color del semáforo y nota breve.
    return const PanelVacio(
      icono: Icons.timeline,
      titulo: 'Línea de tiempo',
      mensaje: 'El historial visual de eventos llega con el módulo 3.',
    );
  }
}
