import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/remision.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/firebase_options.dart';
import 'package:nutrilaguajira/services/conectividad_service.dart';
import 'package:nutrilaguajira/services/firebase_auth_service.dart';
import 'package:nutrilaguajira/services/firestore_almacen.dart';
import 'package:nutrilaguajira/services/firestore_strategy.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:nutrilaguajira/services/remision_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Host de los emuladores. Con `adb reverse` el emulador Android lo ve en
/// `127.0.0.1`; también se puede pasar `--dart-define=EMULATOR_HOST=10.0.2.2`.
const String _hostEmulador = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: '127.0.0.1',
);
const int _puertoAuth = 9099;
const int _puertoFirestore = 8081;

class _RedFalsa implements Conectividad {
  @override
  Future<bool> hayRed() async => true;

  @override
  Stream<bool> cambios() => const Stream<bool>.empty();
}

/// Envuelve el almacén **real** y pausa la confirmación después de que
/// Firestore confirmó el primer lote. Sirve para cambiar de sesión justo en la
/// carrera que no se puede reproducir de forma determinista contra un servidor.
class _AlmacenPausado implements AlmacenNube {
  _AlmacenPausado(this.real);

  final AlmacenNube real;
  final Completer<void> pausa = Completer<void>();
  final Completer<void> primerLoteConfirmado = Completer<void>();
  int llamadas = 0;

  @override
  bool get disponible => real.disponible;

  @override
  String? get uid => real.uid;

  @override
  Future<void> guardarLote(List<DocumentoNube> documentos) async {
    llamadas++;
    await real.guardarLote(documentos);
    if (llamadas == 1) {
      if (!primerLoteConfirmado.isCompleted) primerLoteConfirmado.complete();
      await pausa.future;
    }
  }
}

/// Simula una confirmación perdida **después** de que el servidor real recibió
/// el lote. El reintento vuelve a usar el adaptador real y los mismos IDs.
class _AlmacenIncierto implements AlmacenNube {
  _AlmacenIncierto(this.real, {required this.fallarEnLlamada});

  final AlmacenNube real;
  final int fallarEnLlamada;
  int llamadas = 0;
  bool fallo = false;

  @override
  bool get disponible => real.disponible;

  @override
  String? get uid => real.uid;

  @override
  Future<void> guardarLote(List<DocumentoNube> documentos) async {
    llamadas++;
    await real.guardarLote(documentos);
    if (!fallo && llamadas == fallarEnLlamada) {
      fallo = true;
      throw StateError('confirmación perdida después de escribir');
    }
  }
}

/// Ruta REST del documento en el emulador de Firestore.
Uri _uriDocumentoEmulador(String ruta) => Uri(
  scheme: 'http',
  host: _hostEmulador,
  port: _puertoFirestore,
  path: '/v1/projects/demo-nutrilaguajira/databases/(default)/documents/$ruta',
);

/// Forma `fields` de la API REST de Firestore para un valor simple.
Map<String, Object?> _campoEmulador(Object? valor) {
  if (valor is bool) return <String, Object?>{'booleanValue': valor};
  if (valor is int) return <String, Object?>{'integerValue': '$valor'};
  if (valor is num) return <String, Object?>{'doubleValue': valor};
  return <String, Object?>{'stringValue': '$valor'};
}

/// Petición directa al emulador con `Authorization: Bearer owner`, que el
/// emulador acepta sin evaluar `firestore.rules` (entorno de confianza).
Future<(int, String)> _peticionEmulador(
  String metodo,
  String ruta, {
  Map<String, Object?>? cuerpo,
}) async {
  final cliente = HttpClient();
  try {
    final uri = _uriDocumentoEmulador(ruta);
    final peticion = metodo == 'PATCH'
        ? await cliente.patchUrl(uri)
        : await cliente.getUrl(uri);
    peticion.headers.set(HttpHeaders.authorizationHeader, 'Bearer owner');
    if (cuerpo != null) {
      peticion.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      peticion.write(jsonEncode(cuerpo));
    }
    final respuesta = await peticion.close();
    return (respuesta.statusCode, await utf8.decoder.bind(respuesta).join());
  } finally {
    cliente.close(force: true);
  }
}

/// Siembra un documento del directorio con bypass de owner (S1.2). Es la
/// misma forma que `tool/sembrar_directorio_emulador.dart`, que corre en el
/// host; aquí corre en el dispositivo, así que no se invoca el script.
///
/// La escritura se confirma leyendo el documento de vuelta, sin esperas
/// arbitrarias.
Future<void> _sembrarDocumentoEmulador(
  String ruta,
  Map<String, Object?> campos,
) async {
  final camposRest = campos.map(
    (clave, valor) => MapEntry(clave, _campoEmulador(valor)),
  );
  final (estado, cuerpo) = await _peticionEmulador(
    'PATCH',
    ruta,
    cuerpo: <String, Object?>{'fields': camposRest},
  );
  if (estado != HttpStatus.ok) {
    throw StateError('El sembrado de $ruta falló ($estado): $cuerpo');
  }

  final esperado = camposRest.map(
    (clave, valor) => MapEntry(clave, jsonEncode(valor)),
  );
  for (var intento = 1; intento <= 5; intento++) {
    final (estadoLectura, cuerpoLectura) = await _peticionEmulador('GET', ruta);
    if (estadoLectura == HttpStatus.ok) {
      final documento = jsonDecode(cuerpoLectura) as Map<String, Object?>;
      final leidos = documento['fields'];
      if (leidos is Map &&
          esperado.entries.every(
            (entrada) => jsonEncode(leidos[entrada.key]) == entrada.value,
          )) {
        return;
      }
    } else if (estadoLectura != HttpStatus.notFound) {
      throw StateError(
        'No se pudo leer $ruta al sembrar ($estadoLectura): $cuerpoLectura',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  throw StateError('El sembrado de $ruta no se pudo confirmar por lectura.');
}

/// Directorio ficticio mínimo (S1.2, S1.4): la allowlist de administración y
/// un receptor habilitado con nombre, institución, municipio y cargo.
Future<void> _sembrarDirectorioEmulador({
  required String adminUid,
  required String receptorUid,
}) async {
  await _sembrarDocumentoEmulador(
    'directorio_admin/$adminUid',
    <String, Object?>{'activo': true},
  );
  await _sembrarDocumentoEmulador('receptores/$receptorUid', <String, Object?>{
    'nombre': 'Luis Ipuana',
    'institucion': 'IPS Uribia — ficticia',
    'municipio': 'Uribia',
    'cargo': 'Médico',
    'activo': true,
    'actualizadoEn': DateTime.now().toUtc().toIso8601String(),
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Repositorio repo;
  late FirebaseAuthService auth;
  late String anaEmail;
  late String luisEmail;
  late String anaUid;
  late String luisUid;
  late Nino ninoAna;
  late Evaluacion evalRojoAna;
  late String rutaDb;
  var firebaseListo = false;

  Future<void> prepararFirebase() async {
    if (firebaseListo) return;
    final base = DefaultFirebaseOptions.android;
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: base.apiKey,
        appId: base.appId,
        messagingSenderId: base.messagingSenderId,
        projectId: 'demo-nutrilaguajira',
        storageBucket: base.storageBucket,
      ),
    );
    FirebaseAuth.instance.useAuthEmulator(
      _hostEmulador,
      _puertoAuth,
      automaticHostMapping: false,
    );
    FirebaseFirestore.instance.useFirestoreEmulator(
      _hostEmulador,
      _puertoFirestore,
      automaticHostMapping: false,
    );
    auth = FirebaseAuthService.instance;
    await auth.inicializar();
    firebaseListo = true;
  }

  Future<void> crearCuenta(String email) async {
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: 'demo123',
      );
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') rethrow;
    }
    await FirebaseAuth.instance.signOut();
  }

  Future<String> entrar(String email) async {
    final resultado = await auth.iniciarSesion(email, 'demo123');
    expect(resultado.exito, isTrue, reason: resultado.mensaje);
    final uid = resultado.uid!;
    repo.establecerAutor(uid);
    return uid;
  }

  Future<Evaluacion> crearEvaluacion(
    Nino nino, {
    required String clasificacion,
    required String color,
    required bool edema,
    required DateTime fecha,
  }) async {
    final id = await repo.insertarEvaluacion(
      Evaluacion(
        ninoId: nino.id!,
        fecha: fecha,
        edadMeses: 26,
        pesoKg: color == 'rojo' ? 8.8 : 10.5,
        tallaCm: 85,
        muacCm: 12,
        edema: edema,
        zPesoTalla: color == 'rojo' ? -3.1 : -1.2,
        clasificacion: clasificacion,
        color: color,
        observacion: 'Dato ficticio de integración.',
        autorUid: nino.autorUid,
      ),
    );
    return (await repo.evaluacionPorId(id))!;
  }

  testWidgets(
    'Ana sube, cambia a Luis, vuelve y las reglas aíslan rutas y alertas',
    (tester) async {
      await prepararFirebase();

      final sufijo = DateTime.now().microsecondsSinceEpoch;
      anaEmail = 'ana.$sufijo@test.local';
      luisEmail = 'luis.$sufijo@test.local';
      await crearCuenta(anaEmail);
      await crearCuenta(luisEmail);

      final directorio = await getDatabasesPath();
      rutaDb = p.join(directorio, 'integracion_$sufijo.db');
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: rutaDb,
        omitirSemilla: true,
      );
      repo = Repositorio();
      await repo.contarNinos();

      anaUid = await entrar(anaEmail);
      final idNinoAna = await repo.insertarNino(
        Nino(
          nombres: 'Ana',
          apellidos: 'Ficticia',
          documento: 'INT-ANA-$sufijo',
          fechaNacimiento: DateTime(2024, 9, 15),
          sexo: 'F',
          tutor: 'Tutora Ficticia',
          comunidad: 'Ranchería Ficticia',
        ),
      );
      ninoAna = (await repo.ninoPorId(idNinoAna))!;
      await crearEvaluacion(
        ninoAna,
        clasificacion: 'VERDE',
        color: 'verde',
        edema: false,
        fecha: DateTime(2026, 11, 28, 9),
      );
      evalRojoAna = await crearEvaluacion(
        ninoAna,
        clasificacion: 'ROJO',
        color: 'rojo',
        edema: true,
        fecha: DateTime(2026, 11, 28, 10),
      );
      expect(await repo.contarPendientes(autorUid: anaUid), 3);

      final real = FirestoreAlmacen(auth: auth);
      final pausado = _AlmacenPausado(real);
      final estrategiaAna = FirestoreStrategy(
        repo: repo,
        almacen: pausado,
        conectividad: _RedFalsa(),
        ahora: () => DateTime(2026, 11, 30, 10),
      );
      final subidaAna = estrategiaAna.sincronizar(
        forzar: true,
        autorUid: anaUid,
      );

      // El primer lote (ficha) ya está confirmado en Firestore con la sesión
      // de Ana, pero la estrategia todavía no lo marcó localmente.
      await pausado.primerLoteConfirmado.future;

      await auth.cerrarSesion();
      luisUid = await entrar(luisEmail);
      expect(luisUid, isNot(anaUid));
      final idNinoLuis = await repo.insertarNino(
        Nino(
          nombres: 'Luis',
          apellidos: 'Ficticio',
          documento: 'INT-LUIS-$sufijo',
          fechaNacimiento: DateTime(2024, 10, 10),
          sexo: 'M',
          tutor: 'Tutor Ficticio',
          comunidad: 'Ranchería Ficticia',
        ),
      );
      final ninoLuis = (await repo.ninoPorId(idNinoLuis))!;
      await crearEvaluacion(
        ninoLuis,
        clasificacion: 'AMARILLO',
        color: 'amarillo',
        edema: false,
        fecha: DateTime(2026, 11, 28, 11),
      );
      expect(await repo.contarPendientes(autorUid: luisUid), 2);

      pausado.pausa.complete();
      final resultadoAna = await subidaAna;

      // El lote de la ficha se confirmó; la evaluación ya intentó escribirse
      // con la sesión de Luis y las reglas la rechazaron.
      expect(resultadoAna, isNotNull);
      expect(resultadoAna.exito, isFalse);
      expect(resultadoAna.parcial, isTrue);
      expect(resultadoAna.ninos, 1);
      expect(await repo.contarPendientes(autorUid: anaUid), 2);
      expect(
        await repo.ultimaSubidaConfirmada(anaUid),
        DateTime(2026, 11, 30, 10),
      );
      expect(await repo.contarPendientes(autorUid: luisUid), 2);
      expect(await repo.ultimaSubidaConfirmada(luisUid), isNull);

      // Luis no puede leer la ficha de Ana ya escrita en el emulador.
      final firestoreLuis = FirebaseFirestore.instance;
      await expectLater(
        firestoreLuis.doc('promotores/$anaUid/ninos/${ninoAna.uuid}').get(),
        throwsA(
          isA<FirebaseException>().having(
            (error) => error.code,
            'code',
            'permission-denied',
          ),
        ),
      );

      // Ana regresa y completa las dos evaluaciones y la alerta ROJA.
      await auth.cerrarSesion();
      await entrar(anaEmail);
      final estrategiaAna2 = FirestoreStrategy(
        repo: repo,
        almacen: FirestoreAlmacen(auth: auth),
        conectividad: _RedFalsa(),
        ahora: () => DateTime(2026, 11, 30, 11),
      );
      final resultadoFinal = await estrategiaAna2.sincronizar(
        forzar: true,
        autorUid: anaUid,
      );

      expect(resultadoFinal.exito, isTrue);
      expect(resultadoFinal.evaluaciones, 2);
      expect(resultadoFinal.alertas, 1);
      expect(await repo.contarPendientes(autorUid: anaUid), 0);
      expect(
        await repo.ultimaSubidaConfirmada(anaUid),
        DateTime(2026, 11, 30, 11),
      );

      final firestoreAna = FirebaseFirestore.instance;
      final ninosAna = await firestoreAna
          .collection('promotores/$anaUid/ninos')
          .get();
      final evaluacionesAna = await firestoreAna
          .collection('promotores/$anaUid/evaluaciones')
          .get();
      expect(ninosAna.docs, hasLength(1));
      expect(evaluacionesAna.docs, hasLength(2));
      final alertaAna = await firestoreAna
          .doc('alertas_criticas/${anaUid}_${evalRojoAna.uuid}')
          .get();
      expect(alertaAna.exists, isTrue);
      expect(alertaAna.data()?['promotorUid'], anaUid);

      // Luis vuelve a entrar: no puede leer la alerta de Ana, pero Ana sí.
      await auth.cerrarSesion();
      luisUid = await entrar(luisEmail);
      final firestoreLuis2 = FirebaseFirestore.instance;
      await expectLater(
        firestoreLuis2
            .doc('alertas_criticas/${anaUid}_${evalRojoAna.uuid}')
            .get(),
        throwsA(
          isA<FirebaseException>().having(
            (error) => error.code,
            'code',
            'permission-denied',
          ),
        ),
      );

      await auth.cerrarSesion();
      await entrar(anaEmail);
      final alertaAna2 = await FirebaseFirestore.instance
          .doc('alertas_criticas/${anaUid}_${evalRojoAna.uuid}')
          .get();
      expect(alertaAna2.exists, isTrue);

      await DbNutriLaGuajira.instance.cerrar();
      final archivo = File(rutaDb);
      if (archivo.existsSync()) await archivo.delete();
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  testWidgets(
    'G real: confirmación perdida tras escribir; el reintento no duplica',
    (tester) async {
      await prepararFirebase();
      await auth.cerrarSesion();

      final sufijo = DateTime.now().microsecondsSinceEpoch;
      final email = 'g.$sufijo@test.local';
      await crearCuenta(email);
      final directorio = await getDatabasesPath();
      rutaDb = p.join(directorio, 'integracion_g_$sufijo.db');
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: rutaDb,
        omitirSemilla: true,
      );
      repo = Repositorio();
      await repo.contarNinos();
      final uid = await entrar(email);

      final idNino = await repo.insertarNino(
        Nino(
          nombres: 'G',
          apellidos: 'Ficticio',
          documento: 'INT-G-$sufijo',
          fechaNacimiento: DateTime(2024, 9, 15),
          sexo: 'F',
          tutor: 'Tutora Ficticia',
          comunidad: 'Ranchería Ficticia',
        ),
      );
      final nino = (await repo.ninoPorId(idNino))!;
      final evaluacion = await crearEvaluacion(
        nino,
        clasificacion: 'ROJO',
        color: 'rojo',
        edema: true,
        fecha: DateTime(2026, 11, 28, 9),
      );

      // El servidor recibe ficha, evaluación y alerta. El cliente pierde la
      // confirmación de la alerta después de que Firestore la escribió.
      final incierto = _AlmacenIncierto(
        FirestoreAlmacen(auth: auth),
        fallarEnLlamada: 3,
      );
      final estrategia = FirestoreStrategy(
        repo: repo,
        almacen: incierto,
        conectividad: _RedFalsa(),
        ahora: () => DateTime(2026, 11, 30, 10),
      );
      final primero = await estrategia.sincronizar(forzar: true, autorUid: uid);

      expect(primero.exito, isFalse);
      expect(await repo.contarPendientes(autorUid: uid), 1);
      expect(
        await repo.ultimaSubidaConfirmada(uid),
        DateTime(2026, 11, 30, 10),
      );

      final firestore = FirebaseFirestore.instance;
      final rutaEval = 'promotores/$uid/evaluaciones/${evaluacion.uuid}';
      final rutaAlerta = 'alertas_criticas/${uid}_${evaluacion.uuid}';
      expect((await firestore.doc(rutaEval).get()).exists, isTrue);
      expect((await firestore.doc(rutaAlerta).get()).exists, isTrue);

      final estrategia2 = FirestoreStrategy(
        repo: repo,
        almacen: FirestoreAlmacen(auth: auth),
        conectividad: _RedFalsa(),
        ahora: () => DateTime(2026, 11, 30, 11),
      );
      final reintento = await estrategia2.sincronizar(
        forzar: true,
        autorUid: uid,
      );

      expect(reintento.exito, isTrue);
      expect(reintento.evaluaciones, 1);
      expect(reintento.alertas, 1);
      expect(await repo.contarPendientes(autorUid: uid), 0);
      expect(
        await repo.ultimaSubidaConfirmada(uid),
        DateTime(2026, 11, 30, 11),
      );

      final evaluaciones = await firestore
          .collection('promotores/$uid/evaluaciones')
          .get();
      final alertas = await firestore
          .collection('alertas_criticas')
          .where('promotorUid', isEqualTo: uid)
          .get();
      expect(evaluaciones.docs, hasLength(1));
      expect(alertas.docs, hasLength(1));
      expect(alertas.docs.single.id, '${uid}_${evaluacion.uuid}');

      await auth.cerrarSesion();
      await DbNutriLaGuajira.instance.cerrar();
      final archivo = File(rutaDb);
      if (archivo.existsSync()) await archivo.delete();
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  testWidgets(
    'Recuperación real entre dos instalaciones SQLite y segunda descarga',
    (tester) async {
      await prepararFirebase();
      await auth.cerrarSesion();

      final sufijo = DateTime.now().microsecondsSinceEpoch;
      final email = 'recuperar.$sufijo@test.local';
      await crearCuenta(email);
      final directorio = await getDatabasesPath();
      final rutaA = p.join(directorio, 'instalacion_a_$sufijo.db');
      final rutaB = p.join(directorio, 'instalacion_b_$sufijo.db');

      // Instalación A: Ana crea y sube una ficha con dos visitas.
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: rutaA,
        omitirSemilla: true,
      );
      repo = Repositorio();
      await repo.contarNinos();
      anaUid = await entrar(email);
      final idNino = await repo.insertarNino(
        Nino(
          nombres: 'Ana',
          apellidos: 'Instalación A',
          documento: 'REC-A-$sufijo',
          fechaNacimiento: DateTime(2024, 9, 15),
          sexo: 'F',
          tutor: 'Tutora A',
          comunidad: 'Ranchería A',
        ),
      );
      ninoAna = (await repo.ninoPorId(idNino))!;
      final eval1 = await crearEvaluacion(
        ninoAna,
        clasificacion: 'AMARILLO',
        color: 'amarillo',
        edema: false,
        fecha: DateTime(2026, 11, 28, 9),
      );
      evalRojoAna = await crearEvaluacion(
        ninoAna,
        clasificacion: 'ROJO',
        color: 'rojo',
        edema: true,
        fecha: DateTime(2026, 11, 28, 10),
      );
      final subidaA = await FirestoreStrategy(
        repo: repo,
        almacen: FirestoreAlmacen(auth: auth),
        conectividad: _RedFalsa(),
        ahora: () => DateTime(2026, 11, 30, 9),
      ).sincronizar(forzar: true, autorUid: anaUid);
      expect(subidaA.exito, isTrue);
      final confirmadaA = await repo.ultimaSubidaConfirmada(anaUid);
      expect(confirmadaA, isNotNull);

      // Instalación B: SQLite independiente. Ocupa el id 1 con otra ficha.
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: rutaB,
        omitirSemilla: true,
      );
      repo = Repositorio(autorActual: anaUid);
      await repo.contarNinos();
      final idOcupado = await repo.insertarNino(
        Nino(
          nombres: 'Ocupa',
          apellidos: 'Id Uno',
          documento: 'REC-B-OCUPA-$sufijo',
          fechaNacimiento: DateTime(2025, 1, 1),
          sexo: 'M',
          tutor: 'Tutor B',
          comunidad: 'Ranchería B',
        ),
      );
      expect(idOcupado, 1);
      await repo.marcarSincronizados(autorUid: anaUid, ninos: [idOcupado]);

      final servicioB = RecuperacionHistorialService(
        repo: repo,
        lector: FirestoreLectorHistorial(auth: auth),
        tamanoPagina: 1,
      );
      final recuperacionB = await servicioB.recuperar(autorUid: anaUid);

      expect(recuperacionB.exito, isTrue);
      expect(recuperacionB.desdeServidor, isTrue);
      expect(recuperacionB.ninosInsertados, 1);
      expect(recuperacionB.evaluacionesInsertadas, 2);
      final ninosB = await repo.listarNinos();
      expect(ninosB, hasLength(2)); // ficha ocupada + ficha recuperada
      final recuperado = await repo.ninoPorUuid(ninoAna.uuid!);
      expect(recuperado, isNotNull);
      expect(recuperado!.id, isNot(1));
      final historialB = await repo.historial();
      expect(historialB, hasLength(2));
      expect(
        historialB.every((evaluacion) => evaluacion.ninoId == recuperado.id),
        isTrue,
      );
      expect(historialB.map((evaluacion) => evaluacion.uuid).toSet(), <String>{
        eval1.uuid!,
        evalRojoAna.uuid!,
      });
      expect(await repo.contarPendientes(autorUid: anaUid), 0);
      expect(await repo.ultimaSubidaConfirmada(anaUid), isNull);
      final dbB = await DbNutriLaGuajira.instance.bd;
      expect(await dbB.query(DbNutriLaGuajira.tablaAlertas), isEmpty);

      // En B (sin llamar a Firestore) se consulta el historial y se registra
      // una tercera visita.
      final tercera = await crearEvaluacion(
        recuperado,
        clasificacion: 'AMARILLO',
        color: 'amarillo',
        edema: false,
        fecha: DateTime(2026, 11, 29, 11),
      );
      expect(await repo.historial(ninoId: recuperado.id!), hasLength(3));
      final subidaB = await FirestoreStrategy(
        repo: repo,
        almacen: FirestoreAlmacen(auth: auth),
        conectividad: _RedFalsa(),
        ahora: () => DateTime(2026, 11, 30, 10),
      ).sincronizar(forzar: true, autorUid: anaUid);
      expect(subidaB.exito, isTrue);
      expect(subidaB.evaluaciones, 1);

      // A recupera de nuevo: ve las tres visitas una sola vez y conserva su
      // fecha de última subida confirmada.
      DbNutriLaGuajira.instance.configurarParaPruebas(
        ruta: rutaA,
        omitirSemilla: true,
      );
      repo = Repositorio(autorActual: anaUid);
      await repo.contarNinos();
      final servicioA = RecuperacionHistorialService(
        repo: repo,
        lector: FirestoreLectorHistorial(auth: auth),
        tamanoPagina: 1,
      );
      final recuperacionA = await servicioA.recuperar(autorUid: anaUid);

      expect(recuperacionA.exito, isTrue);
      expect(recuperacionA.evaluacionesInsertadas, 1);
      final historialA = await repo.historial();
      expect(historialA, hasLength(3));
      expect(historialA.map((evaluacion) => evaluacion.uuid).toSet(), <String>{
        eval1.uuid!,
        evalRojoAna.uuid!,
        tercera.uuid!,
      });
      expect(await repo.contarPendientes(autorUid: anaUid), 0);
      expect(await repo.ultimaSubidaConfirmada(anaUid), confirmadaA);

      await auth.cerrarSesion();
      await DbNutriLaGuajira.instance.cerrar();
      for (final ruta in <String>[rutaA, rutaB]) {
        final archivo = File(ruta);
        if (archivo.existsSync()) await archivo.delete();
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  testWidgets('Remisión real Ana -> Luis -> Ana, tercera cuenta y reinicio', (
    tester,
  ) async {
    await prepararFirebase();
    await auth.cerrarSesion();

    final sufijo = DateTime.now().microsecondsSinceEpoch;
    final anaEmail = 'rem-ana.$sufijo@test.local';
    final luisEmail = 'rem-luis.$sufijo@test.local';
    final terceroEmail = 'rem-tercero.$sufijo@test.local';
    await crearCuenta(anaEmail);
    await crearCuenta(luisEmail);
    await crearCuenta(terceroEmail);

    final directorio = await getDatabasesPath();
    final rutaAna = p.join(directorio, 'rem_ana_$sufijo.db');
    final rutaLuis = p.join(directorio, 'rem_luis_$sufijo.db');

    // S1.5: el directorio es administrado. Una cuenta ordinaria ya no puede
    // habilitarse a sí misma escribiendo su propio documento.
    final luisUid = await entrar(luisEmail);
    final almacenLuis = FirestoreAlmacenRemisiones(auth: auth);
    await expectLater(
      FirebaseFirestore.instance.collection('receptores').doc(luisUid).set(
        <String, Object?>{
          'nombre': 'Luis Ficticio',
          'institucion': 'Auto-habilitada — no permitida',
          'activo': true,
        },
      ),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await auth.cerrarSesion();

    // Ana crea ficha/evaluación y las sube.
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: rutaAna,
      omitirSemilla: true,
    );
    repo = Repositorio();
    await repo.contarNinos();
    anaUid = await entrar(anaEmail);

    // S1.1/S1.2: el directorio llega sembrado desde el entorno de confianza
    // (bypass de owner), no desde una cuenta de la app. Ana solo actúa como
    // UID de referencia para la allowlist del emulador.
    await _sembrarDirectorioEmulador(adminUid: anaUid, receptorUid: luisUid);

    final idNino = await repo.insertarNino(
      Nino(
        nombres: 'Ana',
        apellidos: 'Remitente',
        documento: 'REM-REAL-$sufijo',
        fechaNacimiento: DateTime(2024, 9, 15),
        sexo: 'F',
        tutor: 'Tutora Real',
        comunidad: 'Ranchería Real',
      ),
    );
    final nino = (await repo.ninoPorId(idNino))!;
    final evaluacion = await crearEvaluacion(
      nino,
      clasificacion: 'ROJO',
      color: 'rojo',
      edema: true,
      fecha: DateTime(2026, 12, 1, 9),
    );
    final subida = await FirestoreStrategy(
      repo: repo,
      almacen: FirestoreAlmacen(auth: auth),
      conectividad: _RedFalsa(),
      ahora: () => DateTime(2026, 12, 1, 9, 30),
    ).sincronizar(forzar: true, autorUid: anaUid);
    expect(subida.exito, isTrue);

    final receptores = await RemisionService(
      repo: repo,
      almacen: FirestoreAlmacenRemisiones(auth: auth),
    ).listarReceptores();
    expect(receptores.any((r) => r.uid == luisUid), isTrue);

    // Ana remite sin sesión: queda pendiente en SQLite.
    await auth.cerrarSesion();
    final servicioOffline = RemisionService(
      repo: repo,
      almacen: FirestoreAlmacenRemisiones(auth: auth),
      ahora: () => DateTime(2026, 12, 1, 10),
    );
    final creada = await servicioOffline.crearRemision(
      evaluacion: evaluacion,
      nino: nino,
      receptor: ReceptorHabilitado(uid: luisUid, nombre: 'Luis Ficticio'),
      emisorUid: anaUid,
      emisorNombre: 'Ana Remitente',
    );
    expect(creada.errorRecuperable, isTrue);
    final remisionUuid = creada.remision!.uuid;
    expect((await repo.remisionPorUuid(remisionUuid))!.sincronizada, isFalse);

    // Ana vuelve y reintenta con el mismo UUID.
    await entrar(anaEmail);
    final servicioAna = RemisionService(
      repo: repo,
      almacen: FirestoreAlmacenRemisiones(auth: auth),
      ahora: () => DateTime(2026, 12, 1, 10, 5),
    );
    final envio = await servicioAna.enviarPendientesEmisor(anaUid);
    expect(envio.exito, isTrue);
    expect(envio.enviadas, 1);
    expect((await repo.remisionPorUuid(remisionUuid))!.sincronizada, isTrue);

    // Luis, en otra SQLite, ve solo su remisión y confirma.
    await auth.cerrarSesion();
    await entrar(luisEmail);
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: rutaLuis,
      omitirSemilla: true,
    );
    repo = Repositorio(autorActual: luisUid);
    await repo.contarNinos();
    final servicioLuis = RemisionService(
      repo: repo,
      almacen: FirestoreAlmacenRemisiones(auth: auth),
      ahora: () => DateTime(2026, 12, 1, 11),
    );
    final bandeja = await servicioLuis.actualizarBandeja(luisUid);
    expect(bandeja.exito, isTrue, reason: bandeja.detalle);
    expect(bandeja.actualizadas, 1, reason: bandeja.detalle);
    final recibida = (await repo.remisionesRecibidas(luisUid)).single;
    expect(recibida.uuid, remisionUuid);
    expect(recibida.evaluacionUuid, evaluacion.uuid);
    expect(recibida.ninoNombre, 'Ana Remitente');
    expect(recibida.emisorUid, anaUid);
    expect(recibida.receptorUid, luisUid);
    expect(recibida.pesoKg, 8.8);

    final acuse = await servicioLuis.confirmarRecibida(
      remision: recibida,
      receptorUid: luisUid,
      receptorNombre: 'Luis Ficticio',
    );
    expect(acuse.confirmadas, 1);
    final primeraFecha = (await repo.remisionesRecibidas(luisUid))
        .single
        .confirmadaEn!;

    // Repetir el acuse no cambia la fecha ni duplica.
    final repetido = await servicioLuis.confirmarRecibida(
      remision: (await repo.remisionesRecibidas(luisUid)).single,
      receptorUid: luisUid,
      receptorNombre: 'Luis Ficticio',
    );
    expect(repetido.remision!.confirmadaEn, primeraFecha);
    final remotaRepetida = await almacenLuis.confirmarRecibida(
      uuid: remisionUuid,
      receptorUid: luisUid,
      receptorNombre: 'Luis Ficticio',
      momento: DateTime(2026, 12, 1, 12),
    );
    expect(remotaRepetida.confirmadaEn, primeraFecha);
    expect(await repo.remisionesRecibidas(luisUid), hasLength(1));

    // Luis no puede leer la carpeta de Ana.
    final firestoreLuis = FirebaseFirestore.instance;
    await expectLater(
      firestoreLuis
          .doc('promotores/$anaUid/evaluaciones/${evaluacion.uuid}')
          .get(),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );

    // Tercera cuenta: no lee la remisión ni puede confirmarla.
    await auth.cerrarSesion();
    final terceroUid = await entrar(terceroEmail);
    final firestoreTercero = FirebaseFirestore.instance;
    await expectLater(
      firestoreTercero.doc('remisiones/$remisionUuid').get(),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    expect(
      await FirestoreAlmacenRemisiones(auth: auth).leerAsignadas(terceroUid),
      isEmpty,
    );
    await expectLater(
      firestoreTercero.doc('remisiones/$remisionUuid').update({
        'estado': 'RECIBIDA',
        'confirmadaPor': terceroUid,
      }),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );

    // Ana descarga el acuse, lo conserva al reabrir y una subida tardía no
    // revierte el estado recibido.
    await auth.cerrarSesion();
    await entrar(anaEmail);
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: rutaAna,
      omitirSemilla: true,
    );
    repo = Repositorio(autorActual: anaUid);
    await repo.contarNinos();
    final servicioAna2 = RemisionService(
      repo: repo,
      almacen: FirestoreAlmacenRemisiones(auth: auth),
      ahora: () => DateTime(2026, 12, 1, 13),
    );
    final actualizacion = await servicioAna2.actualizarEmitidas(anaUid);
    expect(actualizacion.exito, isTrue);
    final enAna = (await repo.remisionesEmitidas(anaUid)).single;
    expect(enAna.recibida, isTrue);
    expect(enAna.confirmadaPor, luisUid);
    expect(enAna.confirmadaPorNombre, 'Luis Ficticio');
    expect(enAna.confirmadaEn, primeraFecha);

    await DbNutriLaGuajira.instance.cerrar();
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: rutaAna,
      omitirSemilla: true,
    );
    repo = Repositorio(autorActual: anaUid);
    await repo.contarNinos();
    expect((await repo.remisionesEmitidas(anaUid)).single.recibida, isTrue);

    final dbAna = await DbNutriLaGuajira.instance.bd;
    await dbAna.update(
      DbNutriLaGuajira.tablaRemisiones,
      {'estado': 'PENDIENTE', 'sincronizada': 0},
      where: 'uuid = ?',
      whereArgs: [remisionUuid],
    );
    final reintento = await servicioAna2.enviarPendientesEmisor(anaUid);
    expect(reintento.exito, isTrue);
    final trasReintento = (await repo.remisionPorUuid(remisionUuid))!;
    expect(trasReintento.recibida, isTrue);
    expect(trasReintento.confirmadaEn, primeraFecha);

    await auth.cerrarSesion();
    await DbNutriLaGuajira.instance.cerrar();
    for (final ruta in <String>[rutaAna, rutaLuis]) {
      final archivo = File(ruta);
      if (archivo.existsSync()) await archivo.delete();
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
