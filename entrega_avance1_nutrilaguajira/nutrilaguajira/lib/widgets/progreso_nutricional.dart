import 'package:flutter/material.dart';

import '../data/models/evaluacion.dart';
import 'componentes.dart';

/// Tarjeta de "Progreso Nutricional" de la ficha del niño (módulo 2, S2.1-S2.5).
///
/// Contrato fijo para el módulo 2: recibe el historial del infante tal como lo
/// devuelve `Repositorio.historial(ninoId:)` (más reciente primero) y dibuja la
/// barra segmentada con el marcador del último Z P/T y la flecha de tendencia.
class TarjetaProgresoNutricional extends StatelessWidget {
  const TarjetaProgresoNutricional({super.key, required this.evaluaciones});

  final List<Evaluacion> evaluaciones;

  @override
  Widget build(BuildContext context) {
    // TODO(T2): barra segmentada rojo/amarillo/verde, marcador y tendencia.
    return const PanelVacio(
      icono: Icons.speed,
      titulo: 'Progreso nutricional',
      mensaje: 'La barra de progreso y la tendencia llegan con el módulo 2.',
    );
  }
}
