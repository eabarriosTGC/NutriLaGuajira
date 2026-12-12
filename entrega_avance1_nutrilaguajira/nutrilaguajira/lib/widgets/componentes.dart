import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/nutricion_service.dart';
import '../theme/semaforo.dart';

/// Acciones de campo. La franja geométrica se dibuja en el teléfono.
class BotonMenu extends StatelessWidget {
  const BotonMenu({
    super.key,
    required this.icono,
    required this.titulo,
    this.descripcion,
    this.destacado = false,
    required this.onTap,
  });

  final IconData icono;
  final String titulo;
  final String? descripcion;
  final bool destacado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final contraste =
        AppServices.preferencias.altoContraste.value ||
        MediaQuery.highContrastOf(context);
    final oscuro = tema.brightness == Brightness.dark;
    final fondo = destacado
        ? (contraste ? Colors.black : const Color(0xFF114D53))
        : (contraste || oscuro ? esquema.surface : const Color(0xFFFFFAEF));
    final tinta = destacado ? Colors.white : esquema.onSurface;
    final acento = contraste
        ? tinta
        : (destacado ? const Color(0xFFE9BD87) : const Color(0xFF935630));
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: contraste ? tinta : acento,
        width: contraste ? 2 : 1,
      ),
    );

    return Semantics(
      button: true,
      child: Material(
        color: fondo,
        shape: forma,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: forma,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icono, size: destacado ? 32 : 26, color: tinta),
                      const SizedBox(height: 4),
                      CustomPaint(
                        size: const Size(42, 8),
                        painter: _FranjaGeometrica(acento),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: tema.textTheme.titleMedium?.copyWith(
                          color: tinta,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (descripcion != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          descripcion!,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: tinta,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right, color: tinta),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tres rombos originales, inspirados en el ritmo visual de un tejido.
class _FranjaGeometrica extends CustomPainter {
  const _FranjaGeometrica(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final paso = size.width / 3;
    for (var i = 0; i < 3; i++) {
      final x = i * paso;
      canvas.drawPath(
        Path()
          ..moveTo(x + 1, size.height / 2)
          ..lineTo(x + paso / 2, 1)
          ..lineTo(x + paso - 1, size.height / 2)
          ..lineTo(x + paso / 2, size.height - 1)
          ..close(),
        pincel,
      );
    }
  }

  @override
  bool shouldRepaint(_FranjaGeometrica anterior) => color != anterior.color;
}

/// Chip gris que anuncia una funcion que llegara en el proximo sprint.
class ChipProximoSprint extends StatelessWidget {
  const ChipProximoSprint({super.key, required this.etiqueta});

  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Chip(
      avatar: Icon(
        Icons.lock_outline,
        size: 18,
        color: esquema.onSurfaceVariant,
      ),
      label: Text(etiqueta),
      labelStyle: TextStyle(color: esquema.onSurfaceVariant),
      backgroundColor: esquema.surfaceContainerHighest,
      side: BorderSide(color: esquema.outlineVariant),
    );
  }
}

/// Etiqueta compacta con el color del semáforo, para listas e historial.
class ChipSemaforo extends StatelessWidget {
  const ChipSemaforo({
    super.key,
    required this.claveColor,
    required this.etiqueta,
  });

  final String claveColor;
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Semaforo.fondoDesdeClave(claveColor),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Semaforo.iconoDesdeClave(claveColor),
            size: 16,
            color: Semaforo.textoDesdeClave(claveColor),
          ),
          const SizedBox(width: 6),
          Text(
            etiqueta,
            style: TextStyle(
              color: Semaforo.textoDesdeClave(claveColor),
              fontWeight: FontWeight.w700,
              fontSize: 13,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Estado vacio reutilizable.
class PanelVacio extends StatelessWidget {
  const PanelVacio({
    super.key,
    required this.icono,
    required this.titulo,
    required this.mensaje,
    this.accion,
  });

  final IconData icono;
  final String titulo;
  final String mensaje;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icono, size: 72, color: esquema.outline),
            const SizedBox(height: 16),
            Text(
              titulo,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: TextStyle(color: esquema.onSurfaceVariant),
            ),
            if (accion != null) ...[const SizedBox(height: 24), accion!],
          ],
        ),
      ),
    );
  }
}

/// Fila de dato etiqueta / valor usada en detalles.
class FilaDato extends StatelessWidget {
  const FilaDato({
    super.key,
    required this.etiqueta,
    required this.valor,
    this.icono,
  });

  final String etiqueta;
  final String valor;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icono != null) ...[
            Icon(icono, size: 20, color: esquema.primary),
            const SizedBox(width: 8),
          ],
          SizedBox(
            width: 132,
            child: Text(
              etiqueta,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: esquema.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              valor,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Texto que traduce la clasificacion a algo legible en pantalla.
String descripcionClasificacion(ClasificacionNutricional clasificacion) {
  switch (clasificacion) {
    case ClasificacionNutricional.rojo:
      return 'Requiere remisión inmediata al centro de salud';
    case ClasificacionNutricional.amarillo:
      return 'Requiere seguimiento cercano y control en 7 días';
    case ClasificacionNutricional.verde:
      return 'Sin signos de desnutrición aguda en este tamizaje';
  }
}
