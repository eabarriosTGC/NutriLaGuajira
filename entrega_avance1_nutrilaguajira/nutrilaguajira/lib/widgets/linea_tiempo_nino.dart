import 'package:flutter/material.dart';

import '../data/models/alerta_pendiente.dart';
import '../data/models/evaluacion.dart';
import '../services/fechas.dart';
import '../services/formato_z.dart';
import '../theme/semaforo.dart';
import 'componentes.dart';

/// Tipo de evento que puede aparecer en la línea de tiempo (S3.3).
///
/// Cada tipo trae su etiqueta visible y el ícono que lo identifica. No existe
/// un tipo "tamizaje creado" separado: los eventos siempre se derivan de datos
/// persistidos, nunca se inventan.
enum TipoEventoTimeline {
  /// Tamizaje antropométrico registrado (`Evaluacion`).
  tamizaje('Tamizaje', Icons.monitor_weight_outlined),

  /// Alerta SMS de desnutrición aguda encolada (`AlertaPendiente`).
  alerta('Alerta SMS', Icons.sms_outlined),

  /// Cambio de estado ya registrado en los datos (envío/fallo de una alerta).
  cambioEstado('Cambio de estado', Icons.published_with_changes);

  const TipoEventoTimeline(this.etiqueta, this.icono);

  final String etiqueta;
  final IconData icono;
}

/// Un evento ya normalizado de la línea de tiempo, listo para dibujar.
@immutable
class EventoTimeline {
  const EventoTimeline({
    required this.fecha,
    required this.tipo,
    required this.nota,
    this.colorSemaforo,
    this.etiquetaSemaforo,
  });

  /// Fecha del evento; es la clave de orden (descendente).
  final DateTime fecha;

  final TipoEventoTimeline tipo;

  /// Nota breve del evento (S3.3), p. ej. `Peso 8.80 kg, Z: -2.27`.
  final String nota;

  /// Clave del semáforo ('rojo' | 'amarillo' | 'verde') cuando aplica.
  final String? colorSemaforo;

  /// Texto del chip del semáforo (p. ej. 'ROJO').
  final String? etiquetaSemaforo;

  /// Línea completa del evento (`Tamizaje: Peso 8.80 kg, Z: -2.27`).
  String get descripcion => '${tipo.etiqueta}: $nota';
}

/// Claves de semáforo válidas. `Semaforo.fondoDesdeClave` cae en verde ante
/// una clave desconocida, así que aquí se valida antes de pintar: un valor
/// inesperado no debe mostrar un color que afirme "todo bien".
const Set<String> _clavesSemaforo = {'rojo', 'amarillo', 'verde'};

String? _claveSemaforo(String? valor) {
  if (valor == null) return null;
  final clave = valor.trim().toLowerCase();
  return _clavesSemaforo.contains(clave) ? clave : null;
}

/// Fusión y orden de las dos fuentes de la línea de tiempo (S3.1-S3.3).
///
/// Reglas:
///  - `evaluaciones` aportan un evento [TipoEventoTimeline.tamizaje] en `fecha`
///    con el color del semáforo y la nota `Peso X kg, Z: Y`.
///  - `alertas` aportan un evento [TipoEventoTimeline.alerta] en
///    `fechaCreacion` con la severidad, el estado y el color si la severidad es
///    una clave del semáforo.
///  - Los "cambios de estado" solo se derivan de hechos persistidos: una
///    alerta con `fechaEnvio` registrado y estado distinto de pendiente genera
///    un evento [TipoEventoTimeline.cambioEstado] en `fechaEnvio`.
///
/// `Evaluacion.updatedAt` **no** genera eventos a propósito: el repositorio lo
/// escribe al insertar y al marcar como sincronizado (`repositorio.dart`), así
/// que no representa una corrección hecha por el promotor y mostrarlo como
/// "cambio de estado" sería inventar información.
///
/// El resultado va del más reciente al más antiguo y es estable: ante fechas
/// iguales desempata por tipo (tamizaje < alerta < cambio de estado) y luego
/// por nota.
List<EventoTimeline> fusionarYOrdenar({
  required List<Evaluacion> evaluaciones,
  required List<AlertaPendiente> alertas,
}) {
  final eventos = <EventoTimeline>[
    for (final evaluacion in evaluaciones) _eventoTamizaje(evaluacion),
    for (final alerta in alertas) ..._eventosAlerta(alerta),
  ];

  eventos.sort((a, b) {
    final porFecha = b.fecha.compareTo(a.fecha);
    if (porFecha != 0) return porFecha;
    final porTipo = a.tipo.index.compareTo(b.tipo.index);
    if (porTipo != 0) return porTipo;
    return a.nota.compareTo(b.nota);
  });

  return eventos;
}

EventoTimeline _eventoTamizaje(Evaluacion evaluacion) {
  final color = _claveSemaforo(evaluacion.color);
  return EventoTimeline(
    fecha: evaluacion.fecha,
    tipo: TipoEventoTimeline.tamizaje,
    // Mismos formatos que el resto de la app: peso a 2 decimales
    // (`resultado_screen`) y Z con `formatearZ`.
    nota:
        'Peso ${evaluacion.pesoKg.toStringAsFixed(2)} kg, '
        'Z: ${formatearZ(evaluacion.zPesoTalla)}',
    colorSemaforo: color,
    etiquetaSemaforo: color == null ? null : evaluacion.clasificacion,
  );
}

List<EventoTimeline> _eventosAlerta(AlertaPendiente alerta) {
  final color = _claveSemaforo(alerta.severidad);
  final eventos = <EventoTimeline>[
    EventoTimeline(
      fecha: alerta.fechaCreacion,
      tipo: TipoEventoTimeline.alerta,
      nota:
          'Severidad: ${alerta.severidad} · '
          'Estado: ${alerta.estado.etiqueta}',
      colorSemaforo: color,
      etiquetaSemaforo: color == null ? null : alerta.severidad,
    ),
  ];

  final fechaEnvio = alerta.fechaEnvio;
  if (fechaEnvio != null && alerta.estado != EstadoAlerta.pendiente) {
    eventos.add(
      EventoTimeline(
        fecha: fechaEnvio,
        tipo: TipoEventoTimeline.cambioEstado,
        nota: 'Alerta marcada como ${alerta.estado.etiqueta}',
      ),
    );
  }

  return eventos;
}

/// Línea de tiempo vertical de la ficha del niño (módulo 3, S3.1-S3.3).
///
/// Contrato fijo para el módulo 3: recibe las evaluaciones del infante (más
/// reciente primero) y sus alertas SMS; el timeline las intercala con los
/// cambios de estado en una sola lista ordenada del más reciente al más
/// antiguo. Toda la información ya está en memoria: el widget no consulta la
/// base (SC.2).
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
    final esquema = Theme.of(context).colorScheme;
    final eventos = fusionarYOrdenar(
      evaluaciones: evaluaciones,
      alertas: alertas,
    );

    if (eventos.isEmpty) {
      return const PanelVacio(
        icono: Icons.timeline,
        titulo: 'Línea de tiempo',
        mensaje:
            'Cuando registre un tamizaje o se encole una alerta aparecerán '
            'aquí, del evento más reciente al más antiguo.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.timeline, size: 20, color: esquema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Línea de tiempo',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < eventos.length; i++)
          _FilaTimeline(evento: eventos[i], esUltimo: i == eventos.length - 1),
      ],
    );
  }
}

/// Un renglón del timeline: riel vertical con el ícono del tipo a la izquierda
/// y la tarjeta con fecha, nota y chip del semáforo a la derecha.
class _FilaTimeline extends StatelessWidget {
  const _FilaTimeline({required this.evento, required this.esUltimo});

  final EventoTimeline evento;
  final bool esUltimo;

  static const double _anchoRiel = 40;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final color = evento.colorSemaforo;
    final fondo = color == null
        ? esquema.primaryContainer
        : Semaforo.fondoDesdeClave(color);
    final sobreFondo = color == null
        ? esquema.onPrimaryContainer
        : Semaforo.textoDesdeClave(color);

    return Semantics(
      label: '${evento.descripcion}. ${Fechas.conHora(evento.fecha)}.',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _anchoRiel,
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: fondo,
                    child: Icon(evento.tipo.icono, size: 16, color: sobreFondo),
                  ),
                  if (!esUltimo)
                    Expanded(
                      child: Container(width: 2, color: esquema.outlineVariant),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: esUltimo ? 0 : 12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                evento.tipo.etiqueta,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              Fechas.conHora(evento.fecha),
                              style: TextStyle(
                                fontSize: 12,
                                color: esquema.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(evento.nota, style: const TextStyle(fontSize: 14)),
                        if (color != null &&
                            evento.etiquetaSemaforo != null) ...[
                          const SizedBox(height: 8),
                          ChipSemaforo(
                            claveColor: color,
                            etiqueta: evento.etiquetaSemaforo!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
