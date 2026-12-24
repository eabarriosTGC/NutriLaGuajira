part of 'repositorio.dart';

/// Instantánea portátil, nunca la clave que abre SQLite.
extension Resguardo on Repositorio {
  static const maxBytes = 8 * 1024 * 1024;
  void _validarCuenta(String uid) {
    if (uid.isEmpty || uid.startsWith('local:') || autorActual != uid) {
      throw StateError('Se requiere la cuenta original');
    }
  }

  Future<({Uint8List archivo, String clave})> resguardar(String uid) async {
    _validarCuenta(uid);
    final datos = await (await _base).transaction((tx) async {
      final filas = await tx.rawQuery(
        'SELECT g.*,n.uuid AS ficha,n.nombres FROM gestiones g JOIN ninos n ON g.nino=n.id AND n.autor_uid=g.autor WHERE g.autor=?',
        [uid],
      );
      if (filas.isEmpty) throw StateError('Cola vacía');
      final eventos = await tx.rawQuery(
        'SELECT e.* FROM eventos_gestion e JOIN gestiones g ON g.id=e.gestion AND g.autor=e.autor WHERE e.autor=? ORDER BY e.id',
        [uid],
      );
      return jsonEncode({
        'fecha': DateTime.now().toUtc().toIso8601String(),
        'gestiones': filas,
        'eventos': eventos,
      });
    });
    _validarCuenta(uid);
    final aes = AesGcm.with256bits();
    final key = await aes.newSecretKey();
    final clave = base64UrlEncode(await key.extractBytes());
    final bytes = utf8.encode(datos);
    if (bytes.length > maxBytes - 28) {
      throw StateError('Paquete demasiado grande');
    }
    final caja = await aes.encrypt(
      bytes,
      secretKey: key,
      aad: utf8.encode('NLG/1/$uid'),
    );
    _validarCuenta(uid);
    return (archivo: Uint8List.fromList(caja.concatenation()), clave: clave);
  }

  Future<Map<String, dynamic>> consultarResguardo(
    String uid,
    List<int> archivo,
    String clave,
  ) async {
    _validarCuenta(uid);
    if (archivo.length < 28 ||
        archivo.length > maxBytes ||
        clave.length != 44) {
      throw const FormatException();
    }
    final aes = AesGcm.with256bits();
    final caja = SecretBox.fromConcatenation(
      archivo,
      nonceLength: 12,
      macLength: 16,
    );
    final bytes = await aes.decrypt(
      caja,
      secretKey: SecretKey(base64Url.decode(clave)),
      aad: utf8.encode('NLG/1/$uid'),
    );
    _validarCuenta(uid);
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }
}
