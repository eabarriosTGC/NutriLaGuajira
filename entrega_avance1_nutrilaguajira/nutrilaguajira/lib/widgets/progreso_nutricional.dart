import 'package:flutter/material.dart';

import '../data/models/evaluacion.dart';
import '../services/formato_z.dart';
import '../theme/semaforo.dart';
import 'componentes.dart';

/// Eje horizontal de la barra de progreso, en unidades de Z Peso/Talla.
///
/// El rango se fijó en Z = -4 .. +1: por debajo de -4 el motor ya está en
/// desnutrición aguda severa y por encima de +1 está la brecha conocida de
/// exceso de peso (no implementada en el Avance 1). Todo valor fuera del rango
/// se clampea a los extremos para que el marcador nunca se salga de la barra.
const double zBarraMinimo = -4.0;
const double zBarraMaximo = 1.0;

/// Puntos de corte del semáforo, idénticos a los del motor congelado
/// (`NutricionService.zRojoModerado` / `zAmarillo`):
///  - Z < -2        -> rojo (desnutrición aguda moderada o severa)
///  - -2 <= Z < -1  -> amarillo (riesgo)
///  - Z >= -1       -> verde (adecuado)
///
/// Ojo con los bordes: -2,00 exacto es AMARILLO (así lo clasifica el motor y
/// así lo fija `test/resolucion_2465_test.dart`); -1,00 exacto es VERDE.
const double zCorteRojoAmarillo = -2.0;
const double zCorteAmarilloVerde = -1.0;

/// Tolerancia de tendencia, en unidades de Z Peso/Talla.
///
/// Una diferencia de hasta 0,05 Z se considera "Estable". Justificación: 0,05 Z
/// es el orden de magnitud del error de medición en campo (100 g de peso o
/// ~0,4 cm de talla en el rango de 6 a 59 meses), y el motor clasifica con el Z
/// redondeado a 2 decimales. Afirmar "Z P/T subió" o "Z P/T bajó" por debajo de ese
/// umbral sería leer ruido de medición como tendencia clínica.
const double toleranciaTendencia = 0.05;

/// Gris neutro de la tendencia "Estable" (S2.4: "→ (Gris)").
const Color grisTendencia = Color(0xFF6B7280);

/// Zona del semáforo (`'rojo'` | `'amarillo'` | `'verde'`) para un Z P/T.
///
/// Se deriva solo del Z P/T y de los mismos cortes del motor: la tarjeta
/// muestra la posición del niño en el eje P/T, así que el color del marcador y
/// el de la zona donde cae siempre coinciden con la barra.
String zonaDesdeZ(double z) {
  if (z < zCorteRojoAmarillo) return 'rojo';
  if (z < zCorteAmarilloVerde) return 'amarillo';
  return 'verde';
}

/// Posición (0.0 .. 1.0) de un Z P/T dentro de la barra segmentada.
///
/// Mapeo lineal de [zBarraMinimo] -> 0.0 y [zBarraMaximo] -> 1.0. Los cortes
/// del semáforo quedan en 0.4 (Z = -2) y 0.6 (Z = -1). Los valores fuera del
/// eje se **clampean**: la función nunca devuelve un valor fuera de 0..1.
double posicionEnBarra(double z) {
  final proporcion = (z - zBarraMinimo) / (zBarraMaximo - zBarraMinimo);
  return proporcion.clamp(0.0, 1.0).toDouble();
}

/// Tendencia del Z P/T entre la última evaluación y la anterior (S2.4, S2.5).
enum TendenciaProgreso {
  /// El Z P/T subió por encima de [toleranciaTendencia].
  mejorando('Z P/T subió', '↗', grisTendencia),

  /// La diferencia está dentro de [toleranciaTendencia].
  estable('Z P/T estable', '→', grisTendencia),

  /// El Z P/T bajó por debajo de [toleranciaTendencia].
  enRiesgo('Z P/T bajó', '↘', grisTendencia);

  const TendenciaProgreso(this.etiqueta, this.flecha, this.color);

  /// Texto corto literal que se muestra junto a la flecha.
  final String etiqueta;

  /// Glifo de la flecha: ↗, → o ↘.
  final String flecha;

  final Color color;
}

/// Compara el Z P/T actual contra el anterior.
///
/// Devuelve `null` cuando no hay evaluación anterior: con una sola medición no
/// se puede afirmar ninguna tendencia (no se inventa "Estable").
///
/// La diferencia se redondea a 2 decimales antes de compararla con
/// [toleranciaTendencia], igual que el motor clasifica el Z, para que los
/// bordes no dependan del error de coma flotante (p. ej. -2,00 - (-2,05)).
TendenciaProgreso? tendenciaEntre({
  required double? anterior,
  required double actual,
}) {
  if (anterior == null) return null;
  final diferencia = _redondear2(actual - anterior);
  if (diferencia > toleranciaTendencia) return TendenciaProgreso.mejorando;
  if (diferencia < -toleranciaTendencia) return TendenciaProgreso.enRiesgo;
  return TendenciaProgreso.estable;
}

double _redondear2(double valor) => (valor * 100).roundToDouble() / 100;

/// Copia del historial ordenada de la evaluación más antigua a la más reciente.
///
/// `Repositorio.historial(ninoId:)` ya entrega el historial por `fecha DESC`,
/// pero la tarjeta no depende de ese contrato: ordena explícitamente y usa el
/// `id` como desempate para que dos tamizajes con la misma fecha (capturados el
/// mismo día) tengan un orden estable y reproducible.
List<Evaluacion> ordenarPorFechaAscendente(List<Evaluacion> evaluaciones) {
  final copia = List<Evaluacion>.of(evaluaciones);
  copia.sort((a, b) {
    final porFecha = a.fecha.compareTo(b.fecha);
    if (porFecha != 0) return porFecha;
    return (a.id ?? 0).compareTo(b.id ?? 0);
  });
  return copia;
}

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
    final ordenadas = ordenarPorFechaAscendente(evaluaciones);

    if (ordenadas.isEmpty) {
      return const PanelVacio(
        icono: Icons.speed,
        titulo: 'Sin evaluaciones registradas',
        mensaje:
            'Registre un tamizaje para ver la barra de progreso y la '
            'tendencia del niño.',
      );
    }

    final ultima = ordenadas.last;
    final anterior = ordenadas.length >= 2
        ? ordenadas[ordenadas.length - 2]
        : null;
    final tendencia = tendenciaEntre(
      anterior: anterior?.zPesoTalla,
      actual: ultima.zPesoTalla,
    );

    final esquema = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.speed, size: 20, color: esquema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Progreso nutricional',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _BarraProgreso(z: ultima.zPesoTalla),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  'Z P/T: ${formatearZ(ultima.zPesoTalla)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (tendencia != null) ...[
                  Text(
                    tendencia.flecha,
                    style: TextStyle(
                      color: tendencia.color,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tendencia.etiqueta,
                    style: TextStyle(
                      color: tendencia.color,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ] else
                  Flexible(
                    child: Text(
                      'Registre otra medición para ver la tendencia.',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 13,
                        color: esquema.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Barra segmentada rojo (izquierda) / amarillo (centro) / verde (derecha) con
/// el marcador en la posición del Z P/T recibido.
class _BarraProgreso extends StatelessWidget {
  const _BarraProgreso({required this.z});

  final double z;

  static const double _altoBarra = 18;
  static const double _altoMarcador = 28;

  @override
  Widget build(BuildContext context) {
    final posicion = posicionEnBarra(z);
    final colorMarcador = Semaforo.fondoDesdeClave(zonaDesdeZ(z));

    return Semantics(
      label:
          'Barra de progreso nutricional. Z peso talla ${formatearZ(z)}, '
          'zona ${zonaDesdeZ(z)}.',
      child: LayoutBuilder(
        builder: (context, restricciones) {
          return SizedBox(
            height: _altoMarcador,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  key: const Key('progreso-barra'),
                  left: 0,
                  right: 0,
                  top: (_altoMarcador - _altoBarra) / 2,
                  height: _altoBarra,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Los flex reproducen el eje: rojo de -4 a -2 (2/5),
                        // amarillo de -2 a -1 (1/5) y verde de -1 a +1 (2/5).
                        Expanded(
                          flex: 40,
                          child: ColoredBox(color: Semaforo.rojo),
                        ),
                        Expanded(
                          flex: 20,
                          child: ColoredBox(color: Semaforo.amarillo),
                        ),
                        Expanded(
                          flex: 40,
                          child: ColoredBox(color: Semaforo.verde),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: posicion * restricciones.maxWidth,
                  top: 0,
                  child: FractionalTranslation(
                    // Centra el marcador sobre la posición calculada. En los
                    // extremos (0.0 y 1.0) sobresale medio marcador, pero el
                    // Stack no recorta (clipBehavior: none) y el padding de la
                    // tarjeta lo mantiene visible.
                    translation: const Offset(-0.5, 0),
                    child: SizedBox(
                      key: const Key('progreso-marcador'),
                      width: _altoMarcador,
                      height: _altoMarcador,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colorMarcador,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
