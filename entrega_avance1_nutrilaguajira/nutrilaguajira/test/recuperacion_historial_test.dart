import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/db_nutrilaguajira.dart';
import 'package:nutrilaguajira/data/models/evaluacion.dart';
import 'package:nutrilaguajira/data/models/control_nutricional.dart';
import 'package:nutrilaguajira/data/models/nino.dart';
import 'package:nutrilaguajira/data/models/referencia_edad.dart';
import 'package:nutrilaguajira/data/models/referencia_who.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/services/firestore_strategy.dart';
import 'package:nutrilaguajira/services/recuperacion_historial_service.dart';
import 'package:nutrilaguajira/services/referencias_edad_loader.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _LectorFalso implements LectorHistorialNube {
  _LectorFalso({
    required this.uid,
    this.disponible = true,
    this.origen = OrigenLecturaRemota.servidor,
    Map<String, List<DocumentoHistorialRemoto>>? colecciones,
  }) : colecciones = colecciones ?? <String, List<DocumentoHistorialRemoto>>{};

  @override
  bool disponible;

  @override
  String? uid;

  final Map<String, List<DocumentoHistorialRemoto>> colecciones;
  OrigenLecturaRemota origen;
  int? fallarEnLlamada;
  int? cambiarUidDespuesDeLlamada;
  String? nuevoUid;
  int llamadas = 0;

  @override
  Future<PaginaHistorialRemota> leerPagina({
    required String rutaColeccion,
    required int limite,
    Object? cursor,
  }) async {
    llamadas++;
    if (cambiarUidDespuesDeLlamada == llamadas) {
      uid = nuevoUid;
    }
    if (fallarEnLlamada == llamadas) {
      throw StateError('interrupción simulada en la llamada $llamadas');
    }
    final documentos =
        colecciones[rutaColeccion] ?? const <DocumentoHistorialRemoto>[];
    final inicio = cursor is int ? cursor : 0;
    final fin = math.min(inicio + limite, documentos.length);
    return PaginaHistorialRemota(
      documentos: documentos.sublist(inicio, fin),
      cursor: fin,
      tieneMas: fin < documentos.length,
      origen: origen,
    );
  }
}

Nino _ninoRemoto({String uuid = 'nino-remoto'}) => Nino(
  nombres: 'Ana',
  apellidos: 'Remota',
  documento: 'REM-$uuid',
  fechaNacimiento: DateTime(2024, 9, 15),
  sexo: 'F',
  tutor: 'Tutora Remota',
  comunidad: 'Ranchería Remota',
  createdAt: DateTime(2026, 1, 1),
  uuid: uuid,
  sincronizado: true,
  updatedAt: DateTime(2026, 11, 28, 9),
  autorUid: 'uid-ana',
  origen: 'nutrilaguajira-movil',
);

Evaluacion _evaluacionRemota({
  required String uuid,
  required String ninoUuid,
  DateTime? fecha,
  double pesoKg = 10.5,
  String clasificacion = 'AMARILLO',
  String color = 'amarillo',
}) => Evaluacion(
  id: 10,
  ninoId: 1,
  fecha: fecha ?? DateTime(2026, 11, 28, 10),
  edadMeses: 26,
  pesoKg: pesoKg,
  tallaCm: 86,
  muacCm: 12.5,
  edema: false,
  zPesoTalla: -1.2,
  zTallaEdad: -0.8,
  zPesoEdad: -0.7,
  clasificacion: clasificacion,
  color: color,
  observacion: 'Evaluación remota ficticia.',
  control: ControlNutricional.desde({
    'modalidad': ControlNutricional.completa,
    'plan': 'Revisar acuerdos',
    'agua': 'No',
  }),
  sincronizado: true,
  ninoUuid: ninoUuid,
  lat: 11.1,
  lng: -72.2,
  uuid: uuid,
  updatedAt: DateTime(2026, 11, 28, 10),
  autorUid: 'uid-ana',
  origen: 'nutrilaguajira-movil',
);

Map<String, List<DocumentoHistorialRemoto>> _colecciones({
  required List<Nino> ninos,
  required List<Evaluacion> evaluaciones,
  String uid = 'uid-ana',
}) => <String, List<DocumentoHistorialRemoto>>{
  'promotores/$uid/ninos': ninos
      .map(
        (nino) => DocumentoHistorialRemoto(
          id: nino.uuid!,
          datos: FirestoreStrategy.documentoNino(uid, nino).datos,
        ),
      )
      .toList(),
  'promotores/$uid/evaluaciones': evaluaciones
      .map(
        (evaluacion) => DocumentoHistorialRemoto(
          id: evaluacion.uuid!,
          datos: FirestoreStrategy.documentoEvaluacion(uid, evaluacion).datos,
        ),
      )
      .toList(),
};

void main() {
  late Directory temporal;
  late Repositorio repo;
  late List<ReferenciaWho> referenciasPt;
  late List<ReferenciaEdad> referenciasEdad;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    referenciasPt = ReferenciasLoader.desdeCsv(
      File('assets/who_referencia_pt.csv').readAsStringSync(),
    );
    referenciasEdad = ReferenciasEdadLoader.desdeCsv(
      File('assets/who_referencia_edad.csv').readAsStringSync(),
    );
  });

  Future<void> abrirInstalacion(
    String nombre, {
    String autor = 'uid-ana',
  }) async {
    DbNutriLaGuajira.instance.configurarParaPruebas(
      ruta: '${temporal.path}/$nombre.db',
      referencias: referenciasPt,
      referenciasEdad: referenciasEdad,
      omitirSemilla: true,
    );
    repo = Repositorio(autorActual: autor);
    await repo.contarNinos();
  }

  setUp(() async {
    temporal = await Directory.systemTemp.createTemp('recuperacion_test_');
    await abrirInstalacion('b');
  });

  tearDown(() async {
    await DbNutriLaGuajira.instance.cerrar();
    if (temporal.existsSync()) {
      await temporal.delete(recursive: true);
    }
  });

  test(
    'A. B recupera ficha y dos visitas por UUID, con valores intactos',
    () async {
      final nino = _ninoRemoto();
      final eval1 = _evaluacionRemota(uuid: 'eval-1', ninoUuid: nino.uuid!);
      final eval2 = _evaluacionRemota(
        uuid: 'eval-2',
        ninoUuid: nino.uuid!,
        fecha: DateTime(2026, 11, 29, 9),
        pesoKg: 8.8,
        clasificacion: 'ROJO',
        color: 'rojo',
      );
      final lector = _LectorFalso(
        uid: 'uid-ana',
        colecciones: _colecciones(ninos: [nino], evaluaciones: [eval1, eval2]),
      );
      final servicio = RecuperacionHistorialService(
        repo: repo,
        lector: lector,
        tamanoPagina: 1,
      );

      final resultado = await servicio.recuperar(autorUid: 'uid-ana');

      expect(resultado.exito, isTrue);
      expect(resultado.desdeServidor, isTrue);
      expect(resultado.ninosInsertados, 1);
      expect(resultado.evaluacionesInsertadas, 2);

      final ninos = await repo.listarNinos();
      expect(ninos, hasLength(1));
      expect(ninos.single.uuid, 'nino-remoto');
      expect(ninos.single.nombreCompleto, 'Ana Remota');
      expect(ninos.single.origen, 'nutrilaguajira-movil');

      final historial = await repo.historial();
      expect(historial, hasLength(2));
      expect(historial.map((evaluacion) => evaluacion.uuid).toSet(), <String>{
        'eval-1',
        'eval-2',
      });
      expect(
        historial.every((evaluacion) => evaluacion.ninoId == ninos.single.id),
        isTrue,
      );
      expect(historial.every((evaluacion) => evaluacion.sincronizado), isTrue);
      expect(
        historial.every((evaluacion) => evaluacion.origen != null),
        isTrue,
      );
      final rojo = historial.firstWhere(
        (evaluacion) => evaluacion.uuid == 'eval-2',
      );
      expect(rojo.pesoKg, 8.8);
      expect(rojo.control!.datos['plan'], 'Revisar acuerdos');
      expect(rojo.control!.datos['agua'], 'No');
      expect(rojo.clasificacion, 'ROJO');
      expect(rojo.lat, 11.1);

      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), isNull);
      final db = await DbNutriLaGuajira.instance.bd;
      expect(await db.query(DbNutriLaGuajira.tablaAlertas), isEmpty);
    },
  );

  test('B. un id local ocupado no recibe evaluaciones recuperadas', () async {
    final idOcupado = await repo.insertarNino(
      Nino(
        nombres: 'Otra',
        apellidos: 'Ficha',
        documento: 'LOCAL-1',
        fechaNacimiento: DateTime(2025, 1, 1),
        sexo: 'M',
        tutor: 'Tutor local',
        comunidad: 'Ranchería Local',
      ),
    );
    expect(idOcupado, 1);

    final nino = _ninoRemoto();
    final evaluacion = _evaluacionRemota(
      uuid: 'eval-remota',
      ninoUuid: nino.uuid!,
    );
    final lector = _LectorFalso(
      uid: 'uid-ana',
      colecciones: _colecciones(ninos: [nino], evaluaciones: [evaluacion]),
    );
    final servicio = RecuperacionHistorialService(
      repo: repo,
      lector: lector,
      tamanoPagina: 1,
    );

    final resultado = await servicio.recuperar(autorUid: 'uid-ana');

    expect(resultado.exito, isTrue);
    final ocupada = await repo.ninoPorId(1);
    expect(ocupada, isNotNull);
    expect(ocupada!.documento, 'LOCAL-1');
    final recuperado = await repo.ninoPorUuid('nino-remoto');
    expect(recuperado, isNotNull);
    expect(recuperado!.id, isNot(1));
    final eval = await repo.evaluacionPorUuid('eval-remota');
    expect(eval, isNotNull);
    expect(eval!.ninoId, recuperado.id);
    expect(eval.ninoId, isNot(1));
  });

  test(
    'C. segunda recuperación no duplica y conserva pendiente/local ausente',
    () async {
      final nino = _ninoRemoto();
      final eval1 = _evaluacionRemota(uuid: 'eval-1', ninoUuid: nino.uuid!);
      final eval2 = _evaluacionRemota(uuid: 'eval-2', ninoUuid: nino.uuid!);
      final colecciones = _colecciones(
        ninos: [nino],
        evaluaciones: [eval1, eval2],
      );
      final lector = _LectorFalso(uid: 'uid-ana', colecciones: colecciones);
      final servicio = RecuperacionHistorialService(
        repo: repo,
        lector: lector,
        tamanoPagina: 1,
      );

      await servicio.recuperar(autorUid: 'uid-ana');
      expect(await repo.historial(), hasLength(2));

      // Novedad remota: tercera visita.
      colecciones['promotores/uid-ana/evaluaciones']!.add(
        DocumentoHistorialRemoto(
          id: 'eval-3',
          datos: FirestoreStrategy.documentoEvaluacion(
            'uid-ana',
            _evaluacionRemota(uuid: 'eval-3', ninoUuid: nino.uuid!),
          ).datos,
        ),
      );
      final segunda = await servicio.recuperar(autorUid: 'uid-ana');
      expect(segunda.exito, isTrue);
      expect(await repo.historial(), hasLength(3));

      // Registro local ausente en la respuesta remota.
      await repo.insertarNino(
        Nino(
          nombres: 'Solo',
          apellidos: 'Local',
          documento: 'LOCAL-AUSENTE',
          fechaNacimiento: DateTime(2025, 2, 2),
          sexo: 'F',
          tutor: 'Tutora local',
          comunidad: 'Ranchería Local',
        ),
      );

      // Modificación local pendiente con el mismo UUID remoto.
      final db = await DbNutriLaGuajira.instance.bd;
      await db.update(
        DbNutriLaGuajira.tablaEvaluaciones,
        {'sincronizado': 0, 'peso_kg': 99.0},
        where: 'uuid = ?',
        whereArgs: ['eval-2'],
      );

      final tercera = await servicio.recuperar(autorUid: 'uid-ana');
      expect(tercera.exito, isTrue);
      expect(tercera.conflictos, isNotEmpty);
      final conflictuada = await repo.evaluacionPorUuid('eval-2');
      expect(conflictuada!.pesoKg, 99.0);
      expect(conflictuada.sincronizado, isFalse);
      expect(await repo.listarNinos(), hasLength(2));
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 2);
    },
  );

  test(
    'D. corte entre páginas: deja SQLite consistente y el reintento completa',
    () async {
      final nino1 = _ninoRemoto(uuid: 'nino-1');
      final nino2 = _ninoRemoto(uuid: 'nino-2');
      final evaluacion = _evaluacionRemota(uuid: 'eval-1', ninoUuid: 'nino-1');
      final lector = _LectorFalso(
        uid: 'uid-ana',
        colecciones: _colecciones(
          ninos: [nino1, nino2],
          evaluaciones: [evaluacion],
        ),
      )..fallarEnLlamada = 2;
      final servicio = RecuperacionHistorialService(
        repo: repo,
        lector: lector,
        tamanoPagina: 1,
      );
      final confirmada = DateTime(2026, 11, 27, 8);
      await repo.registrarSubidaConfirmada(
        autorUid: 'uid-ana',
        momento: confirmada,
      );

      final interrumpida = await servicio.recuperar(autorUid: 'uid-ana');

      expect(interrumpida.exito, isFalse);
      expect(interrumpida.parcial, isTrue);
      expect(interrumpida.ninosInsertados, 1);
      expect(await repo.listarNinos(), hasLength(1));
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), confirmada);
      final db = await DbNutriLaGuajira.instance.bd;
      expect(await db.query(DbNutriLaGuajira.tablaAlertas), isEmpty);

      lector.fallarEnLlamada = null;
      final reintento = await servicio.recuperar(autorUid: 'uid-ana');

      expect(reintento.exito, isTrue);
      expect(await repo.listarNinos(), hasLength(2));
      final historial = await repo.historial();
      expect(historial, hasLength(1));
      final nino1Local = await repo.ninoPorUuid('nino-1');
      expect(historial.single.ninoId, nino1Local!.id);
      expect(await repo.ultimaSubidaConfirmada('uid-ana'), confirmada);
      expect(await repo.contarPendientes(autorUid: 'uid-ana'), 0);
    },
  );

  test(
    'F. una página de caché se rechaza y no se presenta como confirmada',
    () async {
      final nino = _ninoRemoto();
      final lector = _LectorFalso(
        uid: 'uid-ana',
        origen: OrigenLecturaRemota.cache,
        colecciones: _colecciones(ninos: [nino], evaluaciones: const []),
      );
      final servicio = RecuperacionHistorialService(repo: repo, lector: lector);

      final resultado = await servicio.recuperar(autorUid: 'uid-ana');

      expect(resultado.exito, isFalse);
      expect(resultado.desdeServidor, isFalse);
      expect(resultado.detalle, contains('caché'));
      expect(await repo.listarNinos(), isEmpty);
    },
  );

  test(
    'E. cuenta ajena, demo, cambio de sesión y documento incompleto',
    () async {
      final nino = _ninoRemoto();
      final evaluacion = _evaluacionRemota(
        uuid: 'eval-1',
        ninoUuid: nino.uuid!,
      );

      // Cuenta ajena: lee su propia ruta vacía, no la de Ana.
      final lectorLuis = _LectorFalso(
        uid: 'uid-luis',
        colecciones: _colecciones(ninos: [nino], evaluaciones: [evaluacion]),
      );
      final servicioLuis = RecuperacionHistorialService(
        repo: repo,
        lector: lectorLuis,
      );
      final resultadoLuis = await servicioLuis.recuperar(autorUid: 'uid-luis');
      expect(resultadoLuis.exito, isTrue);
      expect(await repo.listarNinos(), isEmpty);

      // Demo: no disponible.
      final lectorDemo = _LectorFalso(uid: 'local:promotor', disponible: false);
      final servicioDemo = RecuperacionHistorialService(
        repo: repo,
        lector: lectorDemo,
      );
      final resultadoDemo = await servicioDemo.recuperar();
      expect(resultadoDemo.omitido, isTrue);
      expect(await repo.listarNinos(), isEmpty);

      // Cambio de sesión a mitad: guarda lo confirmado y se detiene.
      final lectorCambio =
          _LectorFalso(
              uid: 'uid-ana',
              colecciones: _colecciones(
                ninos: [
                  _ninoRemoto(uuid: 'nino-1'),
                  _ninoRemoto(uuid: 'nino-2'),
                ],
                evaluaciones: [evaluacion],
              ),
              origen: OrigenLecturaRemota.servidor,
            )
            ..cambiarUidDespuesDeLlamada = 1
            ..nuevoUid = 'uid-luis';
      final servicioCambio = RecuperacionHistorialService(
        repo: repo,
        lector: lectorCambio,
        tamanoPagina: 1,
      );
      final resultadoCambio = await servicioCambio.recuperar(
        autorUid: 'uid-ana',
      );
      expect(resultadoCambio.exito, isFalse);
      expect(resultadoCambio.interrumpidoPorSesion, isTrue);
      expect(resultadoCambio.autorUid, 'uid-ana');
      expect(await repo.listarNinos(), hasLength(1));

      // Documento incompleto: evaluación sin ninoUuid no se inserta.
      await abrirInstalacion('incompleto');
      final documentoSinNino = Map<String, Object?>.from(
        FirestoreStrategy.documentoEvaluacion('uid-ana', evaluacion).datos,
      )..remove('ninoUuid');
      final lectorIncompleto = _LectorFalso(
        uid: 'uid-ana',
        colecciones: <String, List<DocumentoHistorialRemoto>>{
          'promotores/uid-ana/ninos': [
            DocumentoHistorialRemoto(
              id: 'nino-remoto',
              datos: FirestoreStrategy.documentoNino('uid-ana', nino).datos,
            ),
          ],
          'promotores/uid-ana/evaluaciones': [
            DocumentoHistorialRemoto(id: 'eval-1', datos: documentoSinNino),
          ],
        },
      );
      final servicioIncompleto = RecuperacionHistorialService(
        repo: repo,
        lector: lectorIncompleto,
      );
      final resultadoIncompleto = await servicioIncompleto.recuperar(
        autorUid: 'uid-ana',
      );
      expect(resultadoIncompleto.exito, isTrue);
      expect(resultadoIncompleto.requierenRevision, isNotEmpty);
      expect(await repo.listarNinos(), hasLength(1));
      expect(await repo.historial(), isEmpty);
    },
  );
}
