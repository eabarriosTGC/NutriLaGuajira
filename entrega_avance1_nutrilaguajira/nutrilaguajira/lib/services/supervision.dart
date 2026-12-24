import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// El perfil lleva únicamente la clave pública de coordinación.
class Supervisor {
  const Supervisor(this.uid, this.publica);
  final String uid, publica;
  static Supervisor? para(
    String? institucion,
    String? territorio,
    String autor, {
    String directorio = const String.fromEnvironment('SUPERVISION_JSON'),
  }) {
    if (institucion == null ||
        territorio == null ||
        autor.startsWith('local:')) {
      return null;
    }
    try {
      final r = jsonDecode(directorio)[institucion][territorio];
      final uid = r['uid'] as String;
      final publica = r['publica'] as String;
      if (uid.trim().isEmpty ||
          uid != uid.trim() ||
          uid == autor ||
          uid.startsWith('local:') ||
          base64Url.decode(publica).length != 32) {
        return null;
      }
      return Supervisor(uid, publica);
    } catch (_) {
      return null;
    }
  }

  Future<({bool aprobar, String motivo})> validar(
    String reto,
    String respuesta,
  ) async {
    if (respuesta.length > 4096) throw const FormatException();
    final partes = respuesta.split('.');
    if (partes.length != 2) throw const FormatException();
    final cuerpo = base64Url.decode(partes.first);
    final firma = Signature(
      base64Url.decode(partes.last),
      publicKey: SimplePublicKey(
        base64Url.decode(publica),
        type: KeyPairType.ed25519,
      ),
    );
    if (!await Ed25519().verify(cuerpo, signature: firma)) {
      throw const FormatException();
    }
    final mensaje = jsonDecode(utf8.decode(cuerpo)) as Map<String, dynamic>;
    final motivo = (mensaje['motivo'] as String).trim();
    if (mensaje['reto'] != reto ||
        mensaje['uid'] != uid ||
        motivo.isEmpty ||
        motivo.length > 400) {
      throw const FormatException();
    }
    return (aprobar: mensaje['aprobar'] as bool, motivo: motivo);
  }
}
