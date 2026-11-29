import 'package:flutter/material.dart';

import '../data/repositorio.dart';
import '../widgets/componentes.dart';

/// Mapa de riesgo por ranchería (módulo 4, S4.2-S4.7).
///
/// Contrato fijo para el módulo 4: `flutter_map` con teselas de OpenStreetMap y
/// respaldo de lienzo simplificado cuando no hay conexión (SC.4). Los datos
/// salen solo de SQLite (`Repositorio.resumenPorRancheria`).
class MapaRiesgoScreen extends StatelessWidget {
  const MapaRiesgoScreen({super.key, this.repo});

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  @override
  Widget build(BuildContext context) {
    // TODO(T5): marcadores por comunidad con color según criticidad.
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa de riesgo')),
      body: const SafeArea(
        child: PanelVacio(
          icono: Icons.map_outlined,
          titulo: 'Mapa de riesgo',
          mensaje: 'El mapa offline por ranchería llega con el módulo 4.',
        ),
      ),
    );
  }
}
