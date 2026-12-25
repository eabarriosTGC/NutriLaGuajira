import '../services/conciliacion.dart';
import '../services/perfil_firmado.dart';

import 'package:crypto/crypto.dart' show sha256;

import '../services/supervision.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart'
    show AesGcm, SecretBox, SecretKey;

import '../services/ruta_alerta.dart';

import 'package:sqflite/sqflite.dart';

import 'db_nutrilaguajira.dart';
import 'models/alerta_pendiente.dart';
import 'models/curva_referencia.dart';
import 'models/evaluacion.dart';
import 'models/evaluacion_reporte.dart';
import 'models/nino.dart';
import 'models/referencia_edad.dart';
import 'models/referencia_who.dart';
import 'models/remision.dart';
import 'models/resumen_zona.dart';
import '../services/uuid_local.dart';

part 'seguimiento.dart';
part 'gestion.dart';
part 'paquete.dart';
part 'respaldo_agenda.dart';

/// Resultado de importar una página del historial remoto.
///
/// [conflictos] contiene registros que ya existían con cambios locales
/// pendientes y se conservaron. [requierenRevision] contiene documentos que no
/// se pudieron vincular con certeza (UUID faltante, niño ausente, autoría
/// distinta o violación de una restricción local).
class ResultadoImportacionHistorial {
  int insertados = 0;
  int actualizados = 0;
  final List<String> conflictos = <String>[];
  final List<String> requierenRevision = <String>[];

  void sumar(ResultadoImportacionHistorial otro) {
    insertados += otro.insertados;
    actualizados += otro.actualizados;
    conflictos.addAll(otro.conflictos);
    requierenRevision.addAll(otro.requierenRevision);
  }
}

/// Consultas de la app sobre SQLite. Toda la persistencia pasa por aqui.
///
/// [establecerAutor] fija la identidad de la sesión activa (UID de Firebase o
/// `local:<usuario>`). Las lecturas de la interfaz se filtran de forma estricta
/// por esa identidad: un teléfono compartido no muestra los registros de otra
/// cuenta ni los heredados sin autor (`autor_uid IS NULL`).
/// Los registros heredados se conservan en SQLite y solo se informan como
/// conteo agregado; nunca se atribuyen ni se eliminan.
class Repositorio {
  Repositorio({DbNutriLaGuajira? db, String? autorActual})
    : _db = db ?? DbNutriLaGuajira.instance,
      _autorActual = autorActual; // ignore: prefer_initializing_formals

  final DbNutriLaGuajira _db;

  String? _autorActual;

  /// Identidad activa usada para filtrar las lecturas de la interfaz.
  String? get autorActual => _autorActual;

  /// Cambia la identidad activa (login/logout).
  void establecerAutor(String? autorUid) {
    final limpio = autorUid?.trim();
    _autorActual = (limpio == null || limpio.isEmpty) ? null : limpio;
  }

  String? get _autorVisible => _autorActual;

  /// Filtro estricto de visibilidad. Sin identidad activa no se filtra (solo
  /// ocurre en pruebas o tareas administrativas locales); con identidad, los
  /// registros heredados quedan fuera de toda consulta nominal.
  String _filtroVisible(String columna) =>
      _autorVisible == null ? '' : '$columna = ?';

  List<Object?> get _argsVisible =>
      _autorVisible == null ? const <Object?>[] : <Object?>[_autorVisible!];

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
    final filtro = _filtroVisible('autor_uid');
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      where: filtro.isEmpty ? null : filtro,
      whereArgs: filtro.isEmpty ? null : _argsVisible,
      orderBy: 'apellidos COLLATE NOCASE ASC, nombres COLLATE NOCASE ASC',
    );
    return filas.map(Nino.fromMap).toList();
  }

  Future<Nino?> ninoPorId(int id) async {
    final base = await _base;
    final filtro = _filtroVisible('autor_uid');
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      where: filtro.isEmpty ? 'id = ?' : 'id = ? AND $filtro',
      whereArgs: filtro.isEmpty ? [id] : <Object?>[id, ..._argsVisible],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return Nino.fromMap(filas.first);
  }

  Future<int> insertarNino(Nino nino) async {
    final base = await _base;
    final autor = nino.autorUid ?? _autorActual;
    if (autor == null) {
      throw StateError(
        'No hay una identidad de sesión verificable para guardar la ficha.',
      );
    }
    if (_autorActual != null && autor != _autorActual) {
      throw StateError('La ficha no pertenece a la cuenta activa.');
    }
    final datos = <String, Object?>{
      ...nino.toMap(),
      'uuid': nino.uuid ?? generarUuidLocal('nino'),
      // Todo registro nuevo nace pendiente de subir a Firestore.
      'sincronizado': 0,
      'updated_at': DateTime.now().toIso8601String(),
      // La autoría se fija en el momento de la captura y no cambia después.
      'autor_uid': autor,
      'origen': nino.origen ?? 'nutrilaguajira-movil',
    }..remove('id');
    return base.insert(DbNutriLaGuajira.tablaNinos, datos);
  }

  Future<int> actualizarNino(Nino nino) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      columns: ['autor_uid'],
      where: 'id = ?',
      whereArgs: [nino.id],
      limit: 1,
    );
    if (filas.isEmpty) {
      throw StateError('La ficha que se intenta editar no existe.');
    }
    final autorExistente = filas.first['autor_uid'] as String?;
    if (autorExistente == null) {
      throw StateError(
        'Ficha heredada sin autor verificable: no se puede editar como una '
        'captura de la cuenta activa.',
      );
    }
    if (_autorActual != null && autorExistente != _autorActual) {
      throw StateError('La ficha no pertenece a la cuenta activa.');
    }
    if (nino.autorUid != null && nino.autorUid != autorExistente) {
      throw StateError('No se puede cambiar la autoría de una ficha.');
    }
    final datos = <String, Object?>{
      ...nino.toMap(),
      'sincronizado': 0,
      'updated_at': DateTime.now().toIso8601String(),
      // La edición conserva la autoría original.
      'autor_uid': autorExistente,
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
    final condiciones = <String>[];
    final argumentos = <Object?>[];
    if (ninoId != null) {
      condiciones.add('e.nino_id = ?');
      argumentos.add(ninoId);
    }
    if (_autorVisible != null) {
      condiciones.add('e.autor_uid = ?');
      argumentos.add(_autorVisible);
    }
    final filas = await base.rawQuery('''
      SELECT e.*,
             n.nombres || ' ' || n.apellidos AS nino_nombre,
             n.comunidad AS comunidad
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      ${condiciones.isEmpty ? '' : 'WHERE ${condiciones.join(' AND ')}'}
      ORDER BY e.fecha DESC
    ''', argumentos.isEmpty ? null : argumentos);
    return filas.map(Evaluacion.fromMap).toList();
  }

  Future<Evaluacion?> evaluacionPorId(int id) async {
    final base = await _base;
    final filtro = _autorVisible == null ? '' : 'AND e.autor_uid = ?';
    final filas = await base.rawQuery(
      '''
      SELECT e.*,
             n.nombres || ' ' || n.apellidos AS nino_nombre,
             n.comunidad AS comunidad
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      WHERE e.id = ? $filtro
      LIMIT 1
    ''',
      <Object?>[id, ..._argsVisible],
    );
    if (filas.isEmpty) return null;
    return Evaluacion.fromMap(filas.first);
  }

  Future<int> insertarEvaluacion(
    Evaluacion evaluacion, {
    String? borrador,
  }) async {
    final base = await _base;
    // La evaluación hereda la autoría del infante, nunca la de la cuenta que
    // esté activa en ese instante. Así la relación niño–evaluación (y su
    // alerta) no puede quedar atribuida a dos personas distintas.
    final filasNino = await base.query(
      DbNutriLaGuajira.tablaNinos,
      columns: ['autor_uid'],
      where: 'id = ?',
      whereArgs: [evaluacion.ninoId],
      limit: 1,
    );
    if (filasNino.isEmpty) {
      throw StateError('El infante de la evaluación no existe.');
    }
    final autorNino = filasNino.first['autor_uid'] as String?;
    if (autorNino == null) {
      throw StateError(
        'Ficha heredada sin autor verificable: no se puede crear una '
        'evaluación nueva sobre ella.',
      );
    }
    if (evaluacion.autorUid != null && evaluacion.autorUid != autorNino) {
      throw StateError(
        'La evaluación no puede atribuirse a una cuenta distinta de su ficha.',
      );
    }
    if (_autorActual != null && autorNino != _autorActual) {
      throw StateError('La ficha no pertenece a la cuenta activa.');
    }
    final datos = <String, Object?>{
      ...evaluacion.toMap(),
      'uuid': evaluacion.uuid ?? generarUuidLocal('eval'),
      // La evaluación se guarda primero en SQLite y queda pendiente de subir;
      // el motor de Z-score y el semáforo ya se calcularon localmente.
      'sincronizado': 0,
      'updated_at': DateTime.now().toIso8601String(),
      'autor_uid': autorNino,
      'origen': evaluacion.origen ?? 'nutrilaguajira-movil',
    }..remove('id');
    if (borrador == null) {
      return base.insert(DbNutriLaGuajira.tablaEvaluaciones, datos);
    }
    return base.transaction((tx) async {
      if (_autorActual != autorNino) throw StateError('Sesión modificada');
      final id = await tx.insert(DbNutriLaGuajira.tablaEvaluaciones, datos);
      await tx.update(
        'gestiones',
        {'evaluacion': id, 'fuera_tabla': 0},
        where: 'autor=? AND nino=? AND borrador=? AND evaluacion IS NULL',
        whereArgs: [autorNino, evaluacion.ninoId, borrador],
      );
      return id;
    });
  }

  // ------------------------------------------------- recuperación de historial
  /// Busca una ficha por UUID estable, sin filtrar por la sesión activa.
  ///
  /// Lo usa la recuperación para distinguir una ficha heredada o de otra
  /// cuenta antes de intentar escribir. No exponerlo a la interfaz ordinaria.
  Future<Nino?> ninoPorUuid(String uuid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      where: 'uuid = ?',
      whereArgs: [uuid],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return Nino.fromMap(filas.first);
  }

  /// Busca una evaluación por UUID estable, sin filtrar por la sesión activa.
  Future<Evaluacion?> evaluacionPorUuid(String uuid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaEvaluaciones,
      where: 'uuid = ?',
      whereArgs: [uuid],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return Evaluacion.fromMap(filas.first);
  }

  /// Importa una página de fichas remotas en una única transacción.
  ///
  /// - Identifica por UUID estable (nunca por `idLocal` del origen).
  /// - Inserta con el id autoincremental de esta instalación y `sincronizado=1`.
  /// - Conserva una ficha local con cambios pendientes y la reporta.
  /// - No toca fichas locales ausentes ni las heredadas.
  Future<ResultadoImportacionHistorial> importarNinosRecuperados({
    required String autorUid,
    required List<Nino> ninos,
  }) async {
    final base = await _base;
    final resultado = ResultadoImportacionHistorial();
    await base.transaction((txn) async {
      for (final nino in ninos) {
        final uuid = nino.uuid?.trim();
        if (uuid == null || uuid.isEmpty) {
          resultado.requierenRevision.add(
            'Ficha remota sin UUID estable: ${nino.documento}',
          );
          continue;
        }
        final filas = await txn.query(
          DbNutriLaGuajira.tablaNinos,
          where: 'uuid = ?',
          whereArgs: [uuid],
          limit: 1,
        );
        final datos = <String, Object?>{
          ...nino.toMap(),
          'uuid': uuid,
          'sincronizado': 1,
          'autor_uid': autorUid,
          'origen': nino.origen ?? 'firestore',
          'updated_at': (nino.updatedAt ?? DateTime.now()).toIso8601String(),
        }..remove('id');

        if (filas.isEmpty) {
          try {
            await txn.insert(DbNutriLaGuajira.tablaNinos, datos);
            resultado.insertados++;
          } catch (error) {
            resultado.requierenRevision.add(
              'Ficha $uuid no se pudo insertar: $error',
            );
          }
          continue;
        }

        final existente = filas.first;
        final autorExistente = existente['autor_uid'] as String?;
        final sincronizado =
            ((existente['sincronizado'] as num?)?.toInt() ?? 0) == 1;
        if (autorExistente != autorUid) {
          resultado.requierenRevision.add(
            'Ficha $uuid ya existe con otra autoría o sin autor',
          );
          continue;
        }
        if (!sincronizado) {
          resultado.conflictos.add(
            'Ficha $uuid conserva un cambio local pendiente',
          );
          continue;
        }
        try {
          await txn.update(
            DbNutriLaGuajira.tablaNinos,
            datos,
            where: 'id = ?',
            whereArgs: [existente['id']],
          );
          resultado.actualizados++;
        } catch (error) {
          resultado.requierenRevision.add(
            'Ficha $uuid no se pudo actualizar: $error',
          );
        }
      }
    });
    return resultado;
  }

  /// Importa una página de evaluaciones remotas resolviendo la relación por
  /// `ninoUuid` y el id local de esta instalación.
  ///
  /// Una evaluación sin niño local verificable se conserva fuera de SQLite y
  /// se reporta en [ResultadoImportacionHistorial.requierenRevision].
  Future<ResultadoImportacionHistorial> importarEvaluacionesRecuperadas({
    required String autorUid,
    required List<Evaluacion> evaluaciones,
  }) async {
    final base = await _base;
    final resultado = ResultadoImportacionHistorial();
    await base.transaction((txn) async {
      for (final evaluacion in evaluaciones) {
        final uuid = evaluacion.uuid?.trim();
        final ninoUuid = evaluacion.ninoUuid?.trim();
        if (uuid == null || uuid.isEmpty) {
          resultado.requierenRevision.add('Evaluación remota sin UUID');
          continue;
        }
        if (ninoUuid == null || ninoUuid.isEmpty) {
          resultado.requierenRevision.add(
            'Evaluación $uuid sin ninoUuid: no se puede vincular',
          );
          continue;
        }
        final filasNino = await txn.query(
          DbNutriLaGuajira.tablaNinos,
          columns: ['id', 'autor_uid'],
          where: 'uuid = ?',
          whereArgs: [ninoUuid],
          limit: 1,
        );
        if (filasNino.isEmpty) {
          resultado.requierenRevision.add(
            'Evaluación $uuid: falta la ficha $ninoUuid',
          );
          continue;
        }
        final nino = filasNino.first;
        if ((nino['autor_uid'] as String?) != autorUid) {
          resultado.requierenRevision.add(
            'Evaluación $uuid: la ficha $ninoUuid no es de esta cuenta',
          );
          continue;
        }
        final ninoId = nino['id'] as int;
        final datos = <String, Object?>{
          ...evaluacion.toMap(),
          'nino_id': ninoId,
          'uuid': uuid,
          'sincronizado': 1,
          'autor_uid': autorUid,
          'origen': evaluacion.origen ?? 'firestore',
          'updated_at': (evaluacion.updatedAt ?? DateTime.now())
              .toIso8601String(),
        }..remove('id');

        final filas = await txn.query(
          DbNutriLaGuajira.tablaEvaluaciones,
          where: 'uuid = ?',
          whereArgs: [uuid],
          limit: 1,
        );
        if (filas.isEmpty) {
          try {
            await txn.insert(DbNutriLaGuajira.tablaEvaluaciones, datos);
            resultado.insertados++;
          } catch (error) {
            resultado.requierenRevision.add(
              'Evaluación $uuid no se pudo insertar: $error',
            );
          }
          continue;
        }

        final existente = filas.first;
        final autorExistente = existente['autor_uid'] as String?;
        final sincronizado =
            ((existente['sincronizado'] as num?)?.toInt() ?? 0) == 1;
        if (autorExistente != autorUid) {
          resultado.requierenRevision.add(
            'Evaluación $uuid ya existe con otra autoría o sin autor',
          );
          continue;
        }
        if (!sincronizado) {
          resultado.conflictos.add(
            'Evaluación $uuid conserva un cambio local pendiente',
          );
          continue;
        }
        try {
          await txn.update(
            DbNutriLaGuajira.tablaEvaluaciones,
            datos,
            where: 'id = ?',
            whereArgs: [existente['id']],
          );
          resultado.actualizados++;
        } catch (error) {
          resultado.requierenRevision.add(
            'Evaluación $uuid no se pudo actualizar: $error',
          );
        }
      }
    });
    return resultado;
  }

  // ---------------------------------------------------------- sincronización
  /// Infantes de [autorUid] con cambios locales aún no confirmados en Firestore.
  ///
  /// La selección es **estricta**: no incluye registros de otra cuenta ni los
  /// antiguos sin autor (`autor_uid IS NULL`).
  Future<List<Nino>> ninosPendientes({required String autorUid}) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaNinos,
      where: 'sincronizado = 0 AND autor_uid = ?',
      whereArgs: [autorUid],
      orderBy: 'id ASC',
    );
    return filas.map(Nino.fromMap).toList();
  }

  /// Evaluaciones de [autorUid] pendientes, con el nombre/comunidad y el
  /// `uuid` del infante (necesarios para escribir el documento remoto y la
  /// alerta crítica). Exige que la evaluación y su infante compartan autor.
  ///
  /// [uuid] limita la consulta a una sola evaluación: es la variante dirigida
  /// que `RemisionService` usa para coordinarla antes de publicar la remisión.
  Future<List<Evaluacion>> evaluacionesPendientes({
    required String autorUid,
    String? uuid,
  }) async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT e.*,
             n.nombres || ' ' || n.apellidos AS nino_nombre,
             n.comunidad AS comunidad,
             n.uuid AS nino_uuid
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      WHERE e.sincronizado = 0
        AND e.autor_uid = ?
        AND n.autor_uid = ?
        ${uuid == null ? '' : 'AND e.uuid = ?'}
      ORDER BY e.fecha ASC, e.id ASC
    ''', uuid == null ? [autorUid, autorUid] : [autorUid, autorUid, uuid]);
    return filas.map(Evaluacion.fromMap).toList();
  }

  /// Total de registros pendientes (infantes + evaluaciones) de la cuenta.
  ///
  /// Si no se indica [autorUid] se usa la identidad activa; sin identidad el
  /// contador es 0 (no se adjudica nada a la primera sesión que entre).
  Future<int> contarPendientes({String? autorUid}) async {
    final autor = autorUid ?? _autorVisible;
    if (autor == null) return 0;
    final base = await _base;
    final filas = await base.rawQuery(
      '''
      SELECT
        (SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaNinos}
          WHERE sincronizado = 0 AND autor_uid = ?) +
        (SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
          INNER JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
          WHERE e.sincronizado = 0 AND e.autor_uid = ? AND n.autor_uid = ?) +
        (SELECT COUNT(*) FROM seguimientos s JOIN ninos n ON n.id=s.nino_id
          WHERE s.sincronizado=0 AND s.autor_uid=? AND n.autor_uid=s.autor_uid)
        AS total
    ''',
      [autor, autor, autor, autor],
    );
    return (filas.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Pendientes antiguos sin autor verificable. Se conservan y se muestran
  /// aparte, pero no se envían automáticamente.
  Future<int> contarPendientesSinAutor() async {
    final base = await _base;
    final filas = await base.rawQuery('''
      SELECT
        (SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaNinos}
          WHERE sincronizado = 0 AND autor_uid IS NULL) +
        (SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones}
          WHERE sincronizado = 0 AND autor_uid IS NULL) AS total
    ''');
    return (filas.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Fichas heredadas que esperan revisión: infantes con `autor_uid = NULL`.
  ///
  /// Es el único dato de los registros heredados que ve una cuenta ordinaria.
  /// No se atribuyen, no se eliminan y no entran en la subida automática.
  Future<int> contarFichasHeredadas() async {
    final base = await _base;
    final filas = await base.rawQuery(
      'SELECT COUNT(*) AS total FROM ${DbNutriLaGuajira.tablaNinos} '
      'WHERE autor_uid IS NULL',
    );
    return (filas.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Marca como sincronizados solo los registros que Firestore confirmó.
  ///
  /// El filtro por [autorUid] es deliberado: si la sesión cambió mientras la
  /// subida estaba en curso, una confirmación tardía solo puede tocar los
  /// registros de la cuenta que la inició.
  Future<void> marcarSincronizados({
    required String autorUid,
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
        where:
            'id IN (${List.filled(bloque.length, '?').join(',')}) '
            'AND autor_uid = ?',
        whereArgs: <Object?>[...bloque, autorUid],
      );
    }
    for (final bloque in _bloques(idsEvaluaciones)) {
      await base.update(
        DbNutriLaGuajira.tablaEvaluaciones,
        <String, Object?>{'sincronizado': 1, 'updated_at': marca},
        where:
            'id IN (${List.filled(bloque.length, '?').join(',')}) '
            'AND autor_uid = ?',
        whereArgs: <Object?>[...bloque, autorUid],
      );
    }
  }

  /// Guarda la última operación de [autorUid] con escrituras confirmadas por
  /// Firestore. Es la única fuente de la etiqueta "Última subida confirmada".
  Future<void> registrarSubidaConfirmada({
    required String autorUid,
    required DateTime momento,
  }) async {
    final base = await _base;
    final iso = momento.toIso8601String();
    await base.insert(DbNutriLaGuajira.tablaEstadoSync, <String, Object?>{
      'autor_uid': autorUid,
      'ultima_subida_confirmada': iso,
      'updated_at': iso,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Última subida confirmada de [autorUid] (`null` si nunca la hubo).
  ///
  /// No hay respaldo global: un valor antiguo sin dueño verificable no puede
  /// mostrarse como si perteneciera a la cuenta activa.
  Future<DateTime?> ultimaSubidaConfirmada(String autorUid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaEstadoSync,
      columns: ['ultima_subida_confirmada'],
      where: 'autor_uid = ?',
      whereArgs: [autorUid],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    final valor = filas.first['ultima_subida_confirmada'] as String?;
    return valor == null ? null : DateTime.tryParse(valor);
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
    final filtro = _filtroVisible('autor_uid');
    final filas = await base.rawQuery(
      'SELECT MAX(fecha) AS ultima FROM ${DbNutriLaGuajira.tablaEvaluaciones}'
      '${filtro.isEmpty ? '' : ' WHERE $filtro'}',
      filtro.isEmpty ? null : _argsVisible,
    );
    final ultima = filas.first['ultima'] as String?;
    return ultima == null ? null : DateTime.tryParse(ultima);
  }

  /// Tamizajes registrados desde [desde] (para "tamizajes esta semana").
  //
  // El rango lo resuelve idx_eval_fecha (fecha DESC).
  Future<int> contarEvaluacionesDesde(DateTime desde) async {
    final base = await _base;
    final filtro = _filtroVisible('autor_uid');
    final total = await base.rawQuery(
      'SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones} '
      'WHERE fecha >= ?${filtro.isEmpty ? '' : ' AND $filtro'}',
      <Object?>[desde.toIso8601String(), ..._argsVisible],
    );
    return Sqflite.firstIntValue(total) ?? 0;
  }

  /// Evaluaciones con semáforo ROJO (casos detectados en el dispositivo).
  //
  // Sin índice dedicado en `color`: es un COUNT(*) con filtro sobre una tabla
  // local acotada, suficiente para gama baja (SC.3).
  Future<int> contarCasosRojos() async {
    final base = await _base;
    final filtro = _filtroVisible('autor_uid');
    final total = await base.rawQuery(
      'SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaEvaluaciones} '
      'WHERE color = ?${filtro.isEmpty ? '' : ' AND $filtro'}',
      <Object?>['rojo', ..._argsVisible],
    );
    return Sqflite.firstIntValue(total) ?? 0;
  }

  // ---------------------------------------------------------------- reportes
  /// Comunidades/rancherías distintas registradas (para el filtro del reporte).
  Future<List<String>> comunidades() async {
    final base = await _base;
    final filtro = _filtroVisible('autor_uid');
    final filas = await base.rawQuery(
      'SELECT DISTINCT comunidad FROM ${DbNutriLaGuajira.tablaNinos} '
      '${filtro.isEmpty ? '' : 'WHERE $filtro '}'
      'ORDER BY comunidad COLLATE NOCASE ASC',
      filtro.isEmpty ? null : _argsVisible,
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
    final filtro = _filtroVisible('e.autor_uid');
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
      ${filtro.isEmpty ? '' : 'WHERE $filtro'}
      ORDER BY e.fecha DESC, e.id DESC
    ''', filtro.isEmpty ? null : _argsVisible);
    return filas.map(EvaluacionReporte.fromMap).toList();
  }

  /// Instantánea local. Las remisiones se agrupan por el día de su creación.
  ///
  /// El día civil se filtra por rango (`>= inicio AND < fin`) en lugar de
  /// normalizar la columna con `date(fecha,'localtime')`: esa función anulaba
  /// `idx_eval_fecha` y forzaba un recorrido completo de la tabla. Como las
  /// filas locales se guardan en ISO sin zona y las recuperadas de la nube en
  /// ISO UTC (`…Z`), el rango se aplica dos veces con los mismos dos límites
  /// expresados en cada forma, y el sufijo del valor decide cuál corresponde.
  Future<ResumenJornada> resumenJornada(DateTime dia) async {
    final uid = autorActual;
    if (uid == null) throw StateError('Se necesita una cuenta activa.');
    final base = await _base;

    final inicio = DateTime(dia.year, dia.month, dia.day);
    final fin = inicio.add(const Duration(days: 1));
    // Límites locales como fecha sola: comparan bien tanto con ISO completo
    // como con una fecha sin hora, que es el otro formato que puede aparecer.
    final inicioLocal = inicio.toIso8601String().substring(0, 10);
    final finLocal = fin.toIso8601String().substring(0, 10);
    // Mismo día civil visto en UTC, para las filas que llegaron de la nube.
    final inicioUtc = inicio.toUtc().toIso8601String();
    final finUtc = fin.toUtc().toIso8601String();

    String diaDe(String columna) =>
        '(($columna >= ? AND $columna < ? AND substr($columna, -1) <> \'Z\') '
        'OR ($columna >= ? AND $columna < ? AND substr($columna, -1) = \'Z\'))';

    final filas = await base.rawQuery(
      '''
      SELECT
        (SELECT count(*) FROM ninos WHERE autor_uid = ?) AS fichas,
        (SELECT count(*) FROM evaluaciones WHERE autor_uid = ? AND sincronizado = 0) AS pendientes,
        visitas.*, envios.*
      FROM (SELECT count(DISTINCT nino_id) AS ninos, count(*) AS mediciones
            FROM evaluaciones WHERE autor_uid = ? AND ${diaDe('fecha')}) visitas
      CROSS JOIN (SELECT count(CASE WHEN sincronizada = 0 THEN 1 END) AS porEnviar,
                         count(CASE WHEN sincronizada <> 0 AND estado <> 'RECIBIDA' THEN 1 END) AS sinConfirmar,
                         count(CASE WHEN estado = 'RECIBIDA' AND sincronizada <> 0 THEN 1 END) AS recibidas
                  FROM remisiones WHERE emisor_uid = ? AND ${diaDe('creada_en')}) envios
    ''',
      <Object?>[
        uid,
        uid,
        uid,
        inicioLocal,
        finLocal,
        inicioUtc,
        finUtc,
        uid,
        inicioLocal,
        finLocal,
        inicioUtc,
        finUtc,
      ],
    );
    final r = filas.single;
    return (
      fichas: r['fichas'] as int,
      pendientes: r['pendientes'] as int,
      ninos: r['ninos'] as int,
      mediciones: r['mediciones'] as int,
      porEnviar: r['porEnviar'] as int,
      sinConfirmar: r['sinConfirmar'] as int,
      recibidas: r['recibidas'] as int,
    );
  }

  Future<int> contarNinos() async {
    final base = await _base;
    final filtro = _filtroVisible('autor_uid');
    return Sqflite.firstIntValue(
          await base.rawQuery(
            'SELECT COUNT(*) FROM ${DbNutriLaGuajira.tablaNinos}'
            '${filtro.isEmpty ? '' : ' WHERE $filtro'}',
            filtro.isEmpty ? null : _argsVisible,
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
    final filtro = _filtroVisible('e.autor_uid');
    final filtroCritico = _filtroVisible('e2.autor_uid');
    final condiciones = <String>[];
    if (desde != null) {
      condiciones.add('e.fecha >= ?');
    }
    if (filtro.isNotEmpty) condiciones.add(filtro);
    final argumentos = <Object?>[
      // Las subqueries del SELECT se enlazan antes que las del WHERE.
      ..._argsVisible,
      ..._argsVisible,
      if (desde != null) desde.toIso8601String(),
      ..._argsVisible,
    ];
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
                 ${filtroCritico.isEmpty ? '' : 'AND $filtroCritico'}
               ORDER BY e2.fecha DESC, e2.id DESC
               LIMIT 1) AS lat_critico,
             (SELECT e2.lng
                FROM ${DbNutriLaGuajira.tablaEvaluaciones} e2
                JOIN ${DbNutriLaGuajira.tablaNinos} n2 ON n2.id = e2.nino_id
               WHERE n2.comunidad = n.comunidad
                 AND e2.clasificacion = 'ROJO'
                 ${filtroCritico.isEmpty ? '' : 'AND $filtroCritico'}
               ORDER BY e2.fecha DESC, e2.id DESC
               LIMIT 1) AS lng_critico
      FROM ${DbNutriLaGuajira.tablaEvaluaciones} e
      JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = e.nino_id
      ${condiciones.isEmpty ? '' : 'WHERE ${condiciones.join(' AND ')}'}
      GROUP BY n.comunidad
      ORDER BY rojos DESC, amarillos DESC, total DESC
    ''', argumentos.isEmpty ? null : argumentos);
    return filas.map(ResumenZona.fromMap).toList();
  }

  // ----------------------------------------------------------------- remisiones
  Future<int> insertarRemision(Remision remision) async {
    final base = await _base;
    return base.insert(
      DbNutriLaGuajira.tablaRemisiones,
      <String, Object?>{...remision.toMap()}..remove('id'),
    );
  }

  Future<int> actualizarRemision(Remision remision) async {
    final base = await _base;
    final datos = <String, Object?>{...remision.toMap()}..remove('id');
    if (remision.id != null) {
      return base.update(
        DbNutriLaGuajira.tablaRemisiones,
        datos,
        where: 'id = ?',
        whereArgs: [remision.id],
      );
    }
    return base.update(
      DbNutriLaGuajira.tablaRemisiones,
      datos,
      where: 'uuid = ?',
      whereArgs: [remision.uuid],
    );
  }

  Future<Remision?> remisionPorUuid(String uuid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: 'uuid = ?',
      whereArgs: [uuid],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return Remision.fromMap(filas.first);
  }

  Future<List<Remision>> remisionesPorEvaluacion(String evaluacionUuid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: 'evaluacion_uuid = ?',
      whereArgs: [evaluacionUuid],
      orderBy: 'creada_en DESC',
    );
    return filas.map(Remision.fromMap).toList();
  }

  Future<List<Remision>> remisionesPorNino(
    String ninoUuid, {
    String? emisorUid,
  }) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: emisorUid == null
          ? 'nino_uuid = ?'
          : 'nino_uuid = ? AND emisor_uid = ?',
      whereArgs: emisorUid == null ? [ninoUuid] : [ninoUuid, emisorUid],
      orderBy: 'creada_en DESC',
    );
    return filas.map(Remision.fromMap).toList();
  }

  Future<List<Remision>> remisionesEmitidas(String emisorUid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: 'emisor_uid = ?',
      whereArgs: [emisorUid],
      orderBy: 'creada_en DESC',
    );
    return filas.map(Remision.fromMap).toList();
  }

  Future<List<Remision>> remisionesRecibidas(String receptorUid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: 'receptor_uid = ?',
      whereArgs: [receptorUid],
      orderBy: 'creada_en DESC',
    );
    return filas.map(Remision.fromMap).toList();
  }

  /// Cola de envío del emisor: borradores locales que el servidor todavía no
  /// confirmó. Excluye las `RECHAZADA` (S3.3): un rechazo definitivo no se
  /// reintenta solo; sale de la cola únicamente con
  /// [reabrirRemisionRechazada].
  Future<List<Remision>> remisionesPendientesEnvio(String emisorUid) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: 'emisor_uid = ? AND sincronizada = 0 AND estado != ?',
      whereArgs: [emisorUid, EstadoRemision.rechazada.clave],
      orderBy: 'creada_en ASC',
    );
    return filas.map(Remision.fromMap).toList();
  }

  /// Marca [uuid] como `RECHAZADA` **solo localmente** (S3.2/S3.3).
  ///
  /// El servidor nunca aceptó la remisión, así que no hay documento remoto que
  /// actualizar: se conserva el borrador con [motivo] para que la emisora elija
  /// otro receptor. No cambia `uuid`, `receptor_uid` ni la instantánea. Una
  /// remisión ya `RECIBIDA` no se degrada a rechazada.
  Future<Remision> marcarRemisionRechazada({
    required String uuid,
    required String motivo,
    required DateTime momento,
  }) async {
    final local = await remisionPorUuid(uuid);
    if (local == null) {
      throw StateError('La remisión no existe en este dispositivo.');
    }
    if (local.estado == EstadoRemision.recibida) return local;
    final rechazada = local.copyWith(
      estado: EstadoRemision.rechazada,
      rechazoMotivo: motivo,
      sincronizada: false,
      actualizadaEn: momento,
    );
    await actualizarRemision(rechazada);
    return rechazada;
  }

  /// Devuelve una remisión `RECHAZADA` a la cola de envío: limpia el motivo y
  /// vuelve a `pendiente` (reintento **manual**, S3.3). Es el único camino de
  /// salida del rechazo para el mismo destinatario.
  Future<Remision> reabrirRemisionRechazada({
    required String uuid,
    required DateTime momento,
  }) async {
    final local = await remisionPorUuid(uuid);
    if (local == null) {
      throw StateError('La remisión no existe en este dispositivo.');
    }
    if (local.estado != EstadoRemision.rechazada) return local;
    final pendiente = local.copyWith(
      estado: EstadoRemision.pendiente,
      limpiarRechazoMotivo: true,
      sincronizada: false,
      actualizadaEn: momento,
    );
    await actualizarRemision(pendiente);
    return pendiente;
  }

  Future<List<Remision>> remisionesPendientesConfirmacion(
    String receptorUid,
  ) async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaRemisiones,
      where: 'receptor_uid = ? AND estado = ? AND sincronizada = 0',
      whereArgs: [receptorUid, EstadoRemision.recibida.clave],
      orderBy: 'confirmada_en ASC',
    );
    return filas.map(Remision.fromMap).toList();
  }

  /// Aplica una remisión confirmada por Firestore sin retroceder un acuse local.
  ///
  /// Si el remoto sigue PENDIENTE pero el local ya está RECIBIDA (acuse
  /// offline), se conserva el local. Si ambos están RECIBIDOS, se conserva la
  /// primera fecha de confirmación.
  ///
  /// Si el local estaba `RECHAZADA` y el servidor tiene el documento, el
  /// servidor lo aceptó: se adopta su estado y se limpia el motivo local
  /// (S3.4).
  ///
  /// [fechaServidorAutoritativa] se usa cuando la remisión viene de un acuse
  /// que el propio servidor acaba de sellar (`request.time`): su fecha manda
  /// sobre la estimación local del teléfono, que solo sirve como referencia
  /// hasta que hay red (S2.3).
  Future<Remision> aplicarRemisionRemota(
    Remision remota, {
    bool fechaServidorAutoritativa = false,
  }) async {
    final local = await remisionPorUuid(remota.uuid);
    if (local == null) {
      final insertada = remota.copyWith(sincronizada: true);
      await insertarRemision(insertada);
      return insertada;
    }

    var estado = local.estado;
    DateTime? confirmadaEn = local.confirmadaEn;
    String? confirmadaPor = local.confirmadaPor;
    String? confirmadaPorNombre = local.confirmadaPorNombre;
    var sincronizada = local.sincronizada;

    if (remota.estado == EstadoRemision.recibida) {
      if (local.estado != EstadoRemision.recibida) {
        estado = EstadoRemision.recibida;
        confirmadaEn = remota.confirmadaEn;
        confirmadaPor = remota.confirmadaPor;
        confirmadaPorNombre = remota.confirmadaPorNombre;
      } else if (fechaServidorAutoritativa && remota.confirmadaEn != null) {
        // El servidor ya selló el acuse: su fecha reemplaza la estimación que
        // guardó este teléfono mientras estaba sin red.
        confirmadaEn = remota.confirmadaEn;
        confirmadaPor = remota.confirmadaPor ?? confirmadaPor;
        confirmadaPorNombre = remota.confirmadaPorNombre ?? confirmadaPorNombre;
      } else {
        final remotaFecha = remota.confirmadaEn;
        if (confirmadaEn == null ||
            (remotaFecha != null && remotaFecha.isBefore(confirmadaEn))) {
          confirmadaEn = remotaFecha;
          confirmadaPor = remota.confirmadaPor ?? confirmadaPor;
          confirmadaPorNombre =
              remota.confirmadaPorNombre ?? confirmadaPorNombre;
        }
      }
      sincronizada = true;
    } else if (local.estado != EstadoRemision.recibida) {
      // El servidor tiene el documento y sigue pendiente: es la versión
      // confirmada por el servidor aunque localmente fuera un rechazo.
      estado = remota.estado;
      sincronizada = true;
    }

    final fusionada = remota.copyWith(
      id: local.id,
      estado: estado,
      confirmadaEn: confirmadaEn,
      confirmadaPor: confirmadaPor,
      confirmadaPorNombre: confirmadaPorNombre,
      sincronizada: sincronizada,
      actualizadaEn: remota.actualizadaEn ?? local.actualizadaEn,
      limpiarRechazoMotivo: estado != EstadoRemision.rechazada,
    );
    await actualizarRemision(fusionada);
    return fusionada;
  }

  /// Confirma localmente la recepción. No cambia una confirmación previa.
  ///
  /// [momento] es una **estimación** del reloj del teléfono para poder mostrar
  /// el acuse sin red. La fecha definitiva la sella el servidor
  /// (`request.time` vía `FieldValue.serverTimestamp()`); cuando el acuse se
  /// publica, [aplicarRemisionRemota] reemplaza esta estimación con
  /// `fechaServidorAutoritativa`.
  Future<Remision> confirmarRemisionLocal({
    required String uuid,
    required String receptorUid,
    required String receptorNombre,
    required DateTime momento,
  }) async {
    final local = await remisionPorUuid(uuid);
    if (local == null) {
      throw StateError('La remisión no existe en este dispositivo.');
    }
    if (local.receptorUid != receptorUid) {
      throw StateError('La remisión no está asignada a esta cuenta.');
    }
    if (local.estado == EstadoRemision.recibida) return local;

    final confirmada = local.copyWith(
      estado: EstadoRemision.recibida,
      confirmadaEn: momento,
      confirmadaPor: receptorUid,
      confirmadaPorNombre: receptorNombre,
      sincronizada: false,
      actualizadaEn: momento,
    );
    await actualizarRemision(confirmada);
    return confirmada;
  }

  Future<void> guardarReceptores(List<ReceptorHabilitado> receptores) async {
    final base = await _base;
    await base.transaction((txn) async {
      await txn.delete(DbNutriLaGuajira.tablaReceptores);
      for (final receptor in receptores) {
        await txn.insert(DbNutriLaGuajira.tablaReceptores, receptor.toMap());
      }
    });
  }

  Future<List<ReceptorHabilitado>> listarReceptores() async {
    final base = await _base;
    final filas = await base.query(
      DbNutriLaGuajira.tablaReceptores,
      where: 'activo = 1',
      orderBy: 'nombre COLLATE NOCASE ASC',
    );
    return filas.map(ReceptorHabilitado.fromMap).toList();
  }

  // ----------------------------------------------------------------- alertas
  Future<int> insertarAlerta(AlertaPendiente alerta) async {
    final base = await _base;
    final filasEvaluacion = await base.query(
      DbNutriLaGuajira.tablaEvaluaciones,
      columns: ['autor_uid'],
      where: 'id = ?',
      whereArgs: [alerta.idEvaluacion],
      limit: 1,
    );
    if (filasEvaluacion.isEmpty) {
      throw StateError('La evaluación de la alerta no existe.');
    }
    final autorEvaluacion = filasEvaluacion.first['autor_uid'] as String?;
    if (autorEvaluacion == null) {
      throw StateError(
        'Evaluación heredada sin autor verificable: no se puede crear una '
        'alerta nueva sobre ella.',
      );
    }
    if (alerta.autorUid != null && alerta.autorUid != autorEvaluacion) {
      throw StateError(
        'La alerta no puede atribuirse a una cuenta distinta de su evaluación.',
      );
    }
    if (_autorActual != null && autorEvaluacion != _autorActual) {
      throw StateError('La evaluación no pertenece a la cuenta activa.');
    }
    return base.insert(DbNutriLaGuajira.tablaAlertas, <String, Object?>{
      ...alerta.toMap(),
      'autor_uid': autorEvaluacion,
    });
  }

  /// Alertas ordenadas por fecha de creación descendente, con el nombre del
  /// infante y su ranchería (JOIN), igual que hace `historial()` con las
  /// evaluaciones.
  Future<List<AlertaPendiente>> listarAlertas({EstadoAlerta? estado}) async {
    final base = await _base;
    final condiciones = <String>[];
    final argumentos = <Object?>[];
    if (estado != null) {
      condiciones.add('a.estado = ?');
      argumentos.add(estado.clave);
    }
    if (_autorVisible != null) {
      condiciones.add('a.autor_uid = ?');
      argumentos.add(_autorVisible);
    }
    final filas = await base.rawQuery('''
      SELECT a.*,
             n.nombres || ' ' || n.apellidos AS nombre_infante,
             n.comunidad AS rancheria
      FROM ${DbNutriLaGuajira.tablaAlertas} a
      LEFT JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = a.id_infante
      ${condiciones.isEmpty ? '' : 'WHERE ${condiciones.join(' AND ')}'}
      ORDER BY a.fecha_creacion DESC, a.id DESC
    ''', argumentos.isEmpty ? null : argumentos);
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
    final filtro = _filtroVisible('a.autor_uid');
    final filas = await base.rawQuery(
      '''
      SELECT a.*,
             n.nombres || ' ' || n.apellidos AS nombre_infante,
             n.comunidad AS rancheria
      FROM ${DbNutriLaGuajira.tablaAlertas} a
      LEFT JOIN ${DbNutriLaGuajira.tablaNinos} n ON n.id = a.id_infante
      WHERE a.id_infante = ?${filtro.isEmpty ? '' : ' AND $filtro'}
      ORDER BY a.fecha_creacion DESC, a.id DESC
    ''',
      <Object?>[idInfante, ..._argsVisible],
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

typedef ResumenJornada = ({
  int fichas,
  int pendientes,
  int ninos,
  int mediciones,
  int porEnviar,
  int sinConfirmar,
  int recibidas,
});
