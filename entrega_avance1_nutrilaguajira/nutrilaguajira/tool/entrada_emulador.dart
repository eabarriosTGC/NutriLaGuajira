import 'package:flutter/widgets.dart';
import 'package:nutrilaguajira/main.dart' as app;
import 'package:nutrilaguajira/services/firebase_entorno.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseEntorno.conectarEmuladores();
  app.main();
}
