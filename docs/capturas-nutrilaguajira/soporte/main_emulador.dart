// Arranque TEMPORAL y SOLO LOCAL para capturas con Firebase Emulator.
//
// No forma parte del entregable y no se commitea. Reutiliza la misma
// configuración que integration_test/firebase_emulador_test.dart: proyecto
// demo-nutrilaguajira, Auth 127.0.0.1:9099 y Firestore 127.0.0.1:8081 con
// `adb reverse`. La app normal (lib/main.dart) sigue apuntando a producción.
//
// Uso desde la raíz del proyecto Flutter:
//   adb reverse tcp:9099 tcp:9099
//   adb reverse tcp:8081 tcp:8081
//   flutter run -t lib/main_emulador.dart -d emulator-5554 \
//     --dart-define=EMULATOR_HOST=127.0.0.1
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'main.dart';

const String _hostEmulador = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: '127.0.0.1',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final base = DefaultFirebaseOptions.android;
  try {
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: base.apiKey,
        appId: base.appId,
        messagingSenderId: base.messagingSenderId,
        projectId: 'demo-nutrilaguajira',
        storageBucket: base.storageBucket,
      ),
    );
  } on FirebaseException catch (error) {
    // En Android el plugin google-services ya registró [DEFAULT] al arrancar.
    // Ese es el que queremos si google-services.json apunta al proyecto demo.
    if (error.code != 'duplicate-app') rethrow;
  }
  FirebaseAuth.instance.useAuthEmulator(
    _hostEmulador,
    9099,
    automaticHostMapping: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator(
    _hostEmulador,
    8081,
    automaticHostMapping: false,
  );
  debugPrint(
    '[capturas] Firebase project=${Firebase.app().options.projectId} '
    'auth=$_hostEmulador:9099 firestore=$_hostEmulador:8081',
  );
  runApp(const NutriLaGuajiraApp());
}
