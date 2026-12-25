import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import 'ruta_alerta.dart';
import 'supervision.dart';

/// La raíz se distribuye por separado en Android. El archivo no puede elegirla.
class PerfilFirmado {
  static const raiz = String.fromEnvironment('NLG_RAIZ');
  final Map<String, dynamic> datos;
  PerfilFirmado._(this.datos);
  int get secuencia => datos['secuencia'];
  String get institucion => datos['rutas']['institucion'];
  String get responsable => datos['coordinacion'];
  String get rutas => jsonEncode(datos['rutas']);
  bool get vigente =>
      DateTime.now().toUtc().isBefore(DateTime.parse(datos['vence']));
  bool habilita(String uid, String? org, String? zona) =>
      vigente &&
      org == institucion &&
      zona != null &&
      datos['rutas']['territorios'][zona] != null &&
      (datos['usuarios'][uid] as List?)?.contains(zona) == true;
  Supervisor? supervisor(String uid, String? org, String? zona) {
    if (!habilita(uid, org, zona)) return null;
    final s = Supervisor.para(
      org,
      zona,
      uid,
      directorio: jsonEncode(datos['supervisores']),
    );
    return s == null || (datos['revocadas'] as List).contains(s.publica)
        ? null
        : s;
  }

  static Future<PerfilFirmado> leer(String texto) async {
    final partes = texto.trim().split('.');
    if (raiz.isEmpty || partes.length != 2 || texto.length > 262144) {
      throw const FormatException();
    }
    final bytes = base64Url.decode(partes.first);
    final firma = Signature(
      base64Url.decode(partes.last),
      publicKey: SimplePublicKey(
        base64Url.decode(raiz),
        type: KeyPairType.ed25519,
      ),
    );
    if (!await Ed25519().verify(bytes, signature: firma)) {
      throw const FormatException();
    }
    final p = PerfilFirmado._(
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    );
    if (p.datos['tipo'] != 'NLG-PERFIL-1' ||
        p.secuencia < 1 ||
        p.institucion.trim().isEmpty ||
        p.responsable.trim().isEmpty ||
        p.datos['usuarios'] is! Map ||
        p.datos['supervisores'] is! Map ||
        p.datos['revocadas'] is! List ||
        !DateTime.parse(p.datos['vence']).isUtc) {
      throw const FormatException();
    }
    final zonas = p.datos['rutas']['territorios'] as Map;
    for (final z in zonas.keys) {
      for (final nivel in ['rojo', 'amarillo', 'apoyo']) {
        final r = RutaAlerta.buscar(z, nivel, perfil: p.rutas);
        if (r == null || r.revision == null) throw const FormatException();
      }
      final key = p.datos['supervisores'][p.institucion]?[z]?['publica'];
      if (key != null &&
          (key == raiz ||
              base64UrlEncode(base64Url.decode(key)) != key ||
              base64Url.decode(key).length != 32)) {
        throw const FormatException();
      }
    }
    return p;
  }
}
