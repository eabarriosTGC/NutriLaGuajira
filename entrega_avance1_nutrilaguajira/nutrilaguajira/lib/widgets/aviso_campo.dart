import 'package:flutter/material.dart';

import '../services/decision_campo.dart';

class AvisoCampo extends StatelessWidget {
  const AvisoCampo(this.decision, {super.key});
  final DecisionCampo decision;

  @override
  Widget build(BuildContext context) {
    if (!decision.visible) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final alerta = decision.motivos.isNotEmpty;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: alerta ? c.errorContainer : c.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '${alerta ? "Atención prioritaria" : "Apoyo en territorio"} · Aviso local preliminar\n${decision.texto}',
            style: TextStyle(
              color: alerta ? c.onErrorContainer : c.onSecondaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
