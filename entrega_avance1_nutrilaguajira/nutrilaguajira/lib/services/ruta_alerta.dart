import 'dart:convert';

/// Perfil de una institución por instalación, distribuido por coordinación.
/// Los tiempos son minutos administrativos desde la detección.
class RutaAlerta {
  const RutaAlerta(
    this.institucion,
    this.territorio,
    this.telefono,
    this.minutos,
    this.politica,
    this.revision,
  );
  final String institucion, territorio, telefono;
  final List<int> minutos;
  final String politica;
  final int? revision;
  static RutaAlerta? buscar(
    String comunidad,
    String nivel, {
    String perfil = const String.fromEnvironment('RUTAS_GESTION_JSON'),
  }) {
    if (perfil.isEmpty || comunidad.trim().isEmpty) return null;
    try {
      final datos = jsonDecode(perfil) as Map<String, dynamic>;
      final org = datos['institucion'] as String;
      final zona = comunidad.trim();
      final entrada = datos['territorios'][zona];
      final tel = (entrada is String ? entrada : entrada['telefono']) as String;
      final politica = entrada is String ? datos : entrada;
      final revision = politica['revisionMinutos'];
      if (revision != null &&
          (revision is! int || revision < 1 || revision > 525600)) {
        return null;
      }
      final limites = (politica['plazos'][nivel] as List).cast<int>().toList();
      if (org.trim().isEmpty ||
          !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(tel) ||
          limites.length != 3 ||
          limites[0] < 0 ||
          limites[1] < limites[0] ||
          limites[2] < limites[1] ||
          limites[2] > 525600) {
        return null;
      }
      final ficha = jsonEncode({
        'version': politica['version'],
        'aprobadoPor': politica['aprobadoPor'],
        'vigenteDesde': politica['vigenteDesde'],
        'nivel': nivel,
        'minutos': limites,
        'revisionMinutos': revision,
      });
      return RutaAlerta(org, zona, tel, limites, ficha, revision as int?);
    } catch (_) {
      return null;
    }
  }
}
