import 'package:flutter/material.dart';

import '../theme/semaforo.dart';

/// Semáforo nutricional con pictogramas grandes y lenguaje claro (módulo 7).
///
/// S7.1: un pictograma grande por color (✅ verde, ⚠️ amarillo, 🚨 rojo).
/// S7.2: un texto claro debajo del estado, literal y sin parafrasear.
/// S7.3: el texto va en negrita ([FontWeight.w700]) sobre el fondo de alto
/// contraste del semáforo, para que se lea a plena luz del sol en campo.
///
/// Se usan glifos de emoji (no `Icon`) porque los pictogramas pedidos son
/// justamente esos símbolos, reconocibles por la comunidad sin alfabetización.
///
/// Consume los colores congelados de [Semaforo]; una clave desconocida no
/// crashea: cae en el estado neutro explícito [mensajeDesconocido].
class SemaforoNutricional extends StatelessWidget {
  const SemaforoNutricional({
    super.key,
    required this.claveColor,
    required this.etiqueta,
    this.compacto = false,
  });

  /// Clave persistida del semáforo: `'verde'`, `'amarillo'` o `'rojo'`.
  final String claveColor;

  /// Clasificación tal como se guardó (`'VERDE'`, ...). Se muestra como
  /// etiqueta pequeña encima del pictograma en el modo no compacto; en modo
  /// compacto se omite para no duplicar el título de la pantalla que lo aloja.
  final String etiqueta;

  /// Reduce el pictograma y la tipografía para usarlo dentro de filas y
  /// tarjetas ya existentes.
  final bool compacto;

  /// Texto del estado neutro cuando la clave no es reconocida.
  static const String mensajeDesconocido = 'Estado no reconocido';

  static const double tamanoPictograma = 64;
  static const double tamanoPictogramaCompacto = 32;

  @override
  Widget build(BuildContext context) {
    final estado = _estadoPara(claveColor);
    final muestraEtiqueta = !compacto && etiqueta.trim().isNotEmpty;

    return Semantics(
      container: true,
      label: '$etiqueta. ${estado.mensaje}',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compacto ? 10 : 16,
          vertical: compacto ? 8 : 14,
        ),
        decoration: BoxDecoration(
          color: estado.fondo,
          borderRadius: BorderRadius.circular(compacto ? 12 : 18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: compacto
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            if (muestraEtiqueta) ...[
              Text(
                etiqueta,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: estado.texto,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              estado.pictograma,
              style: TextStyle(
                fontSize: compacto
                    ? tamanoPictogramaCompacto
                    : tamanoPictograma,
                height: 1.1,
              ),
            ),
            SizedBox(height: compacto ? 2 : 6),
            Text(
              estado.mensaje,
              style: TextStyle(
                fontSize: compacto ? 14 : 20,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: estado.texto,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Traduce la clave persistida a pictograma, texto claro y colores.
  ///
  /// Los colores salen de [Semaforo.fondoDesdeClave]/[Semaforo.textoDesdeClave]
  /// para no duplicar la paleta congelada; [Semaforo] cae en verde cuando no
  /// reconoce la clave, por eso la comprobación se hace acá antes de delegar.
  static _EstadoSemaforo _estadoPara(String clave) {
    switch (clave.trim().toLowerCase()) {
      case 'verde':
        return _EstadoSemaforo(
          pictograma: '✅',
          mensaje: 'Sin alerta de déficit',
          fondo: Semaforo.fondoDesdeClave('verde'),
          texto: Semaforo.textoDesdeClave('verde'),
        );
      case 'amarillo':
        return _EstadoSemaforo(
          pictograma: '⚠️',
          mensaje: 'En riesgo, vigilar de cerca',
          fondo: Semaforo.fondoDesdeClave('amarillo'),
          texto: Semaforo.textoDesdeClave('amarillo'),
        );
      case 'rojo':
        return _EstadoSemaforo(
          pictograma: '🚨',
          mensaje: 'Requiere atención urgente',
          fondo: Semaforo.fondoDesdeClave('rojo'),
          texto: Semaforo.textoDesdeClave('rojo'),
        );
      default:
        return const _EstadoSemaforo(
          pictograma: '❓',
          mensaje: mensajeDesconocido,
          fondo: Color(0xFF3F3F46),
          texto: Colors.white,
        );
    }
  }
}

/// Par pictograma/texto más los colores del bloque.
class _EstadoSemaforo {
  const _EstadoSemaforo({
    required this.pictograma,
    required this.mensaje,
    required this.fondo,
    required this.texto,
  });

  final String pictograma;
  final String mensaje;
  final Color fondo;
  final Color texto;
}
