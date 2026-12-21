import 'package:flutter/foundation.dart';

import '../data/models/alerta_pendiente.dart';
import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../data/repositorio.dart';
import 'conectividad_service.dart';
import 'firestore_almacen.dart';
import 'sincronizacion_strategy.dart';

/// Resultado de un intento de sincronización con Firestore.
class ResultadoSincronizacion {
  const ResultadoSincronizacion({
    required this.exito,
    this.omitido = false,
    this.ninos = 0,
    this.evaluaciones = 0,
    this.movimientos = 0,
    this.alertas = 0,
    this.escriturasConfirmadas = 0,
    this.parcial = false,
    this.ultimaSubidaConfirmada,
    this.detalle,
  });

  /// No se intentó nada (sin sesión, sin red o ya había un envío en curso).
  const ResultadoSincronizacion.omitido(this.detalle)
    : exito = false,
      omitido = true,
      ninos = 0,
      evaluaciones = 0,
      movimientos = 0,
      alertas = 0,
      escriturasConfirmadas = 0,
      parcial = false,
      ultimaSubidaConfirmada = null;

  final bool exito;
  final bool omitido;

  /// Registros confirmados en esta ejecución (no los seleccionados).
  final int ninos;
  final int evaluaciones;
  final int movimientos;
  final int alertas;

  /// Total de escrituras (registros + alertas) que Firestore confirmó.
  final int escriturasConfirmadas;

  /// `true` si un lote se confirmó y otro posterior falló.
  final bool parcial;

  /// Momento de la última escritura confirmada en esta ejecución.
  final DateTime? ultimaSubidaConfirmada;

  final String? detalle;

  int get total => ninos + evaluaciones + movimientos;

  /// Una ejecución vacía no es una subida confirmada.
  bool get huboEscrituras => escriturasConfirmadas > 0;

  @override
  String toString() =>
      'ResultadoSincronizacion(exito=$exito, omitido=$omitido, '
      'ninos=$ninos, evaluaciones=$evaluaciones, alertas=$alertas, '
      'escriturasConfirmadas=$escriturasConfirmadas, parcial=$parcial, '
      'detalle=$detalle)';
}

/// Canal de sincronización con Cloud Firestore.
///
/// Cumple dos papeles:
/// 1. Implementa [SincronizacionStrategy] para poder usarse como alternativa a
///    [SmsIntentStrategy] en [AlertaService] (envía la alerta a la colección
///    global `alertas_criticas`).
/// 2. Ofrece [sincronizar], el envío en lote de los registros locales marcados
///    con `sincronizado = 0` (infantes, evaluaciones y agenda).
///
/// **SQLite sigue siendo la fuente de verdad local.** Esta clase nunca calcula
/// Z-scores ni alimenta la UI: solo copia a la nube lo que ya está persistido.
class FirestoreStrategy implements SincronizacionStrategy {
  FirestoreStrategy({
    required Repositorio repo,
    AlmacenNube? almacen,
    Conectividad? conectividad,
    DateTime Function()? ahora,
    int tamanoLote = 400,
  }) : _repo = repo, // ignore: prefer_initializing_formals
       _almacen = almacen ?? FirestoreAlmacen(),
       _conectividad = conectividad ?? ConectividadPlus(),
       _ahora = ahora ?? DateTime.now,
       _tamanoLote = tamanoLote; // ignore: prefer_initializing_formals

  final Repositorio _repo;
  final AlmacenNube _almacen;
  final Conectividad _conectividad;
  final DateTime Function() _ahora;

  /// Tamaño de bloque usado por la estrategia. Permite probar la confirmación
  /// parcial (primer lote confirmado, segundo fallido) sin esperar 400 filas.
  final int _tamanoLote;

  bool _enCurso = false;

  bool get _haySesionFirebase => _almacen.disponible && _almacen.uid != null;

  /// Sube los registros pendientes **de [autorUid]** en lotes.
  ///
  /// La cuenta se captura al inicio y se usa tanto para construir las rutas
  /// remotas como para filtrar y marcar los registros. Si la sesión cambia
  /// mientras la subida está en curso, los documentos siguen yendo a la ruta de
  /// la cuenta que la inició y la confirmación tardía solo toca sus registros.
  ///
  /// Nunca lanza: cualquier error de red, permisos o configuración se devuelve
  /// como resultado fallido y los datos permanecen en SQLite para el siguiente
  /// intento. Los identificadores son estables, así que reintentar no duplica
  /// documentos en Firestore.
  Future<ResultadoSincronizacion> sincronizar({
    bool forzar = false,
    String? autorUid,
  }) async {
    if (_enCurso) {
      return const ResultadoSincronizacion.omitido(
        'Ya hay una sincronización en curso',
      );
    }
    final uid = autorUid ?? _almacen.uid;
    if (!_almacen.disponible || uid == null || uid.isEmpty) {
      return const ResultadoSincronizacion.omitido(
        'Sin sesión de Firebase: los datos quedan en el dispositivo',
      );
    }
    if (_almacen.uid != uid) {
      return const ResultadoSincronizacion.omitido(
        'La sesión cambió antes de iniciar: no se envió nada',
      );
    }

    if (!forzar) {
      final hayRed = await _conectividad.hayRed();
      if (!hayRed) {
        return const ResultadoSincronizacion.omitido(
          'Sin conexión: los datos quedan en el dispositivo',
        );
      }
    }

    _enCurso = true;
    var ninosConfirmados = 0;
    var evaluacionesConfirmadas = 0;
    var movimientosConfirmados = 0;
    var alertasConfirmadas = 0;
    DateTime? ultimaConfirmada;
    try {
      // Tomar primero la agenda para que las nuevas fichas de este corte
      // queden incluidas en el lote de padres que se confirma antes.
      final agenda = await _repo.agendaPendiente(uid);
      final ninos = await _repo.ninosPendientes(autorUid: uid);
      final evaluaciones = await _repo.evaluacionesPendientes(autorUid: uid);

      if (ninos.isEmpty && evaluaciones.isEmpty && agenda.isEmpty) {
        // Una comprobación sin pendientes no es una subida confirmada.
        return const ResultadoSincronizacion(
          exito: true,
          detalle: 'No hay registros pendientes',
        );
      }

      final momento = _ahora();

      // 1) Infantes primero: una evaluación siempre referencia un infante ya
      //    escrito. Cada bloque confirmado se marca y actualiza la fecha.
      for (final bloque in _lotes(ninos, _tamanoLote)) {
        await _almacen.guardarLote(
          bloque.map((nino) => documentoNino(uid, nino)).toList(),
        );
        await _repo.marcarSincronizados(
          autorUid: uid,
          ninos: bloque.map((nino) => nino.id).whereType<int>(),
          momento: momento,
        );
        await _repo.registrarSubidaConfirmada(autorUid: uid, momento: momento);
        ninosConfirmados += bloque.length;
        ultimaConfirmada = momento;
      }

      // 2) Evaluaciones. Si una evaluación es ROJA, su alerta crítica debe
      //    confirmarse antes de marcarla como sincronizada; así un fallo de la
      //    alerta conserva la evaluación pendiente y se reintenta sin duplicar
      //    (mismos UUID).
      for (final bloque in _lotes(evaluaciones, _tamanoLote)) {
        final documentosEval = bloque
            .map((evaluacion) => documentoEvaluacion(uid, evaluacion))
            .toList();
        final documentosAlerta = bloque
            .where(esCritica)
            .map((evaluacion) => documentoAlertaCritica(uid, evaluacion))
            .toList();

        await _almacen.guardarLote(documentosEval);
        if (documentosAlerta.isNotEmpty) {
          await _almacen.guardarLote(documentosAlerta);
        }
        await _repo.marcarSincronizados(
          autorUid: uid,
          evaluaciones: bloque
              .map((evaluacion) => evaluacion.id)
              .whereType<int>(),
          momento: momento,
        );
        await _repo.registrarSubidaConfirmada(autorUid: uid, momento: momento);
        evaluacionesConfirmadas += bloque.length;
        alertasConfirmadas += documentosAlerta.length;
        ultimaConfirmada = momento;
      }

      for (final lote in _lotes(agenda, _tamanoLote)) {
        if (_almacen.uid != uid) throw StateError('La cuenta cambió.');
        if (lote.any(
          (m) => (m.datos['ninoUuid'] as String?)?.isNotEmpty != true,
        )) {
          throw StateError('Hay una visita sin ficha verificable.');
        }
        await _almacen.guardarLote([
          for (final m in lote)
            DocumentoNube('promotores/$uid/seguimientos/${m.uuid}', m.datos),
        ]);
        await _repo.confirmarAgenda(uid, lote);
        await _repo.registrarSubidaConfirmada(autorUid: uid, momento: momento);
        movimientosConfirmados += lote.length;
        ultimaConfirmada = momento;
      }

      return ResultadoSincronizacion(
        exito: true,
        ninos: ninosConfirmados,
        evaluaciones: evaluacionesConfirmadas,
        movimientos: movimientosConfirmados,
        alertas: alertasConfirmadas,
        escriturasConfirmadas:
            ninosConfirmados +
            evaluacionesConfirmadas +
            alertasConfirmadas +
            movimientosConfirmados,
        ultimaSubidaConfirmada: ultimaConfirmada,
        detalle:
            'Sincronizado: $ninosConfirmados infantes y '
            '$evaluacionesConfirmadas evaluaciones · $movimientosConfirmados movimientos de agenda',
      );
    } catch (error) {
      // Manejo silencioso: la app sigue operando offline y se reintenta al
      // recuperar la conexión o al pulsar el indicador de la nube.
      final parcial =
          ninosConfirmados > 0 ||
          evaluacionesConfirmadas > 0 ||
          movimientosConfirmados > 0;
      debugPrint(
        '[NutriLaGuajira] No se pudo sincronizar con Firestore '
        '(los datos siguen en SQLite): $error',
      );
      return ResultadoSincronizacion(
        exito: false,
        ninos: ninosConfirmados,
        evaluaciones: evaluacionesConfirmadas,
        movimientos: movimientosConfirmados,
        alertas: alertasConfirmadas,
        escriturasConfirmadas:
            ninosConfirmados +
            evaluacionesConfirmadas +
            alertasConfirmadas +
            movimientosConfirmados,
        parcial: parcial,
        ultimaSubidaConfirmada: ultimaConfirmada,
        detalle: parcial
            ? 'Sincronización parcial: se confirmó un lote y falló el '
                  'siguiente; el resto queda pendiente'
            : 'No se pudo sincronizar: $error',
      );
    } finally {
      _enCurso = false;
    }
  }

  /// Divide [elementos] en bloques de [tamano] (mínimo 1).
  static Iterable<List<T>> _lotes<T>(List<T> elementos, int tamano) sync* {
    final paso = tamano < 1 ? 1 : tamano;
    for (var inicio = 0; inicio < elementos.length; inicio += paso) {
      final fin = inicio + paso < elementos.length
          ? inicio + paso
          : elementos.length;
      yield elementos.sublist(inicio, fin);
    }
  }

  /// Implementación de [SincronizacionStrategy]: publica una alerta crítica.
  ///
  /// Se conserva [SmsIntentStrategy] como canal principal de la cola de
  /// alertas; esta estrategia puede seleccionarse explícitamente en el futuro.
  @override
  Future<ResultadoEnvio> enviar(AlertaPendiente alerta) async {
    if (!_haySesionFirebase) {
      return const ResultadoEnvio.fallo(
        'Sin sesión de Firebase: alerta guardada solo en el dispositivo',
      );
    }
    final uid = _almacen.uid!;
    final autor = alerta.autorUid;
    if (autor != null && autor != uid) {
      return const ResultadoEnvio.fallo(
        'La alerta pertenece a otra cuenta: no se envía',
      );
    }
    try {
      await _almacen.guardarLote([documentoAlertaDesdePendiente(uid, alerta)]);
      return const ResultadoEnvio.exito('Alerta enviada a Firestore');
    } catch (error) {
      return ResultadoEnvio.fallo('No se pudo enviar la alerta: $error');
    }
  }

  // -------------------------------------------------------- mapeo de datos

  static bool esCritica(Evaluacion evaluacion) =>
      evaluacion.color.toLowerCase() == 'rojo';

  static String idDocumento(String? uuid, int? idLocal, String prefijo) {
    final base = (uuid == null || uuid.trim().isEmpty)
        ? '$prefijo-$idLocal'
        : uuid.trim();
    return base
        .replaceAll(RegExp(r'[/\\]'), '_')
        .replaceAll(RegExp(r'[^A-Za-z0-9_.\-]'), '_');
  }

  static DocumentoNube documentoNino(String uid, Nino nino) {
    final id = idDocumento(nino.uuid, nino.id, 'nino');
    return DocumentoNube('promotores/$uid/ninos/$id', {
      'idLocal': nino.id,
      'uuid': id,
      'nombres': nino.nombres,
      'apellidos': nino.apellidos,
      'documento': nino.documento,
      'fechaNacimiento': nino.fechaNacimiento,
      'sexo': nino.sexo,
      'tutor': nino.tutor,
      'comunidad': nino.comunidad,
      'createdAt': nino.createdAt ?? nino.fechaNacimiento,
      'actualizadoEnLocal': (nino.updatedAt ?? DateTime.now())
          .toIso8601String(),
      'promotorUid': uid,
      if (nino.autorUid != null) 'autorUid': nino.autorUid,
      'origen': 'nutrilaguajira-movil',
    });
  }

  static DocumentoNube documentoEvaluacion(String uid, Evaluacion evaluacion) {
    final id = idDocumento(evaluacion.uuid, evaluacion.id, 'eval');
    final ninoUuid = idDocumento(
      evaluacion.ninoUuid,
      evaluacion.ninoId,
      'nino',
    );
    return DocumentoNube('promotores/$uid/evaluaciones/$id', {
      'idLocal': evaluacion.id,
      'uuid': id,
      'ninoUuid': ninoUuid,
      if (evaluacion.ninoNombre != null) 'ninoNombre': evaluacion.ninoNombre,
      if (evaluacion.comunidad != null) 'comunidad': evaluacion.comunidad,
      'fecha': evaluacion.fecha,
      'edadMeses': evaluacion.edadMeses,
      'pesoKg': evaluacion.pesoKg,
      'tallaCm': evaluacion.tallaCm,
      'muacCm': evaluacion.muacCm,
      'edema': evaluacion.edema,
      'zPesoTalla': evaluacion.zPesoTalla,
      if (evaluacion.zTallaEdad != null) 'zTallaEdad': evaluacion.zTallaEdad,
      if (evaluacion.zPesoEdad != null) 'zPesoEdad': evaluacion.zPesoEdad,
      'clasificacion': evaluacion.clasificacion,
      'color': evaluacion.color,
      'observacion': evaluacion.observacion,
      if (evaluacion.control != null)
        'controlNutricional': evaluacion.control!.json,
      if (evaluacion.lat != null) 'lat': evaluacion.lat,
      if (evaluacion.lng != null) 'lng': evaluacion.lng,
      'alertaCritica': esCritica(evaluacion),
      'actualizadoEnLocal': (evaluacion.updatedAt ?? DateTime.now())
          .toIso8601String(),
      'promotorUid': uid,
      if (evaluacion.autorUid != null) 'autorUid': evaluacion.autorUid,
      'origen': 'nutrilaguajira-movil',
    });
  }

  static DocumentoNube documentoAlertaCritica(
    String uid,
    Evaluacion evaluacion,
  ) {
    final idEvaluacion = idDocumento(evaluacion.uuid, evaluacion.id, 'eval');
    final ninoUuid = idDocumento(
      evaluacion.ninoUuid,
      evaluacion.ninoId,
      'nino',
    );
    return DocumentoNube('alertas_criticas/${uid}_$idEvaluacion', {
      'promotorUid': uid,
      if (evaluacion.autorUid != null) 'autorUid': evaluacion.autorUid,
      'ninoUuid': ninoUuid,
      if (evaluacion.ninoNombre != null) 'ninoNombre': evaluacion.ninoNombre,
      if (evaluacion.comunidad != null) 'comunidad': evaluacion.comunidad,
      'evaluacionUuid': idEvaluacion,
      'severidad': 'ROJO',
      'clasificacion': evaluacion.clasificacion,
      'color': evaluacion.color,
      'fecha': evaluacion.fecha,
      'edadMeses': evaluacion.edadMeses,
      'pesoKg': evaluacion.pesoKg,
      'tallaCm': evaluacion.tallaCm,
      'muacCm': evaluacion.muacCm,
      'edema': evaluacion.edema,
      if (evaluacion.lat != null) 'lat': evaluacion.lat,
      if (evaluacion.lng != null) 'lng': evaluacion.lng,
      'atendida': false,
      'origen': 'nutrilaguajira-movil',
    });
  }

  static DocumentoNube documentoAlertaDesdePendiente(
    String uid,
    AlertaPendiente alerta,
  ) {
    final id = '${uid}_alerta_${alerta.id ?? alerta.idEvaluacion}';
    return DocumentoNube('alertas_criticas/$id', {
      'promotorUid': uid,
      if (alerta.autorUid != null) 'autorUid': alerta.autorUid,
      'evaluacionIdLocal': alerta.idEvaluacion,
      'infanteIdLocal': alerta.idInfante,
      'severidad': alerta.severidad,
      'mensaje': alerta.mensaje,
      'fecha': alerta.fechaCreacion,
      if (alerta.latitud != null) 'lat': alerta.latitud,
      if (alerta.longitud != null) 'lng': alerta.longitud,
      'atendida': false,
      'origen': 'alerta_sms',
    });
  }
}
