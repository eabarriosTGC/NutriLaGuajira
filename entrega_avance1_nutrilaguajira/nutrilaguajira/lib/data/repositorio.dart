import 'package:sqflite/sqflite.dart';

import 'db_nutrilaguajira.dart';
import 'models/alerta_pendiente.dart';
import 'models/curva_referencia.dart';
import 'models/evaluacion.dart';
import 'models/evaluacion_reporte.dart';
import 'models/nino.dart';
import 'models/referencia_edad.dart';
import 'models/referencia_who.dart';
import 'models/resumen_zona.dart';
import '../services/uuid_local.dart';

/// Consultas de la app sobre SQLite. Toda la persistencia pasa por aqui.
class Repositorio {
  Repositorio({DbNutriLaGuajira? db}) : _db = db ?? DbNutriLaGuajira.instance;

  final DbNutriLaGuajira _db;

  Future<Database> get _base async => _db.bd;

  // ---------------------------------------------------------------- usuarios
  Future<Usuario?> autenticar(String usuario, String clave) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaUsuarios,
      where: 'usuario = ? AND clave = ?',
      whereArgs: [usuario.trim().toLowerCase(), clave],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return Usuario.fromMap(filas.first);
  }

  // ------------------------------------------------------------------- ninos
  Future<List<Nino>> listarNinos() async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      orderBy: 'apellidos COLLATE NOCASE ASC, nombres COLLATE NOCASE ASC',
    );
    return filas.map(Nino.fromMap).toList();
  }

  Future<Nino?> ninoPorId(int id) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return Nino.fromMap(filas.first);
  }

  Future<int> insertarNino(Nino nino) async {
    final base = await _base;
    final datos = <String, Object?>{
      ...nino.toMap(),
      'uuid': nino.uuid ?? generarUuidLocal('nino'),
      // Todo registro nuevo nace pendiente de subir a Firestore.
      'sincronizado': 0,
      'updated_at': DateTime.now().toIso8601String(),
    }..remove('id');
    return base.insert(DbNutriLaGuajira.tablaNinos, datos);
  }

  Future<int> actualizarNino(Nino nino) async {
    final base = await _base;
    final datos = <String, Object?>{
      ...nino.toMap(),
      'sincronizado': 0,
      'updated_at': DateTime.now().toIso8601String(),
    }..remove('id');
    return base.update(
      DbNutriLaGuajira.tablaNinos,
      datos,
      where: 'id = ?',
      whereArgs: [nino.id],
    );
  }

  /// true si ya existe un infante con ese documento (documento es UNIQUE).
  Future<bool> documentoRegistrado(String documento, {int? excluirId}) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      columns: ['id'],
      where: excluirId == null ? 'documento = ?' : 'documento = ? AND id <> ?',
      whereArgs: excluirId == null
          ? [documento.trim()]
          : [documento.trim(), excluirId],
      limit: 1,
    );
    return filas.isNotEmpty;
  }

  // ------------------------------------------------------------ evaluaciones
  /// Historial completo, mas reciente primero. Incluye nombre y comunidad.
  Future<List<Evaluacion>> historial({int? ninoId}) async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT e.*,
             n.nombres || ' ' || n.apellidos AS nino_nombre,
             n.comunidad AS comunidad
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      ${ninoId == null ? '' : 'WHERE e.nino_id = ?'}
      ORDER BY e.fecha DESC
    ''', ninoId == null ? null : [ninoId]);
    return filas.map(Evaluacion.fromMap).toList();
  }

  Future<Evaluacion?> evaluacionPorId(int id) async {
    final base = await _base;
    final filas = await base.rawQuery(
      '''
      SELECT e.*,
             n.nombres || ' ' || n.apellidos AS nino_nombre,
             n.comunidad AS comunidad
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      WHERE e.id = ?
      LIMIT 1
    ''',
      [id],
    );
    if (filas.isEmpty) return null;
    return Evaluacion.fromMap(filas.first);
  }

  Future<int> insertarEvaluacion(Evaluacion evaluacion) async {
    final base = await _base;
    final datos = <String, Object?>{
      ...evaluacion.toMap(),
      'uuid': evaluacion.uuid ?? generarUuidLocal('eval'),
      // La evaluación se guarda primero en SQLite y queda pendiente de subir;
      // el motor de Z-score y el semáforo ya se calcularon localmente.
      'sincronizado': 0,
      'updated_at': DateTime.now().toIso8601String(),
    }..remove('id');
    return base.insert(DbNutriLaGuajira.tablaEvaluaciones, datos);
  }

  // ---------------------------------------------------------- sincronización
  /// Infantes con cambios locales aún no confirmados en Firestore.
  Future<List<Nino>> ninosPendientes() async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      where: 'sincronizado = 0',
      orderBy: 'id ASC',
    );
    return filas.map(Nino.fromMap).toList();
  }

  /// Evaluaciones pendientes, con el nombre/comunidad y el `uuid` del infante
  /// (necesarios para escribir el documento remoto y la alerta crítica).
  Future<List<Evaluacion>> evaluacionesPendientes() async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT e.*,
             n.nombres || ' ' || n.apellidos AS nino_nombre,
             n.comunidad AS comunidad,
             n.uuid AS nino_uuid
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      WHERE e.sincronizado = 0
      ORDER BY e.fecha ASC, e.id ASC
    ''');
    return filas.map(Evaluacion.fromMap).toList();
  }

  /// Total de registros pendientes (infantes + evaluaciones) para el indicador
  /// de la pantalla principal.
  Future<int> contarPendientes() async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT
        (SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaNinos}
          WHERE sincronizado = 0) +
        (SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones}
          WHERE sincronizado = 0) AS total
    ''');
    return (filas.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Marca como sincronizados solo los registros que Firestore confirmó.
  Future<void> marcarSincronizados({
    Iterable<int> ninos = const <int>[],
    Iterable<int> evaluaciones = const <int>[],
    DateTime? momento,
  }) async {
    final base = await _base;
    final marca = (momento ?? DateTime.now()).toIso8601String();
    final idsNinos = ninos.whereType<int>().toList();
    final idsEvaluaciones = evaluaciones.whereType<int>().toList();

    // SQLite limita el número de variables de una sentencia; se actualiza por
    // bloques para soportar sincronizaciones grandes.
    for (final bloque in _bloques(idsNinos)) {
      await base.update(
        DbNutriLaGuajira.tablaNinos,
        <String, Object?>{'sincronizado': 1, 'updated_at': marca},
        where: 'id IN (${List.filled(bloque.length, '?').join(',')})',
        whereArgs: bloque,
      );
    }
    for (final bloque in _bloques(idsEvaluaciones)) {
      await base.update(
        DbNutriLaGuajira.tablaEvaluaciones,
        <String, Object?>{'sincronizado': 1, 'updated_at': marca},
        where: 'id IN (${List.filled(bloque.length, '?').join(',')})',
        whereArgs: bloque,
      );
    }
  }

  static Iterable<List<int>> _bloques(List<int> ids, {int tamano = 400}) sync* {
    for (var inicio = 0; inicio < ids.length; inicio += tamano) {
      final fin = inicio + tamano < ids.length ? inicio + tamano : ids.length;
      yield ids.sublist(inicio, fin);
    }
  }

  // ------------------------------------------------------- indicadores (UI)
  /// Fecha del tamizaje más reciente (`null` si todavía no hay evaluaciones).
  //
  // Una sola fila agregada; la resuelve idx_eval_fecha sin ordenar en memoria.
  Future<DateTime?> ultimaEvaluacionFecha() async {
    final base = await _base;
    final filas = await base.rawQuery(
      'SELECT MAX(fecha) AS ultima FROM ${DbNutriLaGuajira.tablaEvaluaciones}',
    );
    final ultima = filas.first['ultima'] as String?;
    return ultima == null ? null : DateTime.tryParse(ultima);
  }

  /// Tamizajes registrados desde [desde] (para "tamizajes esta semana").
  //
  // El rango lo resuelve idx_eval_fecha (fecha DESC).
  Future<int> contarEvaluacionesDesde(DateTime desde) async {
    final base = await _base;
    final total = await base.rawQuery(
      'SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones} '
      'WHERE fecha >= ?',
      [desde.toIso8601String()],
    );
    return Sqflite.firstIntValue(total) ?? 0;
  }

  /// Evaluaciones con semáforo ROJO (casos detectados en el dispositivo).
  //
  // Sin índice dedicado en `color`: es un COUNT(*) con filtro sobre una tabla
  // local acotada, suficiente para gama baja (SC.3).
  Future<int> contarCasosRojos() async {
    final base = await _base;
    final total = await base.rawQuery(
      'SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones} '
      'WHERE color = ?',
      ['rojo'],
    );
    return Sqflite.firstIntValue(total) ?? 0;
  }

  // ---------------------------------------------------------------- reportes
  /// Comunidades/rancherías distintas registradas (para el filtro del reporte).
  Future<List<String>> comunidades() async {
    final base = await _base;
    final filas = await base.rawQuery(
      'SELECT DISTINCT comunidad FROM ${DbNutriLaGuajira.tablaNinos} '
      'ORDER BY comunidad COLLATE NOCASE ASC',
    );
    return filas
        .map((fila) => fila['comunidad'] as String)
        .where((comunidad) => comunidad.trim().isNotEmpty)
        .toList();
  }

  /// Evaluaciones aplanadas con los datos del infante (join), para CSV/PDF y
  /// la vista consolidada. Orden: más recientes primero.
  Future<List<EvaluacionReporte>> evaluacionesParaReporte() async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT e.id              AS id_evaluacion,
             e.nino_id         AS id_infante,
             e.fecha           AS fecha_evaluacion,
             e.peso_kg         AS peso_kg,
             e.talla_cm        AS talla_cm,
             e.muac_cm         AS muac_cm,
             e.edema           AS edema,
             e.z_peso_talla    AS z_peso_talla,
             e.z_talla_edad    AS z_talla_edad,
             e.z_peso_edad     AS z_peso_edad,
             e.clasificacion   AS clasificacion,
             e.color           AS color,
             e.lat             AS lat,
             e.lng             AS lng,
             n.nombres         AS nombres,
             n.apellidos       AS apellidos,
             n.fecha_nacimiento AS fecha_nacimiento,
             n.sexo            AS sexo,
             n.comunidad       AS rancheria
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      ORDER BY e.fecha DESC, e.id DESC
    ''');
    return filas.map(EvaluacionReporte.fromMap).toList();
  }

  Future<int> contarNinos() async {
    final base = await _base;
    return Sqflite.firstIntValue(
          await base.rawQuery(
            'SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaNinos}',
          ),
        ) ??
        0;
  }

  // -------------------------------------------------------- zonas en riesgo
  /// Consolidado por ranchería, ordenado por criticidad (rojos DESC).
  ///
  /// [desde] es opcional; si se indica, solo cuenta evaluaciones desde esa
  /// fecha. Para el último caso ROJO se devuelven sus coordenadas exactas (no
  /// un promedio), que pueden ser null si ese tamizaje no capturó GPS.
  Future<List<ResumenZona>> resumenPorRancheria({DateTime? desde}) async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT n.comunidad AS rancheria,
             SUM(CASE WHEN e.clasificacion = 'ROJO' THEN 1 ELSE 0 END) AS rojos,
             SUM(CASE WHEN e.clasificacion = 'AMARILLO' THEN 1 ELSE 0 END)
               AS amarillos,
             SUM(CASE WHEN e.clasificacion = 'VERDE' THEN 1 ELSE 0 END)
               AS verdes,
             COUNT(*) AS total,
             MAX(e.fecha) AS ultima,
             (SELECT e2.lat
                FROM ${DbNutriLaGuajira.tablaEvaluaciones} e2
                JOIN ${DbNutriLaGuajira.tablaNinos} n2 ON n2.id = e2.nino_id
               WHERE n2.comunidad = n.comunidad
                 AND e2.clasificacion = 'ROJO'
               ORDER BY e2.fecha DESC, e2.id DESC
               LIMIT 1) AS lat_critico,
             (SELECT e2.lng
                FROM ${DbNutriLaGuajira.tablaEvaluaciones} e2
                JOIN ${DbNutriLaGuajira.tablaNinos} n2 ON n2.id = e2.nino_id
               WHERE n2.comunidad = n.comunidad
                 AND e2.clasificacion = 'ROJO'
               ORDER BY e2.fecha DESC, e2.id DESC
               LIMIT 1) AS lng_critico
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      ${desde == null ? '' : 'WHERE e.fecha >= ?'}
      GROUP BY n.comunidad
      ORDER BY rojos DESC, amarillos DESC, total DESC
    ''', desde == null ? null : [desde.toIso8601String()]);
    return filas.map(ResumenZona.fromMap).toList();
  }

  // ----------------------------------------------------------------- alertas
  Future<int> insertarAlerta(AlertaPendiente alerta) async {
    final base = await _base;
    return base.insert(DbNutriLaGuajira.tablaAlertas, alerta.toMap());
  }

  /// Alertas ordenadas por fecha de creación descendente, con el nombre del
  /// infante y su ranchería (JOIN), igual que hace `historial()` con las
  /// evaluaciones.
  Future<List<AlertaPendiente>> listarAlertas({EstadoAlerta? estado}) async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT a.*,
             n.nombres || ' ' || n.apellidos AS nombre_infante,
             n.comunidad AS rancheria
      FROM ${DbNutriLaGuajira.tablaAlertas} a
      LEFT JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = a.id_infante
      ${estado == null ? '' : 'WHERE a.estado = ?'}
      ORDER BY a.fecha_creacion DESC, a.id DESC
    ''', estado == null ? null : [estado.clave]);
    return filas.map(AlertaPendiente.fromMap).toList();
  }

  Future<int> actualizarEstadoAlerta(
    int id,
    EstadoAlerta estado, {
    String? fechaEnvio,
  }) async {
    final base = await _base;
    return base.update(
      DbNutriLaGuajira.tablaAlertas,
      <String, Object?>{'estado': estado.clave, 'fecha_envio': ?fechaEnvio},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Alertas SMS de un infante, para el timeline de la ficha del niño.
  ///
  /// Una sola sentencia con JOIN (sin N+1); el filtro por infante recorre la
  /// tabla local de alertas, que es pequeña, y ordena por idx_alerta_fecha.
  Future<List<AlertaPendiente>> alertasPorInfante(int idInfante) async {
    final base = await _base;
    final filas = await base.rawQuery(
      '''
      SELECT a.*,
             n.nombres || ' ' || n.apellidos AS nombre_infante,
             n.comunidad AS rancheria
      FROM ${DbNutriLaGuajira.tablaAlertas} a
      LEFT JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = a.id_infante
      WHERE a.id_infante = ?
      ORDER BY a.fecha_creacion DESC, a.id DESC
    ''',
      [idInfante],
    );
    return filas.map(AlertaPendiente.fromMap).toList();
  }

  // ------------------------------------------------------------- referencias
  Future<List<ReferenciaWho>> referencias() async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaReferencias,
      orderBy: 'sexo ASC, talla_cm ASC',
    );
    return filas.map(ReferenciaWho.fromMap).toList();
  }

  /// Tabla de referencia por edad (LMS) para Talla/Edad y Peso/Edad.
  Future<List<ReferenciaEdad>> referenciasEdad() async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaReferenciasEdad,
      orderBy: 'indice ASC, sexo ASC, edad_meses ASC',
    );
    return filas.map(ReferenciaEdad.fromMap).toList();
  }

  /// Curvas oficiales P3/P50/P97 de [indice] (`talla_edad`|`peso_edad`) para
  /// [sexo], ordenadas por edad para dibujar el gráfico de evolución.
  ///
  /// Una sola sentencia, con solo las columnas necesarias; la resuelve
  /// idx_curva_lookup (indice, sexo, edad_meses), sin ordenar en memoria.
  Future<List<CurvaReferencia>> curvasReferencia({
    required String indice,
    required String sexo,
  }) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaCurvasReferencia,
      columns: ['indice', 'sexo', 'edad_meses', 'p3', 'p50', 'p97'],
      where: 'indice = ? AND sexo = ?',
      whereArgs: [indice, sexo.toUpperCase()],
      orderBy: 'edad_meses ASC',
    );
    return filas.map(CurvaReferencia.fromMap).toList();
  }
}
