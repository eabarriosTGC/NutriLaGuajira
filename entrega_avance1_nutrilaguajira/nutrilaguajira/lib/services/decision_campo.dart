import '../data/models/control_nutricional.dart';
import '../data/models/evaluacion.dart';

/// P/T, cuadro 2 de la Resolución 2465 de 2016. Independiente del MUAC.
enum CategoriaPt {
  severa('Desnutrición aguda severa'),
  moderada('Desnutrición aguda moderada'),
  riesgo('Riesgo de desnutrición aguda'),
  adecuado('Peso adecuado para la talla'),
  riesgoExceso('Riesgo de sobrepeso'),
  sobrepeso('Sobrepeso'),
  obesidad('Obesidad');

  const CategoriaPt(this.texto);
  final String texto;

  static CategoriaPt de(double z) {
    if (!z.isFinite) throw ArgumentError.value(z);
    // Corregir únicamente ruido numérico en una frontera entera del LMS.
    final entero = z.roundToDouble();
    if ((z - entero).abs() < 1e-12) z = entero;
    if (z < -3) return severa;
    if (z < -2) return moderada;
    if (z < -1) return riesgo;
    if (z <= 1) return adecuado;
    if (z <= 2) return riesgoExceso;
    if (z <= 3) return sobrepeso;
    return obesidad;
  }

  static bool enTabla(int meses, double cm) =>
      meses >= 0 &&
      meses <= 59 &&
      (meses < 24 ? cm >= 45 && cm <= 110 : cm >= 65 && cm <= 120);
}

/// Indicaciones locales para revisión por la brigada. No envía mensajes,
/// no diagnostica a partir de texto libre y no cambia el registro privado.
class DecisionCampo {
  static const criticos = [
    'convulsiones',
    'vomitaTodo',
    'respiracion',
    'noLacta',
  ];
  static const revisar = [
    'vomitoPersistente',
    'fiebreActual',
    'deshidratacion',
  ];
  static String regla(String motivo) {
    for (final par in ControlNutricional.signos.entries) {
      if (par.value == motivo) return par.key;
    }
    return switch (motivo) {
      'Edema bilateral' => 'edema',
      'Perímetro braquial menor de 11,5 cm' => 'muac',
      'Tamizaje rojo' => 'tamizajeRojo',
      'Tamizaje amarillo' => 'tamizajeAmarillo',
      'Coordina el traslado con el equipo responsable.' => 'transporte',
      'Solicita mediación en el idioma elegido por la familia.' => 'mediacion',
      _ => throw StateError('Motivo sin regla'),
    };
  }

  static String nivel(String clave) {
    if (['transporte', 'mediacion'].contains(clave)) return 'apoyo';
    if ([
      ...criticos,
      'edema',
      'alerta',
      'muac',
      'tamizajeRojo',
    ].contains(clave)) {
      return 'rojo';
    }
    return 'amarillo';
  }

  DecisionCampo({
    required bool edema,
    required Map<String, String> respuestas,
    bool rojo = false,
    bool brazoBajo = false,
  }) : urgente =
           edema ||
           rojo ||
           brazoBajo ||
           respuestas['alerta'] == 'Sí' ||
           criticos.any((k) => respuestas[k] == 'Sí'),
       motivos = [
         if (edema) 'Edema bilateral',
         for (final k in [...criticos, ...revisar])
           if (respuestas[k] == 'Sí') ControlNutricional.signos[k]!,
         if (respuestas['alerta'] == 'Sí') 'Dificultad para despertar',
         if (brazoBajo) 'Perímetro braquial menor de 11,5 cm',
         if (rojo && !edema && !brazoBajo) 'Tamizaje rojo',
         if (respuestas['liquidos'] == 'Sí')
           'Dificultad para beber o sed inusual',
         if (respuestas['rechazo'] == 'Sí') 'Rechazo de alimentos',
       ],
       apoyos = [
         if (respuestas['transporte'] == 'No')
           'Coordina el traslado con el equipo responsable.',
         if (respuestas['mediacion'] == 'Sí')
           'Solicita mediación en el idioma elegido por la familia.',
       ];

  factory DecisionCampo.de(Evaluacion e) => DecisionCampo(
    edema: e.edema,
    respuestas: e.control?.datos ?? const {},
    rojo: e.color.toLowerCase() == 'rojo',
    brazoBajo: e.edadMeses >= 6 && e.edadMeses <= 59 && e.muacCm < 11.5,
  );

  final bool urgente;
  final List<String> motivos;
  final List<String> apoyos;
  bool get visible => motivos.isNotEmpty || apoyos.isNotEmpty;

  String get accion => urgente
      ? 'Activa ahora la ruta de urgencias de tu institución. No esperes la sincronización.'
      : motivos.isNotEmpty
      ? 'Solicita valoración inmediata al equipo de salud. Verifica si puede beber y aplica el protocolo institucional.'
      : '';

  String get texto => [
    if (accion.isNotEmpty) accion,
    if (motivos.isNotEmpty) motivos.join(' · '),
    ...apoyos,
  ].join('\n');

  static String lectura(Evaluacion e) {
    if (e.edema) {
      return 'P/T · La presencia de edema requiere valoración clínica inmediata.';
    }
    if (!CategoriaPt.enTabla(e.edadMeses, e.tallaCm) ||
        !e.zPesoTalla.isFinite) {
      return 'P/T fuera de referencia. Verifica la medición con el equipo de salud.';
    }
    return 'P/T · ${CategoriaPt.de(e.zPesoTalla).texto}';
  }

  String orientar(Evaluacion e, String habitual) {
    if (motivos.isNotEmpty) return texto;
    if (!CategoriaPt.enTabla(e.edadMeses, e.tallaCm) ||
        !e.zPesoTalla.isFinite) {
      return lectura(e);
    }
    if (CategoriaPt.de(e.zPesoTalla).index > CategoriaPt.adecuado.index) {
      return 'Solicita valoración nutricional del peso para la talla. Revisa también los demás criterios del tamizaje.';
    }
    return habitual;
  }
}
