import 'dart:io';

import 'base_protegida.dart';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models/curva_referencia.dart';
import 'models/nino.dart';
import 'models/referencia_edad.dart';
import 'models/referencia_who.dart';
import '../services/edad.dart';
import '../services/nutricion_service.dart';
import '../services/referencias_edad_loader.dart';
import '../services/referencias_loader.dart';
import '../services/uuid_local.dart';

/// Acceso a la base de datos local SQLite (sqflite).
///
/// - Crea el esquema en `onCreate`.
/// - Carga las tablas de referencia oficiales de la OMS desde assets.
/// - Siembra datos de demostracion (3 infantes y 4 evaluaciones) calculando
///   los resultados con el mismo [NutricionService] que usa la app, para que
///   la semilla nunca quede inconsistente con el motor.
///
/// Para pruebas se puede fijar una ruta temporal y un paquete de referencias
/// propio (ver [configurarParaPruebas]).
class DbNutriLaGuajira {
  DbNutriLaGuajira._();

  static final DbNutriLaGuajira instance = DbNutriLaGuajira._();

  static const String nombreArchivo = 'nutrilaguajira.db';
  static const int versionEsquema = 19;

  static const String tablaUsuarios = 'usuarios';
  static const String tablaNinos = 'ninos';
  static const String tablaEvaluaciones = 'evaluaciones';
  static const String tablaReferencias = 'who_referencia_pt';
  static const String tablaReferenciasEdad = 'who_referencia_edad';
  static const String tablaAlertas = 'alertas_pendientes';
  static const String tablaCurvasReferencia = 'who_curvas_referencia';
  static const String tablaEstadoSync = 'estado_sincronizacion';
  static const String tablaRemisiones = 'remisiones';
  static const String tablaReceptores = 'receptores_habilitados';

  Database? _db;
  final List<Database> _conexionesAnteriores = [];
  String? _rutaOverride;
  bool _cifrarEnsayo = false;
  List<ReferenciaWho>? _referenciasOverride;
  List<ReferenciaEdad>? _referenciasEdadOverride;
  bool _omitirSemilla = false;

  /// Permite a los tests apuntar a una base temporal y usar referencias en
  /// memoria (los assets no estan disponibles en tests unitarios).
  void configurarParaPruebas({
    String? ruta,
    List<ReferenciaWho>? referencias,
    List<ReferenciaEdad>? referenciasEdad,
    bool omitirSemilla = false,
    bool cifrarEnsayo = false,
  }) {
    // No se puede cerrar de forma asíncrona aquí: se conserva la conexión
    // anterior para cerrarla en [cerrar] y evitar archivos bloqueados en
    // Windows cuando una prueba reapunta la base a otra ruta.
    final actual = _db;
    if (actual != null) _conexionesAnteriores.add(actual);
    _rutaOverride = ruta;
    _cifrarEnsayo = cifrarEnsayo;
    _referenciasOverride = referencias;
    _referenciasEdadOverride = referenciasEdad;
    _omitirSemilla = omitirSemilla;
    _db = null;
  }

  Future<Database>? _apertura;
  Future<Database> get bd async {
    if (_db != null) return _db!;
    final apertura = _apertura ??= _abrir();
    try {
      return _db = await apertura;
    } finally {
      if (identical(_apertura, apertura)) _apertura = null;
    }
  }

  Future<String> _ruta() async {
    if (_rutaOverride != null) return _rutaOverride!;
    return p.join(await getDatabasesPath(), nombreArchivo);
  }

  Future<Database> _abrir() async {
    final ruta = await _ruta();
    final opciones = OpenDatabaseOptions(
      version: versionEsquema,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    if (Platform.isAndroid && (_rutaOverride == null || _cifrarEnsayo)) {
      return BaseProtegida.abrir(ruta, opciones);
    }
    return databaseFactory.openDatabase(ruta, options: opciones);
  }

  /// Migraciones incrementales de esquema. Cada cambio de `versionEsquema`
  /// agrega aqui un bloque `if (oldVersion < N)`.
  ///
  /// v1 -> v2: columnas `lat`/`lng` en `evaluaciones` (coordenadas de la
  /// ranchería, opcionales). SQLite no permite DROP COLUMN antiguo ni ADD con
  /// NOT NULL sin valor por defecto, por eso se agregan como REAL nullable.
  ///
  /// v2 -> v3: tabla `alertas_pendientes` (RF-10). No toca datos existentes.
  ///
  /// v3 -> v4: columnas `z_talla_edad`/`z_peso_edad` en `evaluaciones` y tabla
  /// `who_referencia_edad_demo` (LMS por edad). Las filas viejas quedan en
  /// `NULL` (se muestran como "N/D"); no se recalculan.
  ///
  /// v4 -> v5: soporte de sincronización con Firestore. Se agrega `uuid` (id
  /// estable para el documento remoto), `sincronizado`/`updated_at` en `ninos`
  /// y `updated_at` en `evaluaciones`. Las filas existentes se marcan como
  /// pendientes (`sincronizado = 0`) y reciben un `uuid` determinista basado en
  /// su id local, de modo que la primera sincronización no duplique datos.
  ///
  /// v5 -> v6: tabla `who_curvas_referencia` (curvas P3/P50/P97 del módulo
  /// 1, gráfico de evolución). Se crea y se siembra con el mismo
  /// [seedCurvasOms] que usa `onCreate`, para que una base existente quede
  /// igual de sembrada que una nueva. No toca datos existentes.
  ///
  /// v6 -> v7: reemplaza las tablas DEMO por las **tablas oficiales OMS**
  /// (LMS). Se eliminan `who_referencia_demo` y `who_referencia_edad_demo`, se
  /// crean `who_referencia_pt` y `who_referencia_edad` y se recargan desde los
  /// CSV de assets. También se refrescan las curvas P3/P50/P97 para que el
  /// gráfico use los percentiles oficiales. Las evaluaciones ya guardadas no
  /// se recalculan (conservan su Z histórico).
  ///
  /// v7 -> v8: **autoría por cuenta**. Agrega `autor_uid` a `ninos`,
  /// `evaluaciones` y `alertas_pendientes`, y la tabla
  /// `estado_sincronizacion` (última subida confirmada por UID). Los registros
  /// existentes quedan con `autor_uid = NULL`: no hay evidencia inequívoca de
  /// quién los capturó, así que se conservan y se excluyen de la subida
  /// automática. No se les asigna la primera cuenta que inicie sesión.
  ///
  /// v8 -> v9: agrega `origen` a `ninos` y `evaluaciones` para conservar la
  /// procedencia de los documentos recuperados desde Firestore. Las filas
  /// existentes quedan en `NULL`; la app las trata como origen desconocido.
  ///
  /// v9 -> v10: agrega `remisiones` (remisión de una evaluación con emisor,
  /// receptor y confirmador separados) y una caché local de receptores
  /// habilitados. No altera niños, evaluaciones ni alertas.
  ///
  /// v10 -> v11: **directorio del piloto**. Agrega `institucion` (obligatoria,
  /// vacía en las filas existentes), `cargo` y `municipio` a
  /// `receptores_habilitados` para que el selector distinga destinatarios.
  /// No toca `remisiones` ni sus índices: los casos ya remitidos siguen
  /// intactos después de actualizar.
  ///
  /// v11 -> v12: **rechazo definitivo local**. Agrega `rechazo_motivo` a
  /// `remisiones`. El estado `RECHAZADA` solo vive en SQLite (las reglas del
  /// servidor siguen exigiendo `PENDIENTE`/`RECIBIDA`), así que las filas
  /// existentes quedan con el motivo en `NULL` y siguen en su cola normal.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE $tablaEvaluaciones ADD COLUMN lat REAL');
      await db.execute('ALTER TABLE $tablaEvaluaciones ADD COLUMN lng REAL');
    }
    if (oldVersion < 3) {
      await db.execute(_crearTablaAlertas);
      await db.execute(
        'CREATE INDEX idx_alerta_estado ON $tablaAlertas (estado)',
      );
      await db.execute(
        'CREATE INDEX idx_alerta_fecha ON $tablaAlertas (fecha_creacion DESC)',
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE $tablaEvaluaciones ADD COLUMN z_talla_edad REAL',
      );
      await db.execute(
        'ALTER TABLE $tablaEvaluaciones ADD COLUMN z_peso_edad REAL',
      );
      await db.execute(_crearTablaReferenciasEdad);
      final referenciasEdad =
          _referenciasEdadOverride ??
          await ReferenciasEdadLoader.cargarDesdeAssets();
      await _cargarReferenciasEdad(db, referenciasEdad);
    }
    if (oldVersion < 5) {
      final tablas = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((fila) => fila['name'] as String).toSet();
      final tieneNinos = tablas.contains(tablaNinos);
      final tieneEvaluaciones = tablas.contains(tablaEvaluaciones);

      if (tieneNinos) {
        await db.execute('ALTER TABLE $tablaNinos ADD COLUMN uuid TEXT');
        await db.execute(
          'ALTER TABLE $tablaNinos ADD COLUMN sincronizado INTEGER NOT NULL '
          'DEFAULT 0',
        );
        await db.execute('ALTER TABLE $tablaNinos ADD COLUMN updated_at TEXT');

        // Relleno determinista para no reenviar dos veces los mismos registros.
        await db.execute(
          "UPDATE $tablaNinos SET uuid = 'nino-' || id, "
          'updated_at = created_at WHERE uuid IS NULL',
        );
        await db.execute(
          'CREATE UNIQUE INDEX idx_nino_uuid ON $tablaNinos (uuid)',
        );
        await db.execute(
          'CREATE INDEX idx_nino_sync ON $tablaNinos (sincronizado)',
        );
      }

      if (tieneEvaluaciones) {
        await db.execute('ALTER TABLE $tablaEvaluaciones ADD COLUMN uuid TEXT');
        await db.execute(
          'ALTER TABLE $tablaEvaluaciones ADD COLUMN updated_at TEXT',
        );
        await db.execute(
          "UPDATE $tablaEvaluaciones SET uuid = 'eval-' || id, "
          'updated_at = fecha WHERE uuid IS NULL',
        );
        await db.execute(
          'CREATE INDEX idx_eval_sync ON $tablaEvaluaciones (sincronizado)',
        );
        await db.execute(
          'CREATE UNIQUE INDEX idx_eval_uuid ON $tablaEvaluaciones (uuid)',
        );
      }
    }
    if (oldVersion < 6) {
      await db.execute(_crearTablaCurvasReferencia);
      await db.execute(_crearIndiceCurvaLookup);
      final lote = db.batch();
      seedCurvasOms(lote);
      await lote.commit(noResult: true);
    }
    if (oldVersion < 7) {
      // Reemplaza las tablas DEMO por las oficiales (LMS) sin tocar las
      // evaluaciones ya guardadas.
      await db.execute('DROP TABLE IF EXISTS who_referencia_demo');
      await db.execute('DROP TABLE IF EXISTS who_referencia_edad_demo');
      await db.execute('DROP TABLE IF EXISTS $tablaReferencias');
      await db.execute('DROP TABLE IF EXISTS $tablaReferenciasEdad');
      await db.execute(_crearTablaReferencias);
      await db.execute(_crearIndiceReferenciasPt);
      await db.execute(_crearTablaReferenciasEdad);
      final referencias =
          _referenciasOverride ?? await ReferenciasLoader.cargarDesdeAssets();
      final referenciasEdad =
          _referenciasEdadOverride ??
          await ReferenciasEdadLoader.cargarDesdeAssets();
      await _cargarReferencias(db, referencias);
      await _cargarReferenciasEdad(db, referenciasEdad);

      // El gráfico de evolución también pasa a percentiles oficiales.
      await db.execute('DELETE FROM $tablaCurvasReferencia');
      final lote = db.batch();
      seedCurvasOms(lote);
      await lote.commit(noResult: true);
    }
    if (oldVersion < 8) {
      // Algunas bases muy antiguas (v1) pueden no tener todas las tablas; las
      // que crean los bloques anteriores ya pueden traer `autor_uid`.
      final tablas = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((fila) => fila['name'] as String).toSet();
      Future<bool> tieneColumna(String tabla, String columna) async {
        final info = await db.rawQuery('PRAGMA table_info($tabla)');
        return info.any((fila) => fila['name'] == columna);
      }

      if (tablas.contains(tablaNinos) &&
          !await tieneColumna(tablaNinos, 'autor_uid')) {
        await db.execute('ALTER TABLE $tablaNinos ADD COLUMN autor_uid TEXT');
      }
      if (tablas.contains(tablaNinos)) {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_nino_autor_sync ON $tablaNinos '
          '(autor_uid, sincronizado)',
        );
      }
      if (tablas.contains(tablaEvaluaciones) &&
          !await tieneColumna(tablaEvaluaciones, 'autor_uid')) {
        await db.execute(
          'ALTER TABLE $tablaEvaluaciones ADD COLUMN autor_uid TEXT',
        );
      }
      if (tablas.contains(tablaEvaluaciones)) {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_eval_autor_sync ON '
          '$tablaEvaluaciones (autor_uid, sincronizado)',
        );
      }
      if (tablas.contains(tablaAlertas) &&
          !await tieneColumna(tablaAlertas, 'autor_uid')) {
        await db.execute('ALTER TABLE $tablaAlertas ADD COLUMN autor_uid TEXT');
      }
      if (tablas.contains(tablaAlertas)) {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_alerta_autor ON '
          '$tablaAlertas (autor_uid)',
        );
      }
      await db.execute(_crearTablaEstadoSync);
    }
    if (oldVersion < 9) {
      final tablas = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((fila) => fila['name'] as String).toSet();
      Future<bool> tieneColumna(String tabla, String columna) async {
        final info = await db.rawQuery('PRAGMA table_info($tabla)');
        return info.any((fila) => fila['name'] == columna);
      }

      if (tablas.contains(tablaNinos) &&
          !await tieneColumna(tablaNinos, 'origen')) {
        await db.execute('ALTER TABLE $tablaNinos ADD COLUMN origen TEXT');
      }
      if (tablas.contains(tablaEvaluaciones) &&
          !await tieneColumna(tablaEvaluaciones, 'origen')) {
        await db.execute(
          'ALTER TABLE $tablaEvaluaciones ADD COLUMN origen TEXT',
        );
      }
    }
    if (oldVersion < 10) {
      await db.execute(_crearTablaRemisiones);
      await db.execute(_crearIndiceRemisionEvaluacion);
      await db.execute(_crearIndiceRemisionEmisor);
      await db.execute(_crearIndiceRemisionReceptor);
      await db.execute(_crearTablaReceptores);
    }
    if (oldVersion < 11) {
      // El bloque v10 ya crea la tabla con las columnas nuevas cuando se
      // migra desde v9; solo se alteran las bases que ya tenían la tabla
      // v10. `institucion` es la única columna añadible con NOT NULL porque
      // lleva valor por defecto.
      final tablas = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((fila) => fila['name'] as String).toSet();
      Future<bool> tieneColumna(String tabla, String columna) async {
        final info = await db.rawQuery('PRAGMA table_info($tabla)');
        return info.any((fila) => fila['name'] == columna);
      }

      if (tablas.contains(tablaReceptores) &&
          !await tieneColumna(tablaReceptores, 'institucion')) {
        await db.execute(
          "ALTER TABLE $tablaReceptores ADD COLUMN institucion TEXT NOT NULL "
          "DEFAULT ''",
        );
      }
      if (tablas.contains(tablaReceptores) &&
          !await tieneColumna(tablaReceptores, 'cargo')) {
        await db.execute('ALTER TABLE $tablaReceptores ADD COLUMN cargo TEXT');
      }
      if (tablas.contains(tablaReceptores) &&
          !await tieneColumna(tablaReceptores, 'municipio')) {
        await db.execute(
          'ALTER TABLE $tablaReceptores ADD COLUMN municipio TEXT',
        );
      }
    }
    if (oldVersion < 12) {
      // El bloque v10 ya crea la tabla con la columna nueva cuando se migra
      // desde v9; solo se alteran las bases que ya tenían la tabla v11.
      final tablas = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((fila) => fila['name'] as String).toSet();
      Future<bool> tieneColumna(String tabla, String columna) async {
        final info = await db.rawQuery('PRAGMA table_info($tabla)');
        return info.any((fila) => fila['name'] == columna);
      }

      if (tablas.contains(tablaRemisiones) &&
          !await tieneColumna(tablaRemisiones, 'rechazo_motivo')) {
        await db.execute(
          'ALTER TABLE $tablaRemisiones ADD COLUMN rechazo_motivo TEXT',
        );
      }
    }
    if (oldVersion < 13) {
      await db.execute(_seguimientos);
      await db.execute(_indiceSeguimientos);
    } else if (oldVersion == 13) {
      // Copiar el diario en orden de inserción, sin modificar ID, dueño ni cita.
      await db.execute('ALTER TABLE seguimientos RENAME TO diario_v13');
      await db.execute('DROP INDEX IF EXISTS idx_seguimientos');
      await db.execute(_seguimientos);
      await db.execute(_indiceSeguimientos);
      final filas = await db.query(
        'diario_v13',
        orderBy: 'autor_uid,nino_id,id',
      );
      String? anterior;
      var orden = 0;
      Object? autor, nino;
      for (final fila in filas) {
        if (autor != fila['autor_uid'] || nino != fila['nino_id']) {
          autor = fila['autor_uid'];
          nino = fila['nino_id'];
          anterior = null;
          orden = 0;
        }
        final uuid = uuidMovimiento(++orden);
        await db.insert('seguimientos', {
          ...fila,
          'uuid': uuid,
          'orden': orden,
          'anterior_uuid': anterior,
        });
        anterior = uuid;
      }
      await db.execute('DROP TABLE diario_v13');
    }
    if (oldVersion < 15) {
      // Algunas bases parciales solo contienen el directorio de remisiones.
      final columnas = await db.rawQuery(
        'PRAGMA table_info($tablaEvaluaciones)',
      );
      if (columnas.isNotEmpty &&
          !columnas.any((c) => c['name'] == 'control_nutricional')) {
        await db.execute(
          'ALTER TABLE $tablaEvaluaciones ADD COLUMN control_nutricional TEXT',
        );
      }
    }
    if (oldVersion < 18) await _gestion(db);
    if (oldVersion < 19) {
      final info = await db.rawQuery('PRAGMA table_info(gestiones)');
      if (info.any((c) => c['name'] == 'nino' && c['notnull'] == 1)) {
        await db.execute(
          'ALTER TABLE eventos_gestion RENAME TO eventos_anteriores',
        );
        await db.execute(
          'ALTER TABLE gestiones RENAME TO gestiones_anteriores',
        );
        await db.execute('DROP INDEX IF EXISTS idx_gestion_eventos');
        await db.execute('DROP INDEX IF EXISTS evento_unico');
        await _gestion(db);
        for (final par in {
          'gestiones': 'gestiones_anteriores',
          'eventos_gestion': 'eventos_anteriores',
        }.entries) {
          final columnas = (await db.rawQuery(
            'PRAGMA table_info(${par.value})',
          )).map((c) => c['name']).join(',');
          await db.execute(
            'INSERT INTO ${par.key} ($columnas) SELECT $columnas FROM ${par.value}',
          );
        }
        await db.execute('DROP TABLE eventos_anteriores');
        await db.execute('DROP TABLE gestiones_anteriores');
      } else {
        await _gestion(db);
      }
    }
  }

  static Future<void> _gestion(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS perfiles_firmados (secuencia INTEGER PRIMARY KEY, paquete TEXT NOT NULL)',
    );
    await db.execute("""
      CREATE TABLE IF NOT EXISTS gestiones (
        id TEXT PRIMARY KEY, autor TEXT NOT NULL, nino INTEGER REFERENCES ninos(id),
        borrador TEXT NOT NULL, motivo TEXT NOT NULL, inicio INTEGER NOT NULL,
        limite INTEGER, fase TEXT NOT NULL DEFAULT 'Detectada', accion TEXT,
        evaluacion INTEGER REFERENCES evaluaciones(id), revision INTEGER NOT NULL DEFAULT 0,
        UNIQUE(autor,borrador,motivo)
      )
    """);
    await db.execute("""
      CREATE TABLE IF NOT EXISTS eventos_gestion (
        id INTEGER PRIMARY KEY AUTOINCREMENT, gestion TEXT NOT NULL REFERENCES gestiones(id),
        autor TEXT NOT NULL, instante INTEGER NOT NULL, accion TEXT NOT NULL,
        evidencia TEXT NOT NULL
      )
    """);
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_gestion_eventos ON eventos_gestion(gestion,id)',
    );
    final columnas = await db.rawQuery('PRAGMA table_info(gestiones)');
    for (final col in [
      'ficha_resguardo TEXT',
      'nombre_resguardo TEXT',
      'politica TEXT',
      'revision_minutos INTEGER',
      'revision_hasta INTEGER',
      'solicitud TEXT',
      'regla TEXT',
      'nivel TEXT',
      'institucion TEXT',
      'territorio TEXT',
      'destino TEXT',
      'notificar INTEGER',
      'remitir INTEGER',
      'atender INTEGER',
      'revision_pendiente INTEGER NOT NULL DEFAULT 0',
      'fuera_tabla INTEGER NOT NULL DEFAULT 0',
    ]) {
      if (!columnas.any((c) => c['name'] == col.split(' ').first)) {
        await db.execute('ALTER TABLE gestiones ADD COLUMN $col');
      }
    }
    await db.execute(
      'CREATE TABLE IF NOT EXISTS identidad_cola (id INTEGER PRIMARY KEY, origen TEXT NOT NULL)',
    );
    await db.rawInsert('INSERT OR IGNORE INTO identidad_cola VALUES (1, ?)', [
      generarUuidLocal('inst'),
    ]);
    final eventos = await db.rawQuery('PRAGMA table_info(eventos_gestion)');
    for (final nombre in [
      'evento',
      'dispositivo',
      'padre',
      'firma',
      'responsable',
    ]) {
      if (!eventos.any((c) => c['name'] == nombre)) {
        await db.execute('ALTER TABLE eventos_gestion ADD COLUMN $nombre TEXT');
      }
    }
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS evento_unico ON eventos_gestion(evento)',
    );
    if (!columnas.any((c) => c['name'] == 'revision_pendiente')) {
      await db.execute(
        "UPDATE gestiones SET revision_pendiente=1 WHERE fase IN ('No aplica','Cerrada')",
      );
    }
  }

  static const _seguimientos = """
    CREATE TABLE seguimientos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nino_id INTEGER NOT NULL REFERENCES ninos(id),
      autor_uid TEXT NOT NULL,
      accion TEXT NOT NULL,
      responsable TEXT NOT NULL,
      nota TEXT NOT NULL,
      registrada TEXT NOT NULL,
      proxima TEXT,
      uuid TEXT NOT NULL UNIQUE,
      anterior_uuid TEXT,
      orden INTEGER NOT NULL,
      sincronizado INTEGER NOT NULL DEFAULT 0,
      UNIQUE(autor_uid,nino_id,orden)
    )
  """;
  static const _indiceSeguimientos =
      'CREATE INDEX idx_seguimientos ON seguimientos(autor_uid,nino_id,id)';

  /// DDL de `alertas_pendientes`, compartido por `onCreate` y `onUpgrade`.
  static const String _crearTablaAlertas =
      '''
    CREATE TABLE $tablaAlertas (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      id_infante INTEGER NOT NULL,
      id_evaluacion INTEGER NOT NULL,
      severidad TEXT NOT NULL,
      latitud REAL,
      longitud REAL,
      fecha_creacion TEXT NOT NULL,
      estado TEXT NOT NULL DEFAULT 'PENDIENTE',
      mensaje TEXT NOT NULL,
      fecha_envio TEXT,
      autor_uid TEXT,
      FOREIGN KEY (id_infante) REFERENCES $tablaNinos (id) ON DELETE CASCADE,
      FOREIGN KEY (id_evaluacion) REFERENCES $tablaEvaluaciones (id)
        ON DELETE CASCADE
    )
  ''';

  /// DDL del estado de sincronización por cuenta. Una fila por UID con la
  /// última operación que Firestore confirmó con escrituras reales.
  static const String _crearTablaEstadoSync =
      '''
    CREATE TABLE $tablaEstadoSync (
      autor_uid TEXT PRIMARY KEY,
      ultima_subida_confirmada TEXT,
      updated_at TEXT NOT NULL
    )
  ''';

  /// DDL de las remisiones mínimas de evaluaciones entre cuentas.
  static const String _crearTablaRemisiones =
      '''
    CREATE TABLE $tablaRemisiones (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      uuid TEXT NOT NULL UNIQUE,
      evaluacion_uuid TEXT NOT NULL,
      nino_uuid TEXT NOT NULL,
      emisor_uid TEXT NOT NULL,
      receptor_uid TEXT NOT NULL,
      emisor_nombre TEXT,
      receptor_nombre TEXT,
      estado TEXT NOT NULL DEFAULT 'PENDIENTE',
      creada_en TEXT NOT NULL,
      confirmada_en TEXT,
      confirmada_por TEXT,
      confirmada_por_nombre TEXT,
      sincronizada INTEGER NOT NULL DEFAULT 0,
      actualizada_en TEXT,
      rechazo_motivo TEXT,
      nino_nombre TEXT NOT NULL,
      comunidad TEXT NOT NULL,
      fecha_evaluacion TEXT NOT NULL,
      edad_meses INTEGER,
      peso_kg REAL,
      talla_cm REAL,
      muac_cm REAL,
      edema INTEGER,
      clasificacion TEXT,
      color TEXT,
      observacion TEXT,
      lat REAL,
      lng REAL,
      origen TEXT
    )
  ''';

  static const String _crearIndiceRemisionEvaluacion =
      'CREATE INDEX idx_remision_evaluacion ON $tablaRemisiones '
      '(evaluacion_uuid)';
  static const String _crearIndiceRemisionEmisor =
      'CREATE INDEX idx_remision_emisor ON $tablaRemisiones '
      '(emisor_uid, sincronizada)';
  static const String _crearIndiceRemisionReceptor =
      'CREATE INDEX idx_remision_receptor ON $tablaRemisiones '
      '(receptor_uid, estado)';

  /// Caché local del directorio de receptores habilitados para funcionar sin
  /// red. `institucion` queda vacía solo en filas anteriores al directorio.
  static const String _crearTablaReceptores =
      '''
    CREATE TABLE $tablaReceptores (
      uid TEXT PRIMARY KEY,
      nombre TEXT NOT NULL,
      institucion TEXT NOT NULL DEFAULT '',
      cargo TEXT,
      municipio TEXT,
      activo INTEGER NOT NULL DEFAULT 1,
      actualizado_en TEXT NOT NULL
    )
  ''';

  /// DDL de la referencia Peso/Talla (LMS), compartido por `onCreate` y v7.
  static const String _crearTablaReferencias =
      '''
    CREATE TABLE $tablaReferencias (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sexo TEXT NOT NULL,
      talla_cm REAL NOT NULL,
      tipo TEXT NOT NULL DEFAULT 'L',
      l REAL NOT NULL,
      m REAL NOT NULL,
      s REAL NOT NULL,
      UNIQUE (sexo, tipo, talla_cm)
    )
  ''';

  static const String _crearIndiceReferenciasPt =
      'CREATE INDEX idx_ref_pt_lookup ON $tablaReferencias '
      '(sexo, tipo, talla_cm)';

  /// DDL de la referencia por edad (LMS), compartido por `onCreate` y v4.
  static const String _crearTablaReferenciasEdad =
      '''
    CREATE TABLE $tablaReferenciasEdad (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      indice TEXT NOT NULL,
      sexo TEXT NOT NULL,
      edad_meses INTEGER NOT NULL,
      l REAL NOT NULL,
      m REAL NOT NULL,
      s REAL NOT NULL,
      UNIQUE (indice, sexo, edad_meses)
    )
  ''';

  /// DDL de las curvas de referencia (percentiles), compartido por `onCreate`
  /// y la migración v6.
  static const String _crearTablaCurvasReferencia =
      '''
    CREATE TABLE $tablaCurvasReferencia (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      indice TEXT NOT NULL,
      sexo TEXT NOT NULL,
      edad_meses INTEGER NOT NULL,
      p3 REAL NOT NULL,
      p50 REAL NOT NULL,
      p97 REAL NOT NULL,
      UNIQUE (indice, sexo, edad_meses)
    )
  ''';

  /// Índice que resuelve la consulta del gráfico (índice + sexo + edad).
  static const String _crearIndiceCurvaLookup =
      'CREATE INDEX idx_curva_lookup ON $tablaCurvasReferencia '
      '(indice, sexo, edad_meses)';

  /// Siembra las curvas oficiales en [batch].
  ///
  /// Lo usan `onCreate` y el bloque `oldVersion < 6` de [_onUpgrade] para que
  /// no existan dos copias del seed.
  static void seedCurvasOms(Batch batch) {
    for (final curva in curvasReferenciaOms) {
      batch.insert(tablaCurvasReferencia, curva.toMap());
    }
  }

  /// Curvas oficiales P3/P50/P97 (percentiles 3, 50 y 97) del módulo 1.
  ///
  /// Se derivan de los parámetros LMS oficiales de la OMS con
  /// `X = M * (1 + L*S*z)^(1/L)`, con z = ±1.88079 para P3/P97. Se guardan
  /// una fila por mes de control (0, 3, 6, 9, 12, 18, 24, 36, 48 y 60) para
  /// que el gráfico de evolución no dependa de internet ni de un asset.
  ///
  /// Generadas por `tool/generar_referencias_who.py`; no editar a mano.
  static const List<CurvaReferencia> curvasReferenciaOms = [
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 0,
      p3: 46.32365948,
      p50: 49.8842,
      p97: 53.44474052,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 3,
      p3: 57.58417368,
      p50: 61.4292,
      p97: 65.27422632,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 6,
      p3: 63.598162,
      p50: 67.6236,
      p97: 71.649038,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 9,
      p3: 67.74958269,
      p50: 71.9687,
      p97: 76.18781731,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 12,
      p3: 71.27958327,
      p50: 75.7488,
      p97: 80.21801673,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 18,
      p3: 77.18570542,
      p50: 82.2587,
      p97: 87.33169458,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 24,
      p3: 81.36997154,
      p50: 87.1161,
      p97: 92.86222846,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 36,
      p3: 89.11158348,
      p50: 96.0835,
      p97: 103.0554165,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 48,
      p3: 95.43914796,
      p50: 103.3273,
      p97: 111.215452,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'M',
      edadMeses: 60,
      p3: 101.2484384,
      p50: 109.9638,
      p97: 118.6791616,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 0,
      p3: 45.64434983,
      p50: 49.1477,
      p97: 52.65105017,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 3,
      p3: 55.8437127,
      p50: 59.8029,
      p97: 63.7620873,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 6,
      p3: 61.4684537,
      p50: 65.7311,
      p97: 69.9937463,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 9,
      p3: 65.59998762,
      p50: 70.1435,
      p97: 74.68701238,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 12,
      p3: 69.1719906,
      p50: 74.015,
      p97: 78.8580094,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 18,
      p3: 75.24631941,
      p50: 80.7079,
      p97: 86.16948059,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 24,
      p3: 79.64725065,
      p50: 85.7153,
      p97: 91.78334935,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 36,
      p3: 87.88988352,
      p50: 95.0515,
      p97: 102.2131165,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 48,
      p3: 94.62964539,
      p50: 102.7312,
      p97: 110.8327546,
    ),
    CurvaReferencia(
      indice: 'talla_edad',
      sexo: 'F',
      edadMeses: 60,
      p3: 100.4770591,
      p50: 109.4233,
      p97: 118.3695409,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 0,
      p3: 2.507275484,
      p50: 3.3464,
      p97: 4.349896497,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 3,
      p3: 5.0920117,
      p50: 6.3762,
      p97: 7.916985945,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 6,
      p3: 6.438807244,
      p50: 7.934,
      p97: 9.724323174,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 9,
      p3: 7.239953555,
      p50: 8.9014,
      p97: 10.9021624,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 12,
      p3: 7.845122131,
      p50: 9.6479,
      p97: 11.83272912,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 18,
      p3: 8.870227863,
      p50: 10.9385,
      p97: 13.47658968,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 24,
      p3: 9.804768677,
      p50: 12.1515,
      p97: 15.0694432,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 36,
      p3: 11.44037199,
      p50: 14.3429,
      p97: 18.04628532,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 48,
      p3: 12.90208454,
      p50: 16.3489,
      p97: 20.8519548,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'M',
      edadMeses: 60,
      p3: 14.28797348,
      p50: 18.3366,
      p97: 23.76278192,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 0,
      p3: 2.440286028,
      p50: 3.2322,
      p97: 4.166233846,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 3,
      p3: 4.60547882,
      p50: 5.8458,
      p97: 7.403373223,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 6,
      p3: 5.81185619,
      p50: 7.297,
      p97: 9.198221874,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 9,
      p3: 6.564434397,
      p50: 8.2254,
      p97: 10.38876954,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 12,
      p3: 7.141559474,
      p50: 8.9481,
      p97: 11.33322426,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 18,
      p3: 8.172344441,
      p50: 10.2315,
      p97: 12.99215986,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 24,
      p3: 9.161376884,
      p50: 11.4775,
      p97: 14.61120774,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 36,
      p3: 10.96066915,
      p50: 13.8503,
      p97: 17.83666691,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 48,
      p3: 12.51134689,
      p50: 16.0697,
      p97: 21.12045359,
    ),
    CurvaReferencia(
      indice: 'peso_edad',
      sexo: 'F',
      edadMeses: 60,
      p3: 13.96514219,
      p50: 18.2193,
      p97: 24.43134006,
    ),
  ];

  Future<void> cerrar() async {
    await _db?.close();
    _db = null;
    for (final conexion in _conexionesAnteriores) {
      try {
        await conexion.close();
      } catch (_) {
        // Ya estaba cerrada.
      }
    }
    _conexionesAnteriores.clear();
  }

  Future<void> _onCreate(Database db, int version) async {
    await _gestion(db);
    const batch = <String>[
      _seguimientos,
      _indiceSeguimientos,
      '''
      CREATE TABLE $tablaUsuarios (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        usuario TEXT NOT NULL UNIQUE,
        clave TEXT NOT NULL,
        nombre TEXT NOT NULL
      )
      ''',
      '''
      CREATE TABLE $tablaNinos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombres TEXT NOT NULL,
        apellidos TEXT NOT NULL,
        documento TEXT NOT NULL UNIQUE,
        fecha_nacimiento TEXT NOT NULL,
        sexo TEXT NOT NULL,
        tutor TEXT NOT NULL,
        comunidad TEXT NOT NULL,
        created_at TEXT NOT NULL,
        uuid TEXT,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT,
        autor_uid TEXT,
        origen TEXT
      )
      ''',
      '''
      CREATE TABLE $tablaEvaluaciones (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nino_id INTEGER NOT NULL,
        fecha TEXT NOT NULL,
        edad_meses INTEGER NOT NULL,
        peso_kg REAL NOT NULL,
        talla_cm REAL NOT NULL,
        muac_cm REAL NOT NULL,
        edema INTEGER NOT NULL DEFAULT 0,
        z_peso_talla REAL NOT NULL,
        clasificacion TEXT NOT NULL,
        color TEXT NOT NULL,
        observacion TEXT NOT NULL DEFAULT '',
        control_nutricional TEXT,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        lat REAL,
        lng REAL,
        z_talla_edad REAL,
        z_peso_edad REAL,
        uuid TEXT,
        updated_at TEXT,
        autor_uid TEXT,
        origen TEXT,
        FOREIGN KEY (nino_id) REFERENCES $tablaNinos (id) ON DELETE CASCADE
      )
      ''',
      _crearTablaReferencias,
      'CREATE INDEX idx_eval_nino ON $tablaEvaluaciones (nino_id)',
      _crearIndiceReferenciasPt,
      'CREATE INDEX idx_eval_fecha ON $tablaEvaluaciones (fecha DESC)',
      'CREATE INDEX idx_nino_sync ON $tablaNinos (sincronizado)',
      'CREATE INDEX idx_eval_sync ON $tablaEvaluaciones (sincronizado)',
      'CREATE INDEX idx_nino_autor_sync ON $tablaNinos '
          '(autor_uid, sincronizado)',
      'CREATE INDEX idx_eval_autor_sync ON $tablaEvaluaciones '
          '(autor_uid, sincronizado)',
      'CREATE UNIQUE INDEX idx_nino_uuid ON $tablaNinos (uuid)',
      'CREATE UNIQUE INDEX idx_eval_uuid ON $tablaEvaluaciones (uuid)',
      _crearTablaAlertas,
      'CREATE INDEX idx_alerta_estado ON $tablaAlertas (estado)',
      'CREATE INDEX idx_alerta_fecha ON $tablaAlertas (fecha_creacion DESC)',
      'CREATE INDEX idx_alerta_autor ON $tablaAlertas (autor_uid)',
      _crearTablaReferenciasEdad,
      _crearTablaCurvasReferencia,
      _crearIndiceCurvaLookup,
      _crearTablaEstadoSync,
      _crearTablaRemisiones,
      _crearIndiceRemisionEvaluacion,
      _crearIndiceRemisionEmisor,
      _crearIndiceRemisionReceptor,
      _crearTablaReceptores,
    ];

    for (final sentencia in batch) {
      await db.execute(sentencia);
    }

    // Curvas oficiales del módulo 1: mismo seed que la migración v6.
    final loteCurvas = db.batch();
    seedCurvasOms(loteCurvas);
    await loteCurvas.commit(noResult: true);

    final referencias =
        _referenciasOverride ?? await ReferenciasLoader.cargarDesdeAssets();
    final referenciasEdad =
        _referenciasEdadOverride ??
        await ReferenciasEdadLoader.cargarDesdeAssets();
    await _cargarReferencias(db, referencias);
    await _cargarReferenciasEdad(db, referenciasEdad);

    if (!_omitirSemilla) {
      await _sembrarDemo(db, referencias, referenciasEdad);
    }
  }

  Future<void> _cargarReferencias(
    Database db,
    List<ReferenciaWho> referencias,
  ) async {
    final lote = db.batch();
    for (final referencia in referencias) {
      lote.insert(tablaReferencias, referencia.toMap());
    }
    await lote.commit(noResult: true);
  }

  Future<void> _cargarReferenciasEdad(
    Database db,
    List<ReferenciaEdad> referencias,
  ) async {
    final lote = db.batch();
    for (final referencia in referencias) {
      lote.insert(tablaReferenciasEdad, referencia.toMap());
    }
    await lote.commit(noResult: true);
  }

  Future<void> _sembrarDemo(
    Database db,
    List<ReferenciaWho> referencias,
    List<ReferenciaEdad> referenciasEdad,
  ) async {
    final servicio = NutricionService(
      referencias,
      referenciasEdad: referenciasEdad,
    );
    final hoy = DateTime.now();

    DateTime nacimientoHaceMeses(int meses) =>
        DateTime(hoy.year, hoy.month - meses, 15, 9);
    DateTime haceDias(int dias) => hoy.subtract(Duration(days: dias));

    await db.insert(tablaUsuarios, {
      'usuario': 'promotor',
      'clave': 'demo123',
      'nombre': 'Promotor(a) de Salud',
    });

    final nino1 = Nino(
      nombres: 'José Ángel',
      apellidos: 'Epieyú Uriana',
      documento: 'TI-1001',
      fechaNacimiento: nacimientoHaceMeses(12),
      sexo: 'M',
      tutor: 'María Uriana',
      comunidad: 'Ranchería El Cardón',
    );
    final nino2 = Nino(
      nombres: 'Yuliana Andrea',
      apellidos: 'Ipuana Pushaina',
      documento: 'TI-1002',
      fechaNacimiento: nacimientoHaceMeses(19),
      sexo: 'F',
      tutor: 'Carmen Pushaina',
      comunidad: 'Ranchería Siapana',
    );
    final nino3 = Nino(
      nombres: 'Andrés David',
      apellidos: 'Jusayú González',
      documento: 'TI-1003',
      fechaNacimiento: nacimientoHaceMeses(26),
      sexo: 'M',
      tutor: 'Luis Jusayú',
      comunidad: 'Ranchería Bahía Honda',
    );

    final semillas = <Nino>[nino1, nino2, nino3];
    final ids = <int>[];
    for (final nino in semillas) {
      // La semilla es solo demostrativa: se marca como sincronizada para no
      // subir datos ficticios a Firestore al iniciar sesión por primera vez.
      ids.add(
        await db.insert(tablaNinos, {
          ...nino.toMap(),
          'uuid': generarUuidLocal('nino'),
          'sincronizado': 1,
          'updated_at': hoy.toIso8601String(),
          // La semilla pertenece a la cuenta demo local; nunca se sube y no
          // aparece al iniciar sesión con una cuenta institucional.
          'autor_uid': 'local:promotor',
          'origen': 'semilla-demo',
        }),
      );
    }

    // Caso VERDE: nino de ~11 meses, 75 cm y 9.5 kg (Z ≈ 0.00).
    await _sembrarEvaluacion(
      db: db,
      servicio: servicio,
      nino: nino1.copyWith(id: ids[0]),
      fecha: haceDias(15),
      pesoKg: 9.5,
      tallaCm: 75,
      muacCm: 13.5,
      edema: false,
    );

    // Caso AMARILLO: nina de ~18 meses, 80 cm y 8.7 kg (Z ≈ -1.70).
    await _sembrarEvaluacion(
      db: db,
      servicio: servicio,
      nino: nino2.copyWith(id: ids[1]),
      fecha: haceDias(10),
      pesoKg: 8.7,
      tallaCm: 80,
      muacCm: 12.2,
      edema: false,
    );

    // Caso ROJO por Z: nino de ~24 meses, 85 cm y 8.8 kg (Z ≈ -3.64).
    await _sembrarEvaluacion(
      db: db,
      servicio: servicio,
      nino: nino3.copyWith(id: ids[2]),
      fecha: haceDias(40),
      pesoKg: 8.8,
      tallaCm: 85,
      muacCm: 12.0,
      edema: false,
    );

    // Caso ROJO por edema con Z normal: 86 cm y 12.0 kg (Z ≈ +0.09) + edema.
    await _sembrarEvaluacion(
      db: db,
      servicio: servicio,
      nino: nino3.copyWith(id: ids[2]),
      fecha: haceDias(3),
      pesoKg: 12.0,
      tallaCm: 86,
      muacCm: 12.4,
      edema: true,
    );
  }

  Future<void> _sembrarEvaluacion({
    required Database db,
    required NutricionService servicio,
    required Nino nino,
    required DateTime fecha,
    required double pesoKg,
    required double tallaCm,
    required double muacCm,
    required bool edema,
  }) async {
    final edadMeses = Edad.enMeses(nino.fechaNacimiento, fecha);
    final resultado = servicio.evaluar(
      sexo: nino.sexo,
      edadMeses: edadMeses,
      pesoKg: pesoKg,
      tallaCm: tallaCm,
      muacCm: muacCm,
      edema: edema,
      validarRangos: false,
    );

    await db.insert(tablaEvaluaciones, {
      'nino_id': nino.id,
      'fecha': fecha.toIso8601String(),
      'edad_meses': edadMeses,
      'peso_kg': pesoKg,
      'talla_cm': tallaCm,
      'muac_cm': muacCm,
      'edema': edema ? 1 : 0,
      'z_peso_talla': resultado.zPesoTalla,
      'z_talla_edad': resultado.zTallaEdad,
      'z_peso_edad': resultado.zPesoEdad,
      'clasificacion': resultado.clasificacion.etiqueta,
      'color': resultado.clasificacion.clave,
      'observacion': resultado.observacion,
      'sincronizado': 1,
      'uuid': generarUuidLocal('eval'),
      'updated_at': fecha.toIso8601String(),
      'autor_uid': 'local:promotor',
      'origen': 'semilla-demo',
    });
  }
}
