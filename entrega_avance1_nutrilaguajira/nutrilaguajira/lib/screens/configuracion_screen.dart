import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/preferencias_app.dart';
import '../widgets/semaforo_pictograma.dart';
import 'recuperar_historial_screen.dart';

/// Configuración de la app (módulo 6, S6.3).
///
/// Contrato fijo para el módulo 6: recibe las preferencias inyectables y expone
/// el `Switch` de alto contraste (persistido en `SharedPreferences`).
///
/// Esta pantalla **no** aplica el tema a mano: solo persiste el valor en
/// [PreferenciasApp.altoContraste] y `main.dart` reconstruye la app con
/// `construirTemaAltoContraste()` a partir de ese `ValueNotifier` (S6.2).
class ConfiguracionScreen extends StatelessWidget {
  const ConfiguracionScreen({super.key, this.preferencias});

  /// Inyectable para pruebas; por defecto usa `AppServices.preferencias`.
  final PreferenciasApp? preferencias;

  @override
  Widget build(BuildContext context) {
    final prefs = preferencias ?? AppServices.preferencias;
    final esquema = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: ValueListenableBuilder<bool>(
                valueListenable: prefs.altoContraste,
                builder: (context, activo, _) => SwitchListTile(
                  value: activo,
                  onChanged: (valor) => prefs.activarAltoContraste(valor),
                  secondary: Icon(
                    Icons.contrast,
                    size: 30,
                    color: esquema.primary,
                  ),
                  title: const Text(
                    'Modo alto contraste',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Fondo blanco, texto negro más grande y botones altos. '
                    'Sirve para leer la pantalla en exteriores, bajo mucha luz '
                    'del sol, y para quienes ven poco de cerca.',
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (Sesion.esFirebase) ...[
              Card(
                child: ListTile(
                  key: const Key('abrir-recuperar-historial'),
                  leading: Icon(
                    Icons.cloud_download,
                    size: 30,
                    color: esquema.primary,
                  ),
                  title: const Text(
                    'Recuperar mi historial',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Trae a este teléfono fichas, evaluaciones y agenda ya '
                    'sincronizadas de tu cuenta Firebase. La cuenta demo no '
                    'se sincroniza.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RecuperarHistorialScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              'Vista previa del semáforo',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Así se ve cada estado en campo: pictograma grande y una frase '
              'clara en negrita.',
              style: TextStyle(color: esquema.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            const SemaforoNutricional(
              claveColor: 'verde',
              etiqueta: 'VERDE',
              compacto: true,
            ),
            const SizedBox(height: 12),
            const SemaforoNutricional(
              claveColor: 'amarillo',
              etiqueta: 'AMARILLO',
              compacto: true,
            ),
            const SizedBox(height: 12),
            const SemaforoNutricional(
              claveColor: 'rojo',
              etiqueta: 'ROJO',
              compacto: true,
            ),
            const SizedBox(height: 24),
            Text(
              'La preferencia se guarda en este teléfono y se mantiene al '
              'cerrar la app (no requiere conexión).',
              style: TextStyle(fontSize: 13, color: esquema.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
