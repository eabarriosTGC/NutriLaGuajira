import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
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
    expect(await (await db.bd).getVersion(), 16);
  });

  final hora = DateTime.utc(2026, 12, 24, 10);
  Future<void> detectar([String nombre = 'Edema']) => repo.detectar(
    uid: 'ana',
    nino: id,
    borrador: 'b',
    motivo: nombre,
    ahora: hora,
    plazo: const Duration(minutes: 5),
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
      await repo.actuar(original, 'SMS preparado', 'borrador');
      expect((await primera()).sinGestion, isTrue);
      await expectLater(
        repo.actuar(original, 'No aplica', 'obsoleto'),
        throwsStateError,
      );
      await expectLater(
        repo.actuar(await primera(), 'No aplica', '  '),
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
      }
      expect((await primera()).activa, isFalse);
      expect(await repo.eventosGestion(original), hasLength(10));
    },
  );
  test('No aplica exige motivo y conserva historial', () async {
    await detectar();
    await repo.actuar(await primera(), 'No aplica', 'Ingreso accidental');
    expect((await primera()).activa, isFalse);
    expect(
      (await repo.eventosGestion(await primera())).first['evidencia'],
      'Ingreso accidental',
    );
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
