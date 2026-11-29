import 'package:flutter/material.dart';

import '../services/preferencias_app.dart';
import '../widgets/componentes.dart';

/// Configuración de la app (módulo 6, S6.3).
///
/// Contrato fijo para el módulo 6: recibe las preferencias inyectables y expone
/// el `Switch` de alto contraste (persistido en `SharedPreferences`).
class ConfiguracionScreen extends StatelessWidget {
  const ConfiguracionScreen({super.key, this.preferencias});

  /// Inyectable para pruebas; por defecto usa `AppServices.preferencias`.
  final PreferenciasApp? preferencias;

  @override
  Widget build(BuildContext context) {
    // TODO(T1): Switch de alto contraste conectado a PreferenciasApp.
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: const SafeArea(
        child: PanelVacio(
          icono: Icons.settings_outlined,
          titulo: 'Configuración',
          mensaje: 'El interruptor de alto contraste llega con el módulo 6.',
        ),
      ),
    );
  }
}
