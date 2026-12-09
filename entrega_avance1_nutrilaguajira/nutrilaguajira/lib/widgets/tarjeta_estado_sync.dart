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
/// Decisión sobre el indicador visual (S2, S3 y S8.1): «cero pendientes
/// locales», «lectura confirmada del servidor» y «sin conexión» son tres hechos
/// distintos y se pintan como tres estados distintos. `todoSincronizado` solo
/// mira `pendientes == 0`; afirmar que existe una copia remota exige
/// [EstadoSync.lecturaRemota] confirmada, porque sin red los registros nunca
/// llegaron a Firestore. Los estados, en este orden:
///
///  1. [estado] en curso -> "Sincronizando…" (`Icons.cloud_sync`).
///  2. Hay pendientes     -> "Datos solo en este teléfono" (`Icons.cloud_off`),
///     que es cierto con o sin red y es la información accionable.
///  3. Sin red            -> "Sin conexión" (`Icons.cloud_off`): todo está
///     guardado localmente, pero no se puede afirmar nada de la nube.
///  4. Lectura confirmada y alguna subida confirmada -> "Todo sincronizado"
///     (`Icons.cloud_done`). Es el único estado que usa ese título.
///  5. Lectura confirmada sin subidas propias -> "Lectura del servidor
///     confirmada" (`Icons.cloud_done`): la cuenta puede haberse recuperado en
///     un teléfono nuevo y nunca haber subido desde aquí.
///  6. Lectura no confirmada -> "El servidor no confirmó la última lectura"
///     (`Icons.cloud_off`).
///  7. Sin lectura remota -> "Sin pendientes de tu cuenta" (`Icons.cloud_queue`):
///     cero pendientes locales, sin ninguna señal de la nube. También agrupa el
///     aviso de fichas heredadas.
///
/// Como consecuencia (S2), el título "Todo sincronizado" nunca co-existe con la
/// fila "Nunca se subió desde esta cuenta".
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

    final ultimaSync = estado.ultimaSubidaConfirmada;

    if (estado.sincronizando) {
      icono = Icons.cloud_sync;
      titulo = 'Sincronizando…';
    } else if (!estado.todoSincronizado) {
      icono = Icons.cloud_off;
      color = esquema.tertiary;
      titulo = 'Datos solo en este teléfono';
    } else if (!estado.enLinea) {
      // Va antes que cualquier afirmación sobre la cuenta: sin red no se sabe
      // nada de la nube, ni con fichas heredadas (S3).
      icono = Icons.cloud_off;
      color = esquema.onSurfaceVariant;
      titulo = 'Sin conexión';
    } else if (estado.lecturaRemota == LecturaRemota.confirmada &&
        ultimaSync != null) {
      icono = Icons.cloud_done;
      titulo = 'Todo sincronizado';
    } else if (estado.lecturaRemota == LecturaRemota.confirmada) {
      icono = Icons.cloud_done;
      titulo = 'Lectura del servidor confirmada';
    } else if (estado.lecturaRemota == LecturaRemota.noConfirmada) {
      icono = Icons.cloud_off;
      color = esquema.tertiary;
      titulo = 'El servidor no confirmó la última lectura';
    } else {
      // Cero pendientes locales, sin ninguna señal del servidor: se dice lo
      // que se sabe y no se promete una copia remota (S2).
      icono = Icons.cloud_queue;
      color = esquema.onSurfaceVariant;
      titulo = 'Sin pendientes de tu cuenta';
    }

    final pendientes = estado.pendientes;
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
