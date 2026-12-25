import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart' show Ed25519, KeyPair;
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/repositorio.dart';

/// Material determinista exclusivo de CI. Nunca usar esta raíz en una app.
Future<void> ensayoContinuidad(Directory dir) async {
  final db = DbNutriLaGuajira.instance;
  final repo = Repositorio(db: db, autorActual: 'ana');
  final ed = Ed25519();
  final raiz = await ed.newKeyPairFromSeed(List.generate(32, (i) => i));
  final supervisor = await ed.newKeyPairFromSeed(
    List.generate(32, (i) => i + 1),
  );
  final publica = base64UrlEncode((await supervisor.extractPublicKey()).bytes);
  Future<String> firmar(KeyPair clave, Object contenido) async {
    final bytes = utf8.encode(jsonEncode(contenido));
    final firma = await ed.sign(bytes, keyPair: clave);
    return '${base64UrlEncode(bytes)}.${base64UrlEncode(firma.bytes)}';
  }

  Future<String> perfil(int seq, {bool revocar = false}) => firmar(raiz, {
    'tipo': 'NLG-PERFIL-1',
    'secuencia': seq,
    'vence': '2099-01-01T00:00:00Z',
    'coordinacion': 'Brigada Demo',
    'usuarios': {
      'ana': ['Prueba'],
    },
    'revocadas': [if (revocar) publica],
    'rutas': {
      'institucion': 'Ensayo',
      'territorios': {
        'Prueba': {
          'telefono': '+12025550123',
          'revisionMinutos': 30,
          'version': 'p$seq',
          'plazos': {
            'rojo': [2, 4, 6],
            'amarillo': [10, 20, 30],
            'apoyo': [10, 20, 30],
          },
        },
      },
    },
    'supervisores': {
      'Ensayo': {
        'Prueba': {'uid': 'luis', 'publica': publica},
      },
    },
  });
  Future<void> abrir(String equipo) async {
    await db.cerrar();
    db.configurarParaPruebas(
      ruta: '${dir.path}/$equipo.db',
      omitirSemilla: true,
      cifrarEnsayo: true,
      referencias: [],
      referenciasEdad: [],
    );
  }

  final uno = await perfil(1);
  await abrir('a');
  await repo.instalarPerfil('ana', uno);
  final nino = await repo.insertarNino(
    Nino(
      nombres: 'Prueba',
      apellidos: 'Ejemplo',
      documento: 'DEMO',
      fechaNacimiento: DateTime(2025),
      sexo: 'F',
      tutor: 'Ejemplo',
      comunidad: 'Prueba',
    ),
  );
  await repo.detectar(
    uid: 'ana',
    nino: nino,
    borrador: 'prueba',
    motivo: 'Edema bilateral',
    regla: 'edema.v1',
    nivel: 'rojo',
    ahora: DateTime.now(),
  );
  Future<Gestion> actual() async => (await repo.gestiones('ana')).single;
  final g = await actual();
  expect(g.institucion, 'Ensayo');
  final copia = await repo.resguardar('ana');
  Future<bool> restaurar() =>
      repo.continuarAlerta('ana', copia.archivo, copia.clave, g.id);
  await repo.actuar(g, 'No localizado', 'Rama de ensayo');
  final rama = await repo.resguardar('ana');
  await abrir('b');
  await expectLater(restaurar(), throwsStateError);
  await expectLater(
    repo.instalarPerfil('ana', '${uno}alterado'),
    throwsA(anything),
  );
  await repo.instalarPerfil('ana', uno);
  expect(await restaurar(), isTrue);
  expect(await restaurar(), isFalse);
  await abrir('b');
  expect((await actual()).codigo, g.codigo);
  expect((await actual()).sms?.path, '+12025550123');
  expect(await (await db.bd).query('ninos'), isEmpty);
  await repo.actuar(await actual(), 'Notificada', 'Registro ficticio');
  await expectLater(
    repo.continuarAlerta('ana', rama.archivo, rama.clave, g.id),
    throwsStateError,
  );
  expect((await actual()).fase, 'Notificada');
  expect(await restaurar(), isFalse);
  for (final paso in [
    'Remitida',
    'Atendida',
    'Solicitar cierre administrativo',
  ]) {
    await repo.actuar(await actual(), paso, 'Ensayo');
  }
  Future<String> decision(Gestion alerta) => firmar(supervisor, {
    'uid': 'luis',
    'aprobar': true,
    'motivo': 'Ensayo',
    'reto': alerta.reto,
  });
  final previa = await decision(await actual());
  await repo.actuar(await actual(), 'Intento de contacto', 'Otra evidencia');
  await expectLater(
    repo.revisarSolicitud(await actual(), previa),
    throwsFormatException,
  );
  final ultima = await actual();
  final respuesta = await decision(ultima);
  final prueba = await repo.resguardar('ana');
  await repo.revisarSolicitud(ultima, respuesta);
  expect((await actual()).fase, 'Cerrada');
  expect((await repo.eventosGestion(ultima)).first['responsable'], 'luis');
  await expectLater(repo.revisarSolicitud(ultima, respuesta), throwsStateError);
  await abrir('c');
  await repo.instalarPerfil('ana', uno);
  await expectLater(
    repo.continuarAlerta('ana', prueba.archivo, prueba.clave, g.id),
    throwsStateError,
  );
  await restaurar();
  await repo.actuar(await actual(), 'Solicitar no aplica', 'Simulación');
  final antes = await actual();
  final firmado = await decision(antes);
  await repo.instalarPerfil('ana', await perfil(2, revocar: true));
  await expectLater(repo.instalarPerfil('ana', uno), throwsStateError);
  await expectLater(
    repo.instalarPerfil('ana', await perfil(3)),
    throwsStateError,
  );
  await expectLater(repo.revisarSolicitud(antes, firmado), throwsStateError);
  expect((await actual()).escalar(DateTime.now()), isTrue);
  await db.cerrar();
}
