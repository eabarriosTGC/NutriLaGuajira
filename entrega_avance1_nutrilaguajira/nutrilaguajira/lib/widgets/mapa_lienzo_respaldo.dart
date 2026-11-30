import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/models/resumen_zona.dart';
import '../theme/semaforo.dart';

/// Criticidad de una ranchería en el mapa (S4.6).
enum ClaveCriticidad { rojo, amarillo, verde }

/// Precedencia S4.6: rojo manda sobre amarillo y verde, y amarillo sobre verde.
///
/// Es una función pura para poder probarla sin montar la pantalla.
ClaveCriticidad criticidadDe(ResumenZona zona) {
  if (zona.rojos > 0) return ClaveCriticidad.rojo;
  if (zona.amarillos > 0) return ClaveCriticidad.amarillo;
  return ClaveCriticidad.verde;
}

/// Color congelado del semáforo (`lib/theme/semaforo.dart`) para la criticidad.
Color colorCriticidad(ClaveCriticidad clave) {
  switch (clave) {
    case ClaveCriticidad.rojo:
      return Semaforo.rojo;
    case ClaveCriticidad.amarillo:
      return Semaforo.amarillo;
    case ClaveCriticidad.verde:
      return Semaforo.verde;
  }
}

/// Texto legible encima de [colorCriticidad] (negro sobre amarillo).
Color textoCriticidad(ClaveCriticidad clave) =>
    clave == ClaveCriticidad.amarillo ? const Color(0xFF1A1A1A) : Colors.white;

/// Clave persistida del semáforo, para reutilizar `ChipSemaforo`.
String claveSemaforo(ClaveCriticidad clave) {
  switch (clave) {
    case ClaveCriticidad.rojo:
      return 'rojo';
    case ClaveCriticidad.amarillo:
      return 'amarillo';
    case ClaveCriticidad.verde:
      return 'verde';
  }
}

/// Leyenda corta de la criticidad de una ranchería.
String etiquetaCriticidad(ClaveCriticidad clave) {
  switch (clave) {
    case ClaveCriticidad.rojo:
      return 'Casos rojos detectados';
    case ClaveCriticidad.amarillo:
      return 'Casos en riesgo';
    case ClaveCriticidad.verde:
      return 'Todo normal';
  }
}

/// Caja geográfica de un conjunto de rancherías con GPS.
///
/// El lienzo de respaldo no conoce proyecciones: dibuja cada punto en posición
/// relativa dentro de esta caja, con el norte arriba.
class ExtensionGeografica {
  const ExtensionGeografica({
    required this.latitudMinima,
    required this.latitudMaxima,
    required this.longitudMinima,
    required this.longitudMaxima,
  });

  factory ExtensionGeografica.de(Iterable<ResumenZona> zonas) {
    final puntos = zonas.where((z) => z.tieneUbicacionCritico).toList();
    if (puntos.isEmpty) {
      return const ExtensionGeografica(
        latitudMinima: 0,
        latitudMaxima: 0,
        longitudMinima: 0,
        longitudMaxima: 0,
      );
    }
    var latitudMinima = puntos.first.latitudCritico!;
    var latitudMaxima = latitudMinima;
    var longitudMinima = puntos.first.longitudCritico!;
    var longitudMaxima = longitudMinima;
    for (final zona in puntos.skip(1)) {
      latitudMinima = math.min(latitudMinima, zona.latitudCritico!);
      latitudMaxima = math.max(latitudMaxima, zona.latitudCritico!);
      longitudMinima = math.min(longitudMinima, zona.longitudCritico!);
      longitudMaxima = math.max(longitudMaxima, zona.longitudCritico!);
    }
    return ExtensionGeografica(
      latitudMinima: latitudMinima,
      latitudMaxima: latitudMaxima,
      longitudMinima: longitudMinima,
      longitudMaxima: longitudMaxima,
    );
  }

  final double latitudMinima;
  final double latitudMaxima;
  final double longitudMinima;
  final double longitudMaxima;

  /// Posición relativa (0..1, 0..1) del punto; el origen está arriba a la
  /// izquierda, así que la latitud se invierte para que el norte quede arriba.
  Offset relativa(double latitud, double longitud) {
    final ancho = longitudMaxima - longitudMinima;
    final alto = latitudMaxima - latitudMinima;
    final x = ancho <= 0 ? 0.5 : (longitud - longitudMinima) / ancho;
    final y = alto <= 0 ? 0.5 : 1 - (latitud - latitudMinima) / alto;
    return Offset(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));
  }
}

/// Lienzo de respaldo sin conexión (S4.4 / SC.4).
///
/// Dibuja cada ranchería como un círculo del color de su criticidad, en
/// posición relativa a la caja geográfica de los puntos. No descarga nada y no
/// puede fallar por falta de red. Cada círculo es tocable.
class MapaLienzoRespaldo extends StatelessWidget {
  const MapaLienzoRespaldo({
    super.key,
    required this.zonas,
    required this.alTocar,
  });

  /// Rancherías a dibujar. Las que no tengan GPS se ignoran aquí: la pantalla
  /// las lista aparte para no perderlas del reporte.
  final List<ResumenZona> zonas;

  final ValueChanged<ResumenZona> alTocar;

  /// Radio del círculo pintado.
  static const double radioPunto = 18;

  /// Área táctil cuadrada alrededor de cada círculo (mínimo recomendado 44).
  static const double areaTactil = 48;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final conUbicacion = zonas
        .where((z) => z.tieneUbicacionCritico)
        .toList(growable: false);
    final extension = ExtensionGeografica.de(conUbicacion);

    return LayoutBuilder(
      builder: (context, restricciones) {
        final ancho = restricciones.hasBoundedWidth
            ? restricciones.maxWidth
            : 320.0;
        final alto = restricciones.hasBoundedHeight
            ? restricciones.maxHeight
            : 320.0;

        final puntos = [
          for (final zona in conUbicacion)
            (zona: zona, centro: _centro(extension, zona, ancho, alto)),
        ];

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _LienzoPainter(
                  fondo: esquema.surfaceContainerHighest,
                  rejilla: esquema.outlineVariant,
                  puntos: [
                    for (final punto in puntos)
                      (
                        centro: punto.centro,
                        clave: criticidadDe(punto.zona),
                        total: punto.zona.total,
                      ),
                  ],
                ),
              ),
            ),
            for (final punto in puntos)
              Positioned(
                key: ValueKey('lienzo-punto-${punto.zona.rancheria}'),
                left: punto.centro.dx - areaTactil / 2,
                top: punto.centro.dy - areaTactil / 2,
                width: areaTactil,
                height: areaTactil,
                child: Semantics(
                  button: true,
                  label:
                      '${punto.zona.rancheria}: '
                      '${etiquetaCriticidad(criticidadDe(punto.zona))}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => alTocar(punto.zona),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Offset _centro(
    ExtensionGeografica extension,
    ResumenZona zona,
    double ancho,
    double alto,
  ) {
    final relativa = extension.relativa(
      zona.latitudCritico!,
      zona.longitudCritico!,
    );
    return Offset(
      relativa.dx * math.max(0, ancho - areaTactil) + areaTactil / 2,
      relativa.dy * math.max(0, alto - areaTactil) + areaTactil / 2,
    );
  }
}

/// Punto ya posicionado en píxeles, listo para pintar.
typedef _PuntoDibujado = ({Offset centro, ClaveCriticidad clave, int total});

class _LienzoPainter extends CustomPainter {
  const _LienzoPainter({
    required this.puntos,
    required this.fondo,
    required this.rejilla,
  });

  final List<_PuntoDibujado> puntos;
  final Color fondo;
  final Color rejilla;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = fondo);

    final trazoRejilla = Paint()
      ..color = rejilla
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), trazoRejilla);
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), trazoRejilla);
    }

    final borde = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white;

    for (final punto in puntos) {
      canvas.drawCircle(
        punto.centro,
        MapaLienzoRespaldo.radioPunto,
        Paint()..color = colorCriticidad(punto.clave),
      );
      canvas.drawCircle(punto.centro, MapaLienzoRespaldo.radioPunto, borde);

      final contenido = TextPainter(
        text: TextSpan(
          text: '${punto.total}',
          style: TextStyle(
            color: textoCriticidad(punto.clave),
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      contenido.paint(
        canvas,
        punto.centro - Offset(contenido.width / 2, contenido.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LienzoPainter anterior) =>
      anterior.fondo != fondo ||
      anterior.rejilla != rejilla ||
      !listEquals(anterior.puntos, puntos);
}
