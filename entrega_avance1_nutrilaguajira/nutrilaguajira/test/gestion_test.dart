import 'dart:convert';

import 'package:cryptography/cryptography.dart' show Ed25519;
import 'package:nutrilaguajira/services/supervision.dart';

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/screens/evaluacion_form_screen.dart';
import 'package:nutrilaguajira/screens/gestion_screen.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/decision_campo.dart';
import 'package:nutrilaguajira/services/nutricion_service.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = DbNutriLaGuajira.instance;
  late Directory temp;
  late Repositorio repo;
  late int id;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('agenda');
    db.configurarParaPruebas(
      ruta: '${temp.path}/visitas.db',
      referencias: [],
      referenciasEdad: [],
      omitirSemilla: true,
    );
    repo = Repositorio(db: db, autorActual: 'ana');
    id = await repo.insertarNino(
      Nino(
        nombres: 'Ejemplo',
        apellidos: 'Ficticio',
        documento: 'demo',
        fechaNacimiento: DateTime(2025),
        sexo: 'F',
        tutor: 'Demo',
        comunidad: 'Prueba',
      ),
    );
  });
  tearDown(() async {
    await db.cerrar();
    await temp.delete(recursive: true);
  });
  test('Migración desde v15 conserva la ficha y abre la cola vacía', () async {
    final anterior = await db.bd;
    await anterior.execute('DROP TABLE eventos_gestion');
    await anterior.execute('DROP TABLE gestiones');
    await anterior.setVersion(15);
    await db.cerrar();
    expect(await repo.gestiones('ana'), isEmpty);
    expect((await repo.ninoPorId(id))?.nombres, 'Ejemplo');
    expect(await (await db.bd).getVersion(), 19);
  });

  testWidgets('del formulario sin guardar a la cola tras reabrir SQLite', (
    t,
  ) async {
    final nino = await t.runAsync(() => repo.ninoPorId(id));
    await t.pumpWidget(
      MaterialApp(
        home: EvaluacionFormScreen(nino: nino!, repoGestion: repo),
      ),
    );
    Future<void> esperar(Finder texto) async {
      for (int i = 0; i < 100 && texto.evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await t.pump();
      }
      expect(texto, findsOneWidget);
    }

    final edema = find.text('Edema bilateral');
    await t.ensureVisible(edema);
    await t.tap(edema);
    await t.pump();
    await esperar(find.textContaining('Ver gestión ·'));
    await t.ensureVisible(edema);
    await t.tap(edema);
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(db.cerrar);
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: ColaGestion(repo, 'ana'))),
    );
    await esperar(find.text('Alertas por gestionar · 1'));
    await t.tap(find.text('Alertas por gestionar · 1'));
    await t.pump();
    await esperar(find.textContaining('Borrador sin evaluación'));
    expect(find.textContaining('Ejemplo · Edema bilateral'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  final hora = DateTime.utc(2020, 12, 24, 10);
  Future<void> detectar([String nombre = 'Edema']) => repo.detectar(
    uid: 'ana',
    nino: id,
    borrador: 'b',
    motivo: nombre,
    ahora: hora,
    perfil: '{"institucion":"Ensayo","revisionMinutos":30,"version":"ensayo-1","territorios":{"Prueba":"+12025550123"},"plazos":{"rojo":[5,10,15]}}',
    nivel: 'rojo',
    regla: 'edema.v1',
    plazo: const Duration(minutes: 5),
  );
  test(
    'v16 conserva alertas, cierres y evidencias sin inferir su ruta',
    () async {
      await detectar();
      final base = await db.bd;
      await base.update('gestiones', {'fase': 'Cerrada'});
      for (final columna in [
        'regla',
        'nivel',
        'institucion',
        'territorio',
        'destino',
        'notificar',
        'remitir',
        'atender',
        'revision_pendiente',
        'fuera_tabla',
      ]) {
        await base.execute('ALTER TABLE gestiones DROP COLUMN $columna');
      }
      await base.setVersion(16);
      await db.cerrar();
      final g = (await repo.gestiones('ana')).single;
      expect(g.descripcion, contains('administrativamente'));
      expect(g.revisar, isTrue);
      expect(g.sms, isNull);
      expect(g.proximo, isNull);
      expect((await repo.eventosGestion(g)).single['accion'], 'Detectada');
    },
  );
  Future<Gestion> primera() async => (await repo.gestiones('ana')).first;
  test(
    'Borrador, deduplicación, SLA, reapertura y asociación al guardar',
    () async {
      await Future.wait([detectar(), detectar(), detectar('Respiración')]);
      await db.cerrar();
      expect((await repo.gestiones('ana')), hasLength(2));
      final g = await primera();
      expect(g.evaluacion, isNull);
      expect(g.vencida(hora), isFalse);
      expect(g.vencida(hora.add(const Duration(minutes: 5))), isTrue);
      final ev = await repo.insertarEvaluacion(
        Evaluacion(
          ninoId: id,
          fecha: hora,
          edadMeses: 15,
          pesoKg: 10,
          tallaCm: 75,
          muacCm: 13,
          edema: true,
          zPesoTalla: 0,
          clasificacion: 'ROJO',
          color: 'rojo',
          observacion: 'Prueba',
        ),
        borrador: 'b',
      );
      expect(
        (await repo.gestiones('ana')).every((e) => e.evaluacion == ev),
        isTrue,
      );
    },
  );
  test('No se puede leer ni cambiar la gestión de otra cuenta', () async {
    await detectar();
    final g = await primera();
    repo.establecerAutor('luis');
    expect(await repo.gestiones('luis'), isEmpty);
    await expectLater(repo.actuar(g, 'Notificada', 'nota'), throwsStateError);
    await expectLater(repo.eventosGestion(g), throwsStateError);
    await expectLater(
      repo.detectar(
        uid: 'luis',
        nino: id,
        borrador: 'otro',
        motivo: 'X',
        ahora: hora,
      ),
      throwsStateError,
    );
  });
  test(
    'Abrir SMS no acredita gestión, atención ni cierre. Rechaza carreras',
    () async {
      await detectar();
      final original = await primera();
      expect(original.sms!.path, '+12025550123');
      expect(original.sms!.queryParameters['body'], contains(original.codigo));
      expect(original.sms.toString(), isNot(contains('Ejemplo')));
      expect(original.regla, 'edema.v1');
      await repo.actuar(original, 'SMS preparado', 'borrador');
      expect((await primera()).sinGestion, isTrue);
      await expectLater(
        repo.actuar(original, 'Solicitar no aplica', 'obsoleto'),
        throwsStateError,
      );
      await expectLater(
        repo.actuar(await primera(), 'Solicitar no aplica', '  '),
        throwsArgumentError,
      );
      await expectLater(
        repo.actuar(await primera(), 'Cerrada', 'prematuro'),
        throwsArgumentError,
      );
      for (final a in [
        'Intento de contacto',
        'No localizado',
        'Familia no acepta',
        'Pérdida de seguimiento',
      ]) {
        await repo.actuar(await primera(), a, 'motivo');
        expect((await primera()).activa, isTrue);
        expect((await primera()).fase, 'Detectada');
      }
      for (final a in fasesGestion.skip(1)) {
        await repo.actuar(await primera(), a, 'evidencia');
        final g = await primera();
        if (a == 'Notificada') {
          expect(g.proximo!.toUtc(), hora.add(const Duration(minutes: 10)));
        }
        if (a == 'Remitida') {
          expect(g.proximo!.toUtc(), hora.add(const Duration(minutes: 15)));
        }
      }
      expect((await primera()).activa, isTrue);
      expect((await primera()).revisar, isTrue);
      expect(await repo.eventosGestion(original), hasLength(10));
    },
  );
  test('No aplica exige motivo y conserva historial', () async {
    await detectar();
    await expectLater(
      repo.actuar(await primera(), 'No aplica', 'nota'),
      throwsArgumentError,
    );
    await repo.actuar(
      await primera(),
      'Solicitar no aplica',
      'Ingreso accidental',
    );
    expect((await primera()).opciones, isNot(contains('Solicitar no aplica')));
    expect((await primera()).activa, isTrue);
    expect((await primera()).revisar, isTrue);
    expect(
      (await repo.eventosGestion(await primera())).first['evidencia'],
      'Ingreso accidental',
    );
  });
  test('Sin perfil no hay SMS ni pérdida automática. El rechazo no elimina la alerta', () async {
    await repo.detectar(
      uid: 'ana',
      nino: id,
      borrador: 'b',
      motivo: 'Prueba',
      ahora: hora,
      perfil: '{}',
    );
    await repo.marcarFueraTabla('ana', 'b');
    await db.cerrar();
    final g = await primera();
    expect(g.fueraTabla, isTrue);
    expect(g.evaluacion, isNull);
    expect(g.sms, isNull);
    expect(g.opciones, isNot(contains('Pérdida de seguimiento')));
    await expectLater(
      repo.actuar(g, 'SMS preparado', 'nota'),
      throwsArgumentError,
    );
  });
  test('Resguardo legible por titular, rechaza alteración, otra clave y otra cuenta', () async {
    await detectar();
    final copia = await repo.resguardar('ana');
    final otra = await repo.resguardar('ana');
    expect(String.fromCharCodes(copia.archivo), isNot(contains('Ejemplo')));
    final datos = await repo.consultarResguardo(
      'ana',
      copia.archivo,
      copia.clave,
    );
    expect(datos['gestiones'].single['id'], (await primera()).id);
    expect(datos['eventos'].single['accion'], 'Detectada');
    expect(await repo.gestiones('ana'), hasLength(1));
    await expectLater(
      repo.consultarResguardo('ana', copia.archivo, otra.clave),
      throwsA(anything),
    );
    repo.establecerAutor('luis');
    await expectLater(
      repo.consultarResguardo('luis', copia.archivo, copia.clave),
      throwsA(anything),
    );
    repo.establecerAutor('ana');
    copia.archivo[12] ^= 1;
    await expectLater(
      repo.consultarResguardo('ana', copia.archivo, copia.clave),
      throwsA(anything),
    );
  });
  test('Firma sin red vinculada al revisor y al reto', () async {
    final algoritmo = Ed25519();
    final par = await algoritmo.newKeyPair();
    final publica = base64UrlEncode((await par.extractPublicKey()).bytes);
    final directorio = jsonEncode({
      'Ensayo': {
        'Prueba': {'uid': 'luis', 'publica': publica},
      },
    });
    expect(
      Supervisor.para('Ensayo', 'Prueba', 'luis', directorio: directorio),
      isNull,
    );
    expect(
      Supervisor.para('Ensayo', 'Otra', 'ana', directorio: directorio),
      isNull,
    );
    final supervisor = Supervisor.para(
      'Ensayo',
      'Prueba',
      'ana',
      directorio: directorio,
    )!;
    final cuerpo = utf8.encode(
      jsonEncode({
        'reto': 'x',
        'uid': 'luis',
        'aprobar': true,
        'motivo': 'prueba',
      }),
    );
    final firma = await algoritmo.sign(cuerpo, keyPair: par);
    final respuesta =
        '${base64UrlEncode(cuerpo)}.${base64UrlEncode(firma.bytes)}';
    expect((await supervisor.validar('x', respuesta)).aprobar, isTrue);
    await expectLater(
      supervisor.validar('y', respuesta),
      throwsFormatException,
    );
  });
  test('Orden causal, plazo congelado y rechazo de aprobación local', () async {
    await detectar();
    final inicial = await primera();
    await repo.actuar(inicial, 'Solicitar no aplica', 'Prueba');
    final pendiente = await primera();
    expect(pendiente.revisionHasta, isNotNull);
    expect(pendiente.ultimoEvento, isNotNull);
    expect(pendiente.reto, isNot(inicial.reto));
    expect(pendiente.politica, contains('ensayo-1'));
    await repo.detectar(
      uid: 'ana',
      nino: id,
      borrador: 'b',
      motivo: 'Edema',
      ahora: hora,
      perfil: '{}',
    );
    expect((await primera()).politica, inicial.politica);
    final eventos = await repo.eventosGestion(pendiente);
    expect(eventos.first['padre'], eventos.last['evento']);
    expect(eventos.first['dispositivo'], isNotNull);
    await expectLater(
      repo.revisarSolicitud(pendiente, 'sin firma'),
      throwsA(anything),
    );
    expect((await primera()).activa, isTrue);
  });
  test(
    'Otro SQLite abre el paquete sin heredar datos ni escribir la cola',
    () async {
      await detectar();
      final copia = await repo.resguardar('ana');
      await db.cerrar();
      db.configurarParaPruebas(
        ruta: '${temp.path}/otro.db',
        referencias: [],
        referenciasEdad: [],
        omitirSemilla: true,
      );
      final nuevo = Repositorio(db: db, autorActual: 'ana');
      final datos = await nuevo.consultarResguardo(
        'ana',
        copia.archivo,
        copia.clave,
      );
      expect(datos['eventos'].single['accion'], 'Detectada');
      expect(await nuevo.gestiones('ana'), isEmpty);
    },
  );

  if (const bool.fromEnvironment('ENSAYO_FIRMA')) {
    test(
      'Supervisor decide una vez, conserva a ambos actores y rechaza repetir',
      () async {
        final ed = Ed25519();
        final par = await ed.newKeyPairFromSeed(List.generate(32, (i) => i));
        await detectar();
        for (final aprobar in [false, true]) {
          await repo.actuar(
            await primera(),
            'Solicitar no aplica',
            'Error ficticio',
          );
          final g = await primera();
          final cuerpo = utf8.encode(
            jsonEncode({
              'uid': 'luis',
              'reto': g.reto,
              'motivo': 'Revisado',
              'aprobar': aprobar,
            }),
          );
          final firma = await ed.sign(cuerpo, keyPair: par);
          final respuesta =
              '${base64UrlEncode(cuerpo)}.${base64UrlEncode(firma.bytes)}';
          await repo.revisarSolicitud(g, respuesta);
          final actual = await primera();
          expect(actual.activa, !aprobar);
          expect(actual.revisar, isFalse);
          final evento = (await repo.eventosGestion(actual)).first;
          expect(evento['responsable'], 'luis');
          expect(evento['autor'], 'ana');
          await expectLater(
            repo.revisarSolicitud(g, respuesta),
            throwsStateError,
          );
        }
      },
    );
  }
  test('v18 migra con FK obligatoria y conserva la cadena', () async {
    final base = await db.bd;
    final tablas = await base.rawQuery(
      "SELECT name,sql FROM sqlite_master WHERE name IN ('gestiones','eventos_gestion')",
    );
    await base.execute('DROP TABLE eventos_gestion');
    await base.execute('DROP TABLE gestiones');
    for (final nombre in ['gestiones', 'eventos_gestion']) {
      final fila = tablas.firstWhere((r) => r['name'] == nombre);
      final sql = fila['sql'] as String;
      await base.execute(
        sql.replaceFirst(
          'nino INTEGER REFERENCES',
          'nino INTEGER NOT NULL REFERENCES',
        ),
      );
    }
    await base.execute('ALTER TABLE gestiones DROP COLUMN ficha_resguardo');
    await base.execute('ALTER TABLE gestiones DROP COLUMN nombre_resguardo');
    await detectar();
    final uuid = (await base.query('eventos_gestion')).single['evento'];
    await base.execute('DROP TABLE perfiles_firmados');
    await base.setVersion(18);
    await db.cerrar();
    final conservada = await primera();
    expect(conservada.ultimoEvento, uuid);
    expect(conservada.nombre, 'Ejemplo');
    expect(await (await db.bd).rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  test('Signos estructurados antes de guardar', () {
    for (final k in [...DecisionCampo.criticos, ...DecisionCampo.revisar]) {
      expect(
        DecisionCampo(edema: false, respuestas: {k: 'Sí'}).motivos,
        isNotEmpty,
      );
      expect(
        DecisionCampo(edema: false, respuestas: {k: 'No evaluado'}).visible,
        isFalse,
      );
    }
  });
  test(
    '484 referencias por sexo y postura, seis cortes con vecinos y edema',
    () {
      final refs = ReferenciasLoader.desdeCsv(
        File('assets/who_referencia_pt.csv').readAsStringSync(),
      );
      expect(refs, hasLength(484));
      final motor = NutricionService(refs);
      var total = 0;
      for (final r in refs) {
        final edad = r.tipo.clave == 'L' ? 23 : 24;
        for (final corte in [-3, -2, -1, 1, 2, 3]) {
          for (final delta in [-0.1, 0.0, 0.1]) {
            final z = corte + delta;
            final peso = r.m * math.pow(1 + r.l * r.s * z, 1 / r.l);
            final res = motor.evaluar(
              sexo: r.sexo,
              edadMeses: edad,
              pesoKg: peso,
              tallaCm: r.tallaCm,
              muacCm: 13,
              edema: false,
              validarRangos: false,
            );
            expect(res.zPesoTalla, closeTo(z, 1e-10));
            final esperado = z < -3
                ? 0
                : z < -2
                ? 1
                : z < -1
                ? 2
                : z <= 1
                ? 3
                : z <= 2
                ? 4
                : z <= 3
                ? 5
                : 6;
            expect(CategoriaPt.de(res.zPesoTalla).index, esperado);
            total++;
          }
        }
        expect(
          motor
              .evaluar(
                sexo: r.sexo,
                edadMeses: edad,
                pesoKg: r.m,
                tallaCm: r.tallaCm,
                muacCm: 13,
                edema: true,
              )
              .clasificacion,
          ClasificacionNutricional.rojo,
        );
      }
      expect(total, 8712);
    },
  );
}
