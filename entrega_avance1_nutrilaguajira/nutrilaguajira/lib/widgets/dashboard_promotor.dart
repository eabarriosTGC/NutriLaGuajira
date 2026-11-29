import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/models/resumen_zona.dart';
import '../screens/mapa_riesgo_screen.dart';
import '../screens/seleccion_nino_screen.dart';
import '../services/fechas.dart';
import '../services/preferencias_app.dart';
import '../services/sync_manager.dart';
import '../theme/semaforo.dart';
import 'tarjeta_estado_sync.dart';

/// Agregados locales que alimentan el dashboard de inicio (S5.2.2 y S5.2.4).
///
/// Todo sale de SQLite (`Repositorio.contarEvaluacionesDesde`,
/// `contarCasosRojos`, `contarPendientes`, `ultimaEvaluacionFecha` y
/// `resumenPorRancheria`); nada se consulta a Firestore (SC.2).
///
/// Criterio de "esta semana" (S5.2.2): los **últimos 7 días** contados desde el
/// momento de la carga, no la semana calendario. En campo el promotor piensa en
/// "lo que registré estos días", mientras que una semana calendario dejaría el
/// lunes con casi cero registros aunque hubiera tamizado el domingo.
///
/// El rótulo "Alertas pendientes por sincronizar" es el literal del módulo 5 y
/// su número es `Repositorio.contarPendientes()`: los registros locales
/// (infantes y evaluaciones) que todavía no subieron. Es el mismo dato que usa
/// [EstadoSync.pendientes], así que la cifra nunca contradice a la tarjeta de
/// sincronización de abajo.
class ResumenDashboard {
  const ResumenDashboard({
    required this.tamizajesSemana,
    required this.casosRojos,
    required this.pendientes,
    required this.zonas,
    this.ultimoTamizaje,
  });

  final int tamizajesSemana;
  final int casosRojos;
  final int pendientes;

  /// Consolidado por ranchería, tal como lo devuelve el repositorio (S4.5).
  final List<ResumenZona> zonas;

  /// Fecha del último tamizaje registrado en este teléfono (S8.3).
  final DateTime? ultimoTamizaje;

  /// Estado neutro: se muestra mientras carga o si la base no respondió.
  static const ResumenDashboard vacio = ResumenDashboard(
    tamizajesSemana: 0,
    casosRojos: 0,
    pendientes: 0,
    zonas: <ResumenZona>[],
  );
}

/// Resultado de cargar los agregados: los datos y si alguna consulta falló.
class CargaDashboard {
  const CargaDashboard(this.resumen, {this.error = false});

  final ResumenDashboard resumen;
  final bool error;
}

/// Rancherías ordenadas por criticidad: rojos primero, después amarillos.
///
/// El repositorio ya ordena con `ORDER BY rojos DESC, amarillos DESC`; se repite
/// acá para que el dashboard no dependa del orden del SQL (por ejemplo si una
/// prueba inyecta un repositorio en memoria) y para cortar el top.
List<ResumenZona> zonasPorCriticidad(
  Iterable<ResumenZona> zonas, {
  int limite = 5,
}) {
  final ordenadas = List<ResumenZona>.of(zonas)
    ..sort((a, b) {
      final porRojos = b.rojos.compareTo(a.rojos);
      if (porRojos != 0) return porRojos;
      final porAmarillos = b.amarillos.compareTo(a.amarillos);
      if (porAmarillos != 0) return porAmarillos;
      final porTotal = b.total.compareTo(a.total);
      if (porTotal != 0) return porTotal;
      return a.rancheria.toLowerCase().compareTo(b.rancheria.toLowerCase());
    });
  return ordenadas.take(limite).toList(growable: false);
}

/// Dashboard del promotor (módulo 5, S5.1-S5.2.5).
///
/// Es la parte visual de la pantalla de inicio: saludo, tarjetas de resumen,
/// acceso rápido a "Nuevo Tamizaje", termómetro de rancherías y la tarjeta de
/// estado de sincronización enriquecida. `home_screen.dart` conserva el ciclo de
/// vida (carga de agregados, sincronización, cierre de sesión) y le pasa los
/// datos ya resueltos, de modo que este widget no consulta la base desde
/// `build` ni hace polling (S5.2.5).
class DashboardPromotor extends StatelessWidget {
  const DashboardPromotor({
    super.key,
    required this.nombrePromotor,
    required this.estadoSync,
    required this.preferencias,
    this.resumen,
    this.cargando = false,
    this.error = false,
    this.onSincronizar,
    this.onRefrescar,
  });

  /// Nombre del promotor autenticado; ya viene degradado desde `Sesion.nombre`.
  final String nombrePromotor;

  /// Estado de sincronización publicado por `AppServices.sync`.
  final ValueListenable<EstadoSync> estadoSync;

  /// Origen de la última sincronización persistida (S8.4).
  final PreferenciasApp preferencias;

  /// `null` mientras carga: se pinta el esqueleto con guiones.
  final ResumenDashboard? resumen;

  final bool cargando;
  final bool error;

  /// Dispara la sincronización existente; `null` si el servicio no arrancó.
  final VoidCallback? onSincronizar;

  /// Se llama al volver de una pantalla para refrescar los agregados.
  final VoidCallback? onRefrescar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final datos = resumen ?? ResumenDashboard.vacio;
    final zonas = zonasPorCriticidad(datos.zonas);

    String valor(int numero) => cargando ? '—' : '$numero';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Saludo y nombre del promotor (S5.2.1).
        Text(
          'Hola, $nombrePromotor',
          key: const Key('saludo-promotor'),
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Panel del promotor · todo guardado en este teléfono',
          style: TextStyle(color: esquema.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        if (error) ...[
          _AvisoError(esquema: esquema),
          const SizedBox(height: 12),
        ],

        // 2. Tarjetas de resumen (S5.2.2).
        _TarjetaResumen(
          key: const Key('resumen-tamizajes-semana'),
          icono: Icons.assignment_turned_in_outlined,
          valor: valor(datos.tamizajesSemana),
          etiqueta: 'Tamizajes esta semana',
          detalle: 'Últimos 7 días',
        ),
        const SizedBox(height: 10),
        _TarjetaResumen(
          key: const Key('resumen-casos-rojos'),
          icono: Icons.warning_amber_rounded,
          colorValor: Semaforo.rojo,
          valor: valor(datos.casosRojos),
          etiqueta: 'Casos Rojos detectados',
          detalle: 'Desnutrición aguda en este dispositivo',
        ),
        const SizedBox(height: 10),
        _TarjetaResumen(
          key: const Key('resumen-pendientes'),
          icono: Icons.cloud_upload_outlined,
          valor: valor(datos.pendientes),
          etiqueta: 'Alertas pendientes por sincronizar',
          detalle: 'Registros locales sin subir a la nube',
        ),
        const SizedBox(height: 20),

        // 3. Acceso rápido y destacado (S5.2.3).
        _AccesoNuevoTamizaje(
          onTap: () => _abrir(context, const SeleccionNinoScreen()),
        ),
        const SizedBox(height: 24),

        // 4. Termómetro de rancherías por criticidad (S5.2.4).
        _Termometro(
          zonas: zonas,
          cargando: cargando,
          onVerMapa: () => _abrir(context, const MapaRiesgoScreen()),
        ),
        const SizedBox(height: 24),

        // 5. Tarjeta de estado de sincronización enriquecida (S5.2.5, módulo 8).
        Text(
          'Sincronización',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: esquema.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<EstadoSync>(
          valueListenable: estadoSync,
          builder: (context, estado, _) => TarjetaEstadoSync(
            estado: estado,
            ultimoTamizaje: datos.ultimoTamizaje,
            ultimaSincronizacion:
                estado.ultimaSincronizacion ??
                preferencias.ultimaSincronizacion,
            onSincronizar: onSincronizar,
          ),
        ),
      ],
    );
  }

  /// Abre [destino] y avisa al inicio para que recargue los agregados.
  Future<void> _abrir(BuildContext context, Widget destino) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => destino));
    onRefrescar?.call();
  }
}

/// Aviso discreto: la pantalla sigue usable aunque la base no responda.
class _AvisoError extends StatelessWidget {
  const _AvisoError({required this.esquema});

  final ColorScheme esquema;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('dashboard-error'),
      color: esquema.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: esquema.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No se pudieron leer los totales locales. Desliza hacia abajo '
                'para reintentar.',
                style: TextStyle(fontSize: 13, color: esquema.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de resumen: número grande y rótulo literal del módulo 5.
class _TarjetaResumen extends StatelessWidget {
  const _TarjetaResumen({
    super.key,
    required this.icono,
    required this.valor,
    required this.etiqueta,
    required this.detalle,
    this.colorValor,
  });

  final IconData icono;
  final String valor;
  final String etiqueta;
  final String detalle;
  final Color? colorValor;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: esquema.primaryContainer,
              child: Icon(icono, size: 24, color: esquema.onPrimaryContainer),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    etiqueta,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detalle,
                    style: TextStyle(
                      fontSize: 12,
                      color: esquema.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              valor,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                color: colorValor ?? esquema.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Acceso rápido: el elemento más prominente de la pantalla (S5.2.3).
class _AccesoNuevoTamizaje extends StatelessWidget {
  const _AccesoNuevoTamizaje({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final colorTexto = esquema.onPrimary;
    return Semantics(
      button: true,
      label: 'Nuevo Tamizaje',
      child: Card(
        key: const Key('nuevo-tamizaje'),
        color: esquema.primary,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            child: Row(
              children: [
                Icon(Icons.monitor_heart_outlined, size: 42, color: colorTexto),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nuevo Tamizaje',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: colorTexto,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Registrar infante y evaluación antropométrica',
                        style: TextStyle(fontSize: 13, color: colorTexto),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 32, color: colorTexto),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Termómetro/ranking de rancherías con más riesgo (S5.2.4).
///
/// No dibuja un mapa de teselas (eso es el módulo 4 en `MapaRiesgoScreen`): acá
/// se muestra el top ordenado por criticidad con una barra proporcional a los
/// casos de cada color del semáforo.
class _Termometro extends StatelessWidget {
  const _Termometro({
    required this.zonas,
    required this.cargando,
    required this.onVerMapa,
  });

  final List<ResumenZona> zonas;
  final bool cargando;
  final VoidCallback onVerMapa;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Rancherías con más riesgo',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: esquema.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Ordenadas por casos rojos y amarillos registrados en este teléfono.',
          style: TextStyle(fontSize: 12, color: esquema.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        if (zonas.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.map_outlined, color: esquema.outline),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      cargando
                          ? 'Cargando rancherías…'
                          : 'Aún no hay tamizajes por ranchería.',
                      style: TextStyle(
                        fontSize: 13,
                        color: esquema.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < zonas.length; i++) ...[
                    if (i > 0) const Divider(height: 12),
                    _FilaTermometro(zona: zonas[i]),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('ver-mapa-completo'),
            onPressed: onVerMapa,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Ver mapa completo'),
          ),
        ),
      ],
    );
  }
}

/// Una ranchería del termómetro: nombre, conteos y barra proporcional.
class _FilaTermometro extends StatelessWidget {
  const _FilaTermometro({required this.zona});

  final ResumenZona zona;

  String _plural(int cantidad, String singular, String plural) =>
      '$cantidad ${cantidad == 1 ? singular : plural}';

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final total = zona.total;

    return Padding(
      key: Key('zona-${zona.rancheria}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  zona.rancheria,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${_plural(zona.rojos, 'rojo', 'rojos')} · '
                '${_plural(zona.amarillos, 'amarillo', 'amarillos')}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Row(
              children: total <= 0
                  ? [
                      Expanded(
                        child: Container(
                          height: 10,
                          color: esquema.surfaceContainerHighest,
                        ),
                      ),
                    ]
                  : [
                      if (zona.rojos > 0)
                        Expanded(
                          flex: zona.rojos,
                          child: Container(height: 10, color: Semaforo.rojo),
                        ),
                      if (zona.amarillos > 0)
                        Expanded(
                          flex: zona.amarillos,
                          child: Container(
                            height: 10,
                            color: Semaforo.amarillo,
                          ),
                        ),
                      if (zona.verdes > 0)
                        Expanded(
                          flex: zona.verdes,
                          child: Container(height: 10, color: Semaforo.verde),
                        ),
                    ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${_plural(total, 'tamizaje', 'tamizajes')} · último '
            '${Fechas.corta(zona.ultimaFecha)}',
            style: TextStyle(fontSize: 11, color: esquema.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
