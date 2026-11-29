import 'package:flutter/material.dart';

/// Pantalla "Acerca de" con alcance, limitaciones y aviso académico.
class AcercaDeScreen extends StatelessWidget {
  const AcercaDeScreen({super.key});

  static const String version = '1.0.0 (Avance 1)';

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final tema = Theme.of(context);

    Widget titulo(String texto) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(texto, style: tema.textTheme.titleLarge),
    );

    Widget parrafo(String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(texto, style: const TextStyle(fontSize: 15, height: 1.45)),
    );

    Widget vineta(String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('· ', style: TextStyle(fontWeight: FontWeight.w700)),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Row(
              children: [
                Icon(Icons.health_and_safety, size: 44, color: esquema.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NutriLaGuajira',
                        style: tema.textTheme.headlineMedium,
                      ),
                      Text(
                        'Versión $version',
                        style: TextStyle(color: esquema.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            parrafo(
              'Prototipo académico de tamizaje rápido y semáforo nutricional '
              'offline para el control y la alerta temprana de desnutrición '
              'infantil en comunidades rurales dispersas de La Guajira.',
            ),
            titulo('¿Qué incluye este avance?'),
            vineta('Login local con usuario demo y datos semilla.'),
            vineta('Registro de infantes menores de 5 años y su tutor.'),
            vineta(
              'Evaluación antropométrica: peso, talla, MUAC y edema bilateral.',
            ),
            vineta(
              'Cálculo automático de Z-score Peso/Talla, Talla/Edad y '
              'Peso/Edad con tablas OMS (LMS).',
            ),
            vineta('Semáforo nutricional: verde, amarillo y rojo.'),
            vineta('Persistencia local en SQLite (funciona sin internet).'),
            vineta(
              'Sincronización opcional con Cloud Firestore al recuperar señal '
              '(requiere sesión de Firebase).',
            ),
            vineta('Alerta crítica centralizada cuando el tamizaje es ROJO.'),
            vineta('Historial de evaluaciones con el color del semáforo.'),
            vineta(
              'Ubicación GPS opcional de la ranchería al guardar el tamizaje.',
            ),
            titulo('¿Qué NO incluye todavía?'),
            vineta('Reportes georreferenciados (PDF/CSV).'),
            vineta('Envío de alertas por SMS.'),
            vineta('Panel web central y notificaciones push.'),
            vineta('Notificaciones push e iOS.'),
            parrafo(
              'Estos módulos aparecen como "próximo sprint" y no están '
              'operativos en esta entrega.',
            ),
            titulo('Aviso académico y limitaciones'),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: esquema.errorContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: esquema.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Prototipo académico',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: esquema.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Prototipo académico. No sustituye diagnóstico médico. '
                    'Usa las tablas OMS 2006 (LMS); la aplicación normativa de '
                    'la Resolución 2465 de 2016 debe validarse antes del uso '
                    'clínico.',
                    style: TextStyle(
                      color: esquema.onErrorContainer,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            parrafo(
              'Las tablas incluidas son los estándares OMS 2006 en formato LMS '
              '(Peso/Talla, Talla/Edad y Peso/Edad), base técnica de la '
              'Resolución 2465 de 2016. Los puntos de corte y su aplicación '
              'normativa deben validarse contra el anexo oficial antes de uso '
              'clínico.',
            ),
            titulo('Privacidad'),
            parrafo(
              'Los datos se guardan primero en la base SQLite del dispositivo. '
              'Si el promotor inicia sesión con su correo de Firebase, los '
              'registros se copian a su carpeta privada en Cloud Firestore '
              '(promotores/{uid}) únicamente cuando hay conexión. Las reglas de '
              'seguridad impiden que un promotor lea o escriba los datos de '
              'otro. Los casos ROJO generan una alerta en la colección global '
              'alertas_criticas para la brigada. La ubicación se captura solo '
              'si el usuario la solicita. Este prototipo académico no '
              'reemplaza las medidas de protección de datos personales de '
              'menores exigidas por la ley.',
            ),
            titulo('Tecnologías'),
            vineta('Flutter 3.x / Dart con Material 3.'),
            vineta('SQLite local con sqflite y path.'),
            vineta('intl para el formato de fechas.'),
            vineta('geolocator para la captura opcional de GPS.'),
            titulo('Créditos'),
            parrafo(
              'Escuela de Ingeniería de Sistemas · Proyecto académico · '
              'Metodología Scrum (3 sprints). Este entregable corresponde al '
              'Sprint 1 y parte del Sprint 2.',
            ),
          ],
        ),
      ),
    );
  }
}
