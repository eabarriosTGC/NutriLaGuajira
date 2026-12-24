import 'dart:convert';

/// Perfil de una institución por instalación, distribuido por coordinación.
/// Los tiempos son minutos administrativos desde la detección.
class RutaAlerta {
  const RutaAlerta(
    this.institucion,
    this.territorio,
    this.telefono,
    this.minutos,
  );
  final String institucion, territorio, telefono;
  final List<int> minutos;
  static RutaAlerta? buscar(
    String comunidad,
    String nivel, {
    String perfil = const String.fromEnvironment('RUTAS_GESTION_JSON'),
  }) {
    if (perfil.isEmpty || comunidad.trim().isEmpty) return null;
    try {
      final datos = jsonDecode(perfil) as Map<String, dynamic>;
      final org = datos['institucion'] as String;
      final tel = datos['territorios'][comunidad.trim()] as String;
      final limites = (datos['plazos'][nivel] as List).cast<int>().toList();
      if (org.trim().isEmpty ||
          !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(tel) ||
          limites.length != 3 ||
          limites[0] < 0 ||
          limites[1] < limites[0] ||
          limites[2] < limites[1] ||
          limites[2] > 525600) {
        return null;
      }
      return RutaAlerta(org, comunidad.trim(), tel, limites);
    } catch (_) {
      return null;
    }
  }
}
