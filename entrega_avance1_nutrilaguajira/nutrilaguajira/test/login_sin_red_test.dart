import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const correo = 'ana@example.invalid';
  const clave = 'clave-de-prueba';
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'nl_firebase_email': correo,
      'nl_firebase_uid': 'ana-demo',
      'nl_firebase_salt': 'sal',
      'nl_firebase_hash': sha256.convert(utf8.encode('sal|$clave')).toString(),
    });
  });

  Future<ResultadoAutenticacion> intentar(
    String codigo,
    String password, {
    String email = correo,
    ConnectivityResult red = ConnectivityResult.none,
  }) => FirebaseAuthService().resolverFalloDeAcceso(
    FirebaseAuthException(code: codigo),
    email,
    password,
    consultarRed: () async => [red],
  );

  test('unknown sin red permite solo la credencial guardada', () async {
    final acceso = await intentar('unknown', clave);
    expect(acceso.exito, isTrue);
    expect(acceso.enLinea, isFalse);
    expect(acceso.uid, 'ana-demo');
    expect((await intentar('unknown', 'incorrecta')).exito, isFalse);
    expect(
      (await intentar('unknown', clave, email: 'otro@example.invalid')).exito,
      isFalse,
    );
  });

  test('unknown con red y rechazo explícito conservan el rechazo', () async {
    expect(
      (await intentar('unknown', clave, red: ConnectivityResult.wifi)).exito,
      isFalse,
    );
    expect((await intentar('user-disabled', clave)).exito, isFalse);
    expect((await intentar('invalid-credential', clave)).exito, isFalse);
  });
}
