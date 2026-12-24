import 'dart:convert';

/// Complemento privado. Una respuesta ausente no significa "No".
class ControlNutricional {
  ControlNutricional._(this.datos);
  final Map<String, String> datos;
  static const opciones = ['Sí', 'No', 'No evaluado'];
  static const signos = {
    'convulsiones': 'Convulsiones en las últimas 72 horas',
    'vomitaTodo': 'Vomita todo lo que ingiere',
    'vomitoPersistente': 'Vómito persistente',
    'fiebreActual': 'Fiebre actual',
    'deshidratacion': 'Signos de deshidratación',
    'respiracion': 'Respiración rápida o difícil',
    'noLacta': 'No puede beber o lactar',
    'delgadez': 'Delgadez visible',
    'piel': 'Cambios en la piel',
    'diarrea': 'Diarrea en la última semana',
    'vomito': 'Vómito en la última semana',
    'fiebre': 'Tos o fiebre en la última semana',
    'rechazo': 'Rechazo de alimentos',
    'alerta': 'Dificultad para despertar',
    'irritabilidad': 'Irritabilidad',
    'liquidos': 'Dificultad para beber o sed inusual',
  };
  static const entorno = {
    'lactancia': 'Recibe leche materna actualmente',
    'agua': 'Acceso a agua segura',
    'alimentos': 'Acceso suficiente a alimentos',
    'transporte': 'Transporte disponible a la IPS',
    'mediacion': 'Requiere mediación intercultural',
    'cumplimiento': 'Cumplió el plan anterior',
    'ruta': 'Se activó la ruta de atención',
    'atencion': 'Atención posterior a la remisión verificada',
  };
  static const comidas = {
    'desayuno': 'Desayuno',
    'mediaManana': 'Media mañana',
    'almuerzo': 'Almuerzo',
    'merienda': 'Merienda',
    'cena': 'Cena',
    'otros': 'Otros alimentos y bebidas',
  };
  static const textos = {
    'idioma': 'Idioma preferido',
    'barreras': 'Barreras para el cuidado o traslado',
    'intervencion': 'Acciones realizadas y orientación',
    'plan': 'Acuerdos y plan de intervención',
    'destino': 'Motivo de remisión y destino',
  };
  static const valoracion = {
    'morbilidad': 'Enfermedades en las últimas dos semanas',
    'practicas': 'Prácticas de alimentación familiar',
    'apetito': 'Prueba de apetito si corresponde',
    'evolucion': 'Evolución y valoración profesional',
  };
  static const etiquetas = {
    'modalidad': 'Modalidad',
    'postura': 'Postura observada',
    'segundaKg': 'Segundo peso (kg)',
    'terceraKg': 'Tercer peso (kg)',
    'sensibilidadG': 'Sensibilidad de la báscula (g)',
    'diferenciaG': 'Diferencia absoluta entre los dos primeros pesos (g)',
    'verificacionPeso': 'Consistencia del peso',
    'cefalico': 'Perímetro cefálico (cm)',
    ...signos,
    ...entorno,
    'exclusiva': 'Lactancia exclusiva (meses)',
    ...textos,
    ...comidas,
    ...valoracion,
  };
  static const visita = 'Visita domiciliaria';
  static const completa = 'Valoración nutricional';
  factory ControlNutricional.desde(Map<String, String> entrada) {
    final valores = <String, String>{};
    for (final e in entrada.entries) {
      final k = e.key;
      var v = e.value.trim();
      if (v.isEmpty) continue;
      if (!etiquetas.containsKey(k) || v.length > 400) {
        throw const FormatException('Campo inválido');
      }
      if ((signos.containsKey(k) || entorno.containsKey(k)) &&
          !opciones.contains(v)) {
        throw const FormatException('Respuesta inválida');
      }
      if (k == 'cefalico' || k == 'exclusiva') {
        v = v.replaceAll(',', '.');
        if (!RegExp(r'^\d{1,2}([.]\d)?$').hasMatch(v) ||
            (k == 'cefalico' && double.parse(v) <= 0)) {
          throw const FormatException('Medida inválida');
        }
      }
      valores[k] = v;
    }
    if (![visita, completa, 'Tamizaje rápido'].contains(valores['modalidad'])) {
      throw const FormatException('Modalidad inválida');
    }
    return ControlNutricional._(Map.unmodifiable(valores));
  }
  String get json => jsonEncode({'v': 1, 'datos': datos});
  factory ControlNutricional.leer(Object? texto) {
    if (texto is! String || texto.length > 48000) {
      throw const FormatException('Control inválido');
    }
    final obj = jsonDecode(texto);
    if (obj is! Map || obj['v'] != 1 || obj['datos'] is! Map) {
      throw const FormatException('Versión desconocida');
    }
    final datos = <String, String>{};
    for (final e in (obj['datos'] as Map).entries) {
      if (e.value is! String) throw const FormatException('Dato inválido');
      datos[e.key as String] = e.value as String;
    }
    return ControlNutricional.desde(datos);
  }
}
