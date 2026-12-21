import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nutrilaguajira/app_services.dart';
import 'package:nutrilaguajira/screens/asignaciones_screen.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/firebase_entorno.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Uribia · asignación, recepción y seguimiento', (t) async {
    const org = String.fromEnvironment('URIBIA_ORG');
    expect(org, matches(RegExp(r'^[a-f0-9]{32}$')));
    await FirebaseEntorno.conectarEmuladores();
    expect(FirebaseEntorno.enEmulador, isTrue);
    final auth = FirebaseEntorno.auth;
    expect(auth.app.options.projectId, 'demo-nutrilaguajira');
    final acceso = await auth.signInWithEmailAndPassword(
      email: 'campo@uribia.invalid',
      password: 'solo-emulador-uribia',
    );
    Sesion.aplicar(
      ResultadoAutenticacion(exito: true, enLinea: true, uid: acceso.user!.uid),
    );
    addTearDown(() async {
      Sesion.cerrar();
      await auth.signOut();
    });
    await t.pumpWidget(const MaterialApp(home: AsignacionesScreen()));
    await t.pumpAndSettle();
    Future<void> esperar(String texto) async {
      for (int i = 0; i < 120 && find.text(texto).evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text(texto), findsOneWidget);
    }

    Future<void> tocar(String texto) async {
      await esperar(texto);
      final f = find.text(texto);
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pump(const Duration(milliseconds: 500));
    }

    await t.enterText(find.byType(TextField), org);
    await tocar('Consultar mis casos');
    await esperar('NG-2401');
    await esperar('Uribia · asignado');
    debugPrint('URIBIA_ANDROID asignado');
    await t.pump(const Duration(seconds: 2));
    await tocar('Confirmar recepción');
    await tocar('Confirmar');
    await esperar('Uribia · recibido');
    debugPrint('URIBIA_ANDROID recibido');
    await t.pump(const Duration(seconds: 2));
    await tocar('Registrar seguimiento');
    await tocar('Visita realizada');
    await tocar('Guardar');
    await esperar('Seguimiento · Visita realizada');
    await esperar('Cerrar gestión');
    debugPrint('URIBIA_ANDROID seguimiento confirmado');
    await tocar('Añadir otro seguimiento');
    await tocar('Contacto telefónico');
    await tocar('Guardar');
    await esperar('Control 2 · Contacto telefónico');
    await esperar('Seguimiento · Visita realizada');
    debugPrint('URIBIA_ANDROID segundo control confirmado');
    await t.pump(const Duration(seconds: 2));
  });
}
