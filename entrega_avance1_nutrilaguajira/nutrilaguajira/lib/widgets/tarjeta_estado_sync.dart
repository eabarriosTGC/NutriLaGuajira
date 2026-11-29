import 'package:flutter/material.dart';

import '../services/fechas.dart';
import '../services/sync_manager.dart';
import 'componentes.dart';

/// Tarjeta de estado de sincronización enriquecida (módulo 8, S8.1-S8.4).
///
/// Contrato fijo para el módulo 8: el dashboard le pasa el estado ya resuelto
/// (sin consultar Firestore) y la tarjeta dibuja nube/check, pendientes, último
/// tamizaje, última subida confirmada y el conteo de fichas heredadas.
///
/// Decisión sobre el indicador visual (S8.1): `EstadoSync.todoSincronizado`
/// solo mira `pendientes == 0`. Eso no basta para afirmar "Todo sincronizado",
/// porque sin red los registros nunca llegaron a Firestore. Por eso se
/// distinguen cuatro estados, en este orden:
///
///  1. [estado] en curso -> "Sincronizando…" (`Icons.cloud_sync`).
///  2. Hay pendientes     -> "Datos solo en este teléfono" (`Icons.cloud_off`),
///     que es cierto con o sin red y es la información accionable.
///  3. Sin pendientes y sin red -> "Sin conexión" (`Icons.cloud_off`): todo
///     está guardado localmente, pero no se puede afirmar que esté en la nube.
///  4. Sin pendientes y con red -> "Todo sincronizado" (`Icons.cloud_done`).
///
/// Las fechas se muestran con el formato centralizado de [Fechas]; este widget
/// nunca lee preferencias ni la base: solo pinta lo que recibe.
class TarjetaEstadoSync extends StatelessWidget {
  const TarjetaEstadoSync({
    super.key,
    required this.estado,
    this.ultimoTamizaje,
    this.onSincronizar,
  });

  final EstadoSync estado;

  /// Fecha del último tamizaje registrado (`Repositorio.ultimaEvaluacionFecha`).
  final DateTime? ultimoTamizaje;

  final VoidCallback? onSincronizar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    final IconData icono;
    final String titulo;
    Color color = esquema.primary;

    if (estado.sincronizando) {
      icono = Icons.cloud_sync;
      titulo = 'Sincronizando…';
    } else if (!estado.todoSincronizado) {
      icono = Icons.cloud_off;
      color = esquema.tertiary;
      titulo = 'Datos solo en este teléfono';
    } else if (estado.fichasHeredadas > 0) {
      icono = Icons.cloud_done;
      color = esquema.tertiary;
      titulo = 'Sin pendientes de tu cuenta';
    } else if (!estado.enLinea) {
      icono = Icons.cloud_off;
      color = esquema.onSurfaceVariant;
      titulo = 'Sin conexión';
    } else {
      icono = Icons.cloud_done;
      titulo = 'Todo sincronizado';
    }

    final pendientes = estado.pendientes;
    final ultimaSync = estado.ultimaSubidaConfirmada;
    final sinAutor = estado.fichasHeredadas;
    final mensaje = estado.mensaje;

    return Card(
      key: const Key('tarjeta-estado-sync'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icono, size: 32, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    titulo,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilaDato(
              etiqueta: 'Pendientes por subir',
              valor: pendientes == 1 ? '1 registro' : '$pendientes registros',
              icono: Icons.cloud_upload_outlined,
            ),
            FilaDato(
              etiqueta: 'Último tamizaje',
              valor: ultimoTamizaje == null
                  ? 'Sin tamizajes registrados'
                  : Fechas.conHora(ultimoTamizaje!),
              icono: Icons.monitor_weight_outlined,
            ),
            FilaDato(
              etiqueta: 'Última subida confirmada',
              valor: ultimaSync == null
                  ? 'Nunca se subió desde esta cuenta'
                  : Fechas.conHora(ultimaSync),
              icono: Icons.history,
            ),
            if (sinAutor > 0)
              FilaDato(
                etiqueta: 'Fichas heredadas pendientes de revisión',
                valor: sinAutor == 1
                    ? '1 ficha (solo conteo)'
                    : '$sinAutor fichas (solo conteo)',
                icono: Icons.help_outline,
              ),
            if (mensaje != null && mensaje.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                mensaje,
                key: const Key('sync-mensaje'),
                style: TextStyle(fontSize: 12, color: esquema.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('sync-boton'),
                // Deshabilitado si no hay callback o si ya hay una
                // sincronización en curso (evita envíos duplicados).
                onPressed: estado.sincronizando ? null : onSincronizar,
                icon: const Icon(Icons.sync),
                label: const Text('Sincronizar ahora'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
