import 'package:flutter/material.dart';

import '../data/models/nino.dart';
import '../data/repositorio.dart';
import '../widgets/componentes.dart';

/// Gráfico de evolución del niño con curvas de referencia (módulo 1, S1.2-S1.6).
///
/// Contrato fijo para el módulo 1: `fl_chart` dibuja peso/talla por edad
/// superpuesto a las curvas OMS de `who_curvas_referencia` (SQLite), con los
/// puntos coloreados según el semáforo de cada evaluación.
class EvolucionNinoScreen extends StatelessWidget {
  const EvolucionNinoScreen({super.key, required this.nino, this.repo});

  final Nino nino;

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  @override
  Widget build(BuildContext context) {
    // TODO(T4): LineChart con P/T, T/E o P/E + curvas P3/P50/P97.
    return Scaffold(
      appBar: AppBar(title: const Text('Evolución del niño')),
      body: const SafeArea(
        child: PanelVacio(
          icono: Icons.show_chart,
          titulo: 'Evolución del niño',
          mensaje: 'El gráfico con curvas de referencia llega con el módulo 1.',
        ),
      ),
    );
  }
}
