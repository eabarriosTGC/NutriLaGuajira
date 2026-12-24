import 'package:flutter/material.dart';

import '../data/models/control_nutricional.dart';

/// El borrador vive en la pantalla de evaluación y solo se escribe al guardarla.
class FormularioControl extends StatefulWidget {
  const FormularioControl({
    super.key,
    required this.edad,
    required this.onChanged,
    required this.inicial,
    this.onRespuestas,
  });
  final ValueChanged<Map<String, String>>? onRespuestas;
  final int edad;
  final ValueChanged<ControlNutricional?> onChanged;
  final ControlNutricional? inicial;
  @override
  State<FormularioControl> createState() => _FormularioControlState();
}

class _FormularioControlState extends State<FormularioControl> {
  static const rapido = 'Tamizaje rápido';
  late String modo = widget.inicial?.datos['modalidad'] ?? rapido;
  late final datos = <String, String>{...?widget.inicial?.datos};
  void actualizar() {
    widget.onRespuestas?.call(modo == rapido ? const {} : Map.of(datos));
    if (modo == rapido) {
      widget.onChanged(null);
      return;
    }
    final actual = {...datos, 'modalidad': modo};
    if (modo != ControlNutricional.completa) {
      actual.removeWhere(
        (k, _) =>
            ControlNutricional.comidas.containsKey(k) ||
            ControlNutricional.valoracion.containsKey(k),
      );
    }
    try {
      widget.onChanged(ControlNutricional.desde(actual));
    } on FormatException {
      widget.onChanged(null);
    }
  }

  Widget pregunta(String k) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      key: ValueKey(k),
      isExpanded: true,
      initialValue: datos[k] ?? 'No evaluado',
      decoration: InputDecoration(
        label: Text(ControlNutricional.etiquetas[k]!),
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      items: [
        for (final op in ControlNutricional.opciones)
          DropdownMenuItem(value: op, child: Text(op)),
      ],
      onChanged: (v) {
        if (v != null) {
          datos[k] = v;
          actualizar();
        }
      },
    ),
  );
  Widget campo(String k, {String? ayuda}) {
    final numero = k == 'cefalico' || k == 'exclusiva';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        key: ValueKey(k),
        initialValue: datos[k],
        maxLength: numero ? 4 : 400,
        maxLines: numero ? 1 : 3,
        minLines: 1,
        keyboardType: numero
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.multiline,
        decoration: InputDecoration(
          labelText: ControlNutricional.etiquetas[k],
          helperText: ayuda,
          helperMaxLines: 3,
        ),
        onChanged: (v) {
          datos[k] = v;
          actualizar();
        },
        validator: (v) {
          if (v != null && v.length > 400) {
            return 'Acorta el texto para guardarlo.';
          }
          if (!numero || v == null || v.trim().isEmpty) return null;
          final t = v.trim().replaceAll(',', '.');
          if (!RegExp(r'^\d{1,2}([.]\d)?$').hasMatch(t)) {
            return 'Usa hasta dos cifras y un decimal.';
          }
          if (k == 'cefalico' && double.parse(t) <= 0) {
            return 'El valor debe ser positivo.';
          }
          if (k == 'exclusiva' && double.parse(t) >= widget.edad + 1) {
            return 'Revisa los meses según la edad.';
          }
          return null;
        },
      ),
    );
  }

  Widget seccion(String titulo, List<Widget> children) => ExpansionTile(
    key: PageStorageKey(titulo),
    title: Text(titulo),
    maintainState: true,
    childrenPadding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
    children: children,
  );
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('modalidad-control'),
              isExpanded: true,
              initialValue: modo,
              decoration: const InputDecoration(labelText: 'Tipo de registro'),
              items: [
                for (final v in [
                  rapido,
                  ControlNutricional.visita,
                  ControlNutricional.completa,
                ])
                  DropdownMenuItem(value: v, child: Text(v)),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    modo = v;
                    actualizar();
                  });
                }
              },
            ),
            if (modo != rapido) ...[
              const SizedBox(height: 12),
              const Text(
                'Información privada de la ficha. No escribas nombres ni documentos. Solo se guardan los apartados de la modalidad seleccionada.',
              ),
              const SizedBox(height: 12),
              campo('cefalico'),
              campo('exclusiva'),
              seccion('Signos físicos y de alarma', [
                const Text(
                  'Guía preliminar pendiente de validación por edad. Estos datos no cambian el semáforo. Ante signos de alarma aplica el protocolo de tu institución.',
                ),
                const SizedBox(height: 16),
                for (final k in ControlNutricional.signos.keys) pregunta(k),
              ]),
              seccion('Lactancia y entorno familiar', [
                for (final k in [
                  'lactancia',
                  'agua',
                  'alimentos',
                  'transporte',
                  'mediacion',
                ])
                  pregunta(k),
                campo('idioma'),
                campo('barreras'),
              ]),
              if (modo == ControlNutricional.completa) ...[
                seccion('Alimentación de las últimas 24 horas', [
                  const Text(
                    'Registra alimentos, cantidad y preparación. Distingue “no consumió” de un dato desconocido.',
                  ),
                  for (final k in ControlNutricional.comidas.keys) campo(k),
                ]),
                seccion('Valoración profesional', [
                  for (final k in ControlNutricional.valoracion.keys) campo(k),
                ]),
              ],
              seccion('Plan y atención posterior', [
                pregunta('cumplimiento'),
                campo('intervencion'),
                campo('plan'),
                pregunta('ruta'),
                campo('destino'),
                pregunta('atencion'),
                const Text(
                  'Programa la siguiente visita desde Seguimiento en la ficha.',
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
