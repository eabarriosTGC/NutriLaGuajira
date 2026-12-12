import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// La instancia secundaria mantiene los clientes del piloto en el proyecto demo,
/// incluso cuando Android ya creó la instancia predeterminada de producción.
class FirebaseEntorno {
  static FirebaseApp? _demo;

  static bool get enEmulador => _demo != null;
  static FirebaseAuth get auth =>
      FirebaseAuth.instanceFor(app: _demo ?? Firebase.app());
  static FirebaseFirestore get firestore =>
      FirebaseFirestore.instanceFor(app: _demo ?? Firebase.app());

  static Future<void> conectarEmuladores() async {
    if (!kDebugMode) throw StateError('Se requiere una compilación debug.');
    if (_demo != null) return;
    const host = String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '127.0.0.1',
    );
    final app = await Firebase.initializeApp(
      name: 'demo-nutrilaguajira',
      options: const FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: '1:123456789:android:abcdef0123456789',
        messagingSenderId: '123456789',
        projectId: 'demo-nutrilaguajira',
      ),
    );
    await FirebaseAuth.instanceFor(app: app)
        .useAuthEmulator(host, 9099, automaticHostMapping: false);
    FirebaseFirestore.instanceFor(app: app)
        .useFirestoreEmulator(host, 8081, automaticHostMapping: false);
    _demo = app;
  }
}
