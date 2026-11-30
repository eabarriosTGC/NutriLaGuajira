import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../data/models/remision.dart';
import '../data/repositorio.dart';
import 'firebase_auth_service.dart';
import 'firestore_almacen.dart';
import 'firestore_strategy.dart';
import 'uuid_local.dart';

/// Contrato de persistencia remota para remisiones. Se abstrae para probar la
/// cola offline, los reintentos y la confirmación sin emulador.
abstract class AlmacenRemisiones {
  bool get disponible;
  String? get uid;

  Future<Remision> crearOActualizar(Remision remision);
  Future<List<Remision>> leerAsignadas(String receptorUid);
  Future<List<Remision>> leerEmitidas(String emisorUid);

  /// Asegura que la evaluación esté en
  /// `promotores/{uid}/evaluaciones/{evaluacionUuid}` antes de publicar la
  /// remisión (S2.4). Debe ser idempotente por UUID y lanzar una excepción si
  /// no pudo confirmarse la escritura.
  Future<void> asegurarEvaluacion(Evaluacion evaluacion);

  /// Confirma la recepción. La fecha del acuse la resuelve el **servidor**
  /// (`FieldValue.serverTimestamp()`, exigido por las reglas como
  /// `request.time`): no se acepta una fecha del reloj del teléfono.
  Future<Remision> confirmarRecibida({
    required String uuid,
    required String receptorUid,
    required String receptorNombre,
  });
  Future<List<ReceptorHabilitado>> leerReceptores();
}

/// Implementación real con el SDK autenticado. Nunca usa Admin SDK.
class FirestoreAlmacenRemisiones implements AlmacenRemisiones {
  FirestoreAlmacenRemisiones({
    FirebaseFirestore? firestore,
    FirebaseAuthService? auth,
    AlmacenNube? escrituras,
  }) : _firestoreInyectado = firestore,
       _auth = auth ?? FirebaseAuthService.instance,
       _escrituras =
           escrituras ?? FirestoreAlmacen(firestore: firestore, auth: auth);

  final FirebaseFirestore? _firestoreInyectado;
  final FirebaseAuthService _auth;

  /// Camino de escritura compartido con el sync masivo: mismo `set(merge:
  /// true)` por UUID, así reintentar no duplica documentos.
  final AlmacenNube _escrituras;

  FirebaseFirestore get _firestore =>
      _firestoreInyectado ?? FirebaseFirestore.instance;

  @override
  bool get disponible => _auth.disponible && _auth.autenticadoEnFirebase;

  @override
  String? get uid => _auth.autenticadoEnFirebase ? _auth.uid : null;

  @override
  Future<Remision> crearOActualizar(Remision remision) async {
    final doc = _firestore.collection('remisiones').doc(remision.uuid);
    try {
      await doc.set(
        remision.copyWith(sincronizada: true).toFirestore(),
        SetOptions(merge: true),
      );
      return remision.copyWith(sincronizada: true);
    } on FirebaseException catch (error) {
      // Si la remisión ya está RECIBIDA, las reglas impiden reescribirla. Se
      // lee el estado confirmado para que la subida tardía no borre el acuse.
      if (error.code == 'permission-denied') {
        final snapshot = await doc.get();
        if (snapshot.exists) {
          return Remision.fromFirestore(
            snapshot.id,
            snapshot.data() ?? const <String, dynamic>{},
          );
        }
      }
      rethrow;
    }
  }

  @override
  Future<List<Remision>> leerAsignadas(String receptorUid) async {
    final snapshot = await _firestore
        .collection('remisiones')
        .where('receptorUid', isEqualTo: receptorUid)
        .get(const GetOptions(source: Source.server));
    final remisiones = snapshot.docs
        .map((doc) => Remision.fromFirestore(doc.id, doc.data()))
        .toList();
    remisiones.sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
    return remisiones;
  }

  @override
  Future<List<Remision>> leerEmitidas(String emisorUid) async {
    final snapshot = await _firestore
        .collection('remisiones')
        .where('emisorUid', isEqualTo: emisorUid)
        .get(const GetOptions(source: Source.server));
    final remisiones = snapshot.docs
        .map((doc) => Remision.fromFirestore(doc.id, doc.data()))
        .toList();
    remisiones.sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
    return remisiones;
  }

  @override
  Future<void> asegurarEvaluacion(Evaluacion evaluacion) async {
    final uid = this.uid;
    if (uid == null) {
      throw StateError('Sin sesión Firebase: no se puede subir la evaluación.');
    }
    final documentos = <DocumentoNube>[
      FirestoreStrategy.documentoEvaluacion(uid, evaluacion),
    ];
    // El sync masivo confirma la alerta crítica de una evaluación ROJA junto
    // con la evaluación; aquí se respeta ese mismo invariante para que marcar
    // la evaluación como sincronizada no deje la alerta sin enviar.
    if (FirestoreStrategy.esCritica(evaluacion)) {
      documentos.add(FirestoreStrategy.documentoAlertaCritica(uid, evaluacion));
    }
    await _escrituras.guardarLote(documentos);
  }

  @override
  Future<Remision> confirmarRecibida({
    required String uuid,
    required String receptorUid,
    required String receptorNombre,
  }) async {
    final doc = _firestore.collection('remisiones').doc(uuid);
    await _firestore.runTransaction<void>((txn) async {
      final snapshot = await txn.get(doc);
      if (!snapshot.exists) {
        throw StateError('La remisión no existe en el servidor.');
      }
      final datos = snapshot.data() ?? const <String, dynamic>{};
      if (datos['receptorUid'] != receptorUid) {
        throw StateError('La remisión no está asignada a esta cuenta.');
      }
      if (datos['estado'] == EstadoRemision.recibida.clave) {
        return;
      }
      // Las reglas exigen `confirmadaEn == request.time`: solo el sello del
      // servidor cumple ese contrato. El reloj del teléfono no se usa.
      txn.update(doc, <String, Object?>{
        'estado': EstadoRemision.recibida.clave,
        'confirmadaPor': receptorUid,
        'confirmadaPorNombre': receptorNombre,
        'confirmadaEn': FieldValue.serverTimestamp(),
        'actualizadaEn': FieldValue.serverTimestamp(),
      });
    });
    // Se relee el documento para usar la fecha que confirmó el servidor en vez
    // de asumir la hora del teléfono.
    final confirmada = await doc.get(const GetOptions(source: Source.server));
    if (!confirmada.exists) {
      throw StateError('La remisión no existe en el servidor.');
    }
    return Remision.fromFirestore(
      confirmada.id,
      confirmada.data() ?? const <String, dynamic>{},
    );
  }

  @override
  Future<List<ReceptorHabilitado>> leerReceptores() async {
    final snapshot = await _firestore
        .collection('receptores')
        .where('activo', isEqualTo: true)
        .get(const GetOptions(source: Source.server));
    final receptores = snapshot.docs
        .map((doc) => ReceptorHabilitado.fromFirestore(doc.id, doc.data()))
        .toList();
    receptores.sort(
      (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
    );
    return receptores;
  }
}

/// Resultado de una operación de remisiones.
class ResultadoRemisiones {
  const ResultadoRemisiones({
    required this.exito,
    required this.detalle,
    this.omitido = false,
    this.errorRecuperable = false,
    this.enviadas = 0,
    this.confirmadas = 0,
    this.actualizadas = 0,
    this.pendientes = 0,
    this.remision,
  });

  final bool exito;
  final bool omitido;
  final bool errorRecuperable;
  final int enviadas;
  final int confirmadas;
  final int actualizadas;
  final int pendientes;
  final Remision? remision;
  final String detalle;
}

/// Orquesta la remisión offline-first de una evaluación.
class RemisionService {
  RemisionService({
    required Repositorio repo,
    AlmacenRemisiones? almacen,
    DateTime Function()? ahora,
  }) : _repo = repo, // ignore: prefer_initializing_formals
       _almacen =
           almacen ??
           FirestoreAlmacenRemisiones(), // ignore: prefer_initializing_formals
       _ahora = ahora ?? DateTime.now;

  final Repositorio _repo;
  final AlmacenRemisiones _almacen;
  final DateTime Function() _ahora;

  bool get _sesionFirebase => _almacen.disponible && _almacen.uid != null;

  /// Crea la remisión local y, si hay sesión, intenta enviarla.
  Future<ResultadoRemisiones> crearRemision({
    required Evaluacion evaluacion,
    required Nino nino,
    required ReceptorHabilitado receptor,
    required String emisorUid,
    String? emisorNombre,
    String? origen,
  }) async {
    final evaluacionUuid = evaluacion.uuid;
    final ninoUuid = nino.uuid;
    if (evaluacionUuid == null || ninoUuid == null) {
      throw StateError('La evaluación o la ficha no tienen UUID estable.');
    }
    if (evaluacion.autorUid != emisorUid ||
        (nino.autorUid != null && nino.autorUid != emisorUid)) {
      throw StateError('Solo el autor puede remitir esta evaluación.');
    }
    if (receptor.uid == emisorUid) {
      throw StateError('No se puede remitir una evaluación a la misma cuenta.');
    }
    final momento = _ahora();
    final remision = Remision(
      uuid: generarUuidLocal('remision'),
      evaluacionUuid: evaluacionUuid,
      ninoUuid: ninoUuid,
      emisorUid: emisorUid,
      receptorUid: receptor.uid,
      emisorNombre: emisorNombre,
      receptorNombre: receptor.nombre,
      estado: EstadoRemision.pendiente,
      creadaEn: momento,
      sincronizada: false,
      actualizadaEn: momento,
      ninoNombre: nino.nombreCompleto,
      comunidad: nino.comunidad,
      fechaEvaluacion: evaluacion.fecha,
      edadMeses: evaluacion.edadMeses,
      pesoKg: evaluacion.pesoKg,
      tallaCm: evaluacion.tallaCm,
      muacCm: evaluacion.muacCm,
      edema: evaluacion.edema,
      clasificacion: evaluacion.clasificacion,
      color: evaluacion.color,
      observacion: evaluacion.observacion,
      lat: evaluacion.lat,
      lng: evaluacion.lng,
      origen: origen ?? evaluacion.origen,
    );
    await _repo.insertarRemision(remision);

    if (!_puedeEnviarComo(emisorUid)) {
      return ResultadoRemisiones(
        exito: true,
        errorRecuperable: true,
        pendientes: 1,
        remision: remision,
        detalle:
            'Remisión guardada en este teléfono. Se enviará al recuperar '
            'conexión.',
      );
    }

    // S2.4/S2.5 — orden de publicación e idempotencia:
    //   1) el borrador local se inserta primero con UUID estable;
    //   2) se asegura `promotores/{uid}/evaluaciones/{uuid}` (idempotente por
    //      UUID: si ya estaba marcada como sincronizada, no se resube);
    //   3) solo entonces se publica `remisiones/{uuid}`, que las reglas
    //      rechazan si la evaluación todavía no está en el servidor;
    //   4) el estado local se fusiona con la respuesta del servidor.
    // Un corte entre (2) y (3) se recupera publicando solo la remisión; uno
    // entre (3) y (4) se reconcilia por UUID en [enviarPendientesEmisor].
    final bloqueo = await _asegurarEvaluacionEnServidor(remision, emisorUid);
    if (bloqueo != null) {
      return ResultadoRemisiones(
        exito: true,
        errorRecuperable: true,
        pendientes: 1,
        remision: remision,
        detalle:
            'Remisión guardada en este teléfono: $bloqueo. Se enviará cuando '
            'la evaluación esté en el servidor.',
      );
    }

    try {
      final remota = await _almacen.crearOActualizar(remision);
      final fusionada = await _repo.aplicarRemisionRemota(remota);
      return ResultadoRemisiones(
        exito: true,
        enviadas: 1,
        remision: fusionada,
        detalle: 'Remisión enviada a ${receptor.nombre}.',
      );
    } catch (error) {
      return ResultadoRemisiones(
        exito: true,
        errorRecuperable: true,
        pendientes: 1,
        remision: remision,
        detalle:
            'Remisión guardada localmente. No se pudo enviar todavía: $error',
      );
    }
  }

  /// Asegura que la evaluación de [remision] esté en el servidor.
  ///
  /// Devuelve `null` cuando la remisión se puede publicar y, si no, el motivo
  /// legible. Es idempotente por UUID: una evaluación ya subida (marcada
  /// `sincronizado = 1`) no se reenvía, así un corte entre subirla y publicar
  /// la remisión se recupera en el siguiente intento.
  Future<String?> _asegurarEvaluacionEnServidor(
    Remision remision,
    String emisorUid,
  ) async {
    final pendientes = await _repo.evaluacionesPendientes(
      autorUid: emisorUid,
      uuid: remision.evaluacionUuid,
    );
    if (pendientes.isEmpty) {
      final local = await _repo.evaluacionPorUuid(remision.evaluacionUuid);
      if (local != null && local.sincronizado) return null;
      return 'la evaluación no se puede subir desde esta cuenta';
    }
    final evaluacion = pendientes.single;
    if (evaluacion.ninoUuid == null ||
        evaluacion.ninoUuid != remision.ninoUuid) {
      return 'la evaluación no está vinculada a la ficha de la remisión';
    }
    try {
      await _almacen.asegurarEvaluacion(evaluacion);
    } catch (error) {
      return 'no se pudo subir la evaluación ($error)';
    }
    final momento = _ahora();
    await _repo.marcarSincronizados(
      autorUid: emisorUid,
      evaluaciones: evaluacion.id == null
          ? const <int>[]
          : <int>[evaluacion.id!],
      momento: momento,
    );
    await _repo.registrarSubidaConfirmada(
      autorUid: emisorUid,
      momento: momento,
    );
    return null;
  }

  /// Reintenta las remisiones pendientes del emisor.
  Future<ResultadoRemisiones> enviarPendientesEmisor(String emisorUid) async {
    final pendientes = await _repo.remisionesPendientesEnvio(emisorUid);
    if (pendientes.isEmpty) {
      return const ResultadoRemisiones(
        exito: true,
        detalle: 'No hay remisiones pendientes de envío.',
      );
    }
    if (!_puedeEnviarComo(emisorUid)) {
      return ResultadoRemisiones(
        exito: false,
        omitido: true,
        errorRecuperable: true,
        pendientes: pendientes.length,
        detalle:
            'Sin sesión Firebase de la emisora: las remisiones siguen '
            'guardadas en este teléfono.',
      );
    }

    var enviadas = 0;
    var fallidas = 0;
    Object? ultimoError;

    // Reconciliación por UUID (S2.5): si un intento anterior publicó la
    // remisión y el proceso murió antes de marcar `sincronizada = 1`, se adopta
    // el documento que el servidor ya tiene en vez de volver a escribirlo. Así
    // no se duplica ni se cambia el destinatario de una remisión ya entregada.
    // Si la lectura falla (sin red), se sigue con el envío normal: el UUID es
    // estable y las reglas impiden reescribir identidad y vínculo.
    var remotas = const <String, Remision>{};
    try {
      final leidas = await _almacen.leerEmitidas(emisorUid);
      remotas = <String, Remision>{
        for (final remota in leidas) remota.uuid: remota,
      };
    } catch (_) {
      // Sin lectura no hay reconciliación posible; se conserva el envío.
    }

    for (final remision in pendientes) {
      if (_almacen.uid != emisorUid) {
        return ResultadoRemisiones(
          exito: false,
          omitido: true,
          errorRecuperable: true,
          enviadas: enviadas,
          pendientes: pendientes.length - enviadas,
          detalle:
              'La sesión cambió durante el envío. Las remisiones restantes '
              'siguen pendientes con su autora original.',
        );
      }
      final yaPublicada = remotas[remision.uuid];
      if (yaPublicada != null) {
        await _repo.aplicarRemisionRemota(yaPublicada);
        enviadas++;
        continue;
      }
      final bloqueo = await _asegurarEvaluacionEnServidor(remision, emisorUid);
      if (bloqueo != null) {
        fallidas++;
        ultimoError = bloqueo;
        continue;
      }
      try {
        final remota = await _almacen.crearOActualizar(remision);
        await _repo.aplicarRemisionRemota(remota);
        enviadas++;
      } catch (error) {
        fallidas++;
        ultimoError = error;
      }
    }
    return ResultadoRemisiones(
      exito: fallidas == 0,
      errorRecuperable: fallidas > 0,
      enviadas: enviadas,
      pendientes: fallidas,
      detalle: fallidas == 0
          ? 'Remisiones enviadas: $enviadas.'
          : 'Se enviaron $enviadas y quedaron $fallidas pendientes: '
                '$ultimoError',
    );
  }

  /// Actualiza la bandeja del receptor asignado.
  Future<ResultadoRemisiones> actualizarBandeja(String receptorUid) async {
    if (_almacen.uid != receptorUid || !_sesionFirebase) {
      return const ResultadoRemisiones(
        exito: false,
        omitido: true,
        errorRecuperable: true,
        detalle: 'Sin sesión Firebase del receptor.',
      );
    }
    try {
      final remotas = await _almacen.leerAsignadas(receptorUid);
      var actualizadas = 0;
      for (final remota in remotas) {
        await _repo.aplicarRemisionRemota(remota);
        actualizadas++;
      }
      return ResultadoRemisiones(
        exito: true,
        actualizadas: actualizadas,
        detalle: 'Bandeja actualizada: $actualizadas remisión(es).',
      );
    } catch (error) {
      return ResultadoRemisiones(
        exito: false,
        errorRecuperable: true,
        detalle: 'No se pudo actualizar la bandeja: $error',
      );
    }
  }

  /// Actualiza el estado de las remisiones emitidas por la cuenta activa.
  Future<ResultadoRemisiones> actualizarEmitidas(String emisorUid) async {
    if (_almacen.uid != emisorUid || !_sesionFirebase) {
      return const ResultadoRemisiones(
        exito: false,
        omitido: true,
        errorRecuperable: true,
        detalle: 'Sin sesión Firebase de la emisora.',
      );
    }
    try {
      final remotas = await _almacen.leerEmitidas(emisorUid);
      var actualizadas = 0;
      for (final remota in remotas) {
        await _repo.aplicarRemisionRemota(remota);
        actualizadas++;
      }
      return ResultadoRemisiones(
        exito: true,
        actualizadas: actualizadas,
        detalle: 'Estado de remisiones actualizado: $actualizadas.',
      );
    } catch (error) {
      return ResultadoRemisiones(
        exito: false,
        errorRecuperable: true,
        detalle: 'No se pudo actualizar el estado de las remisiones: $error',
      );
    }
  }

  /// Confirma «Recibida» localmente y, si se puede, en Firestore.
  ///
  /// El acuse local usa el reloj del teléfono solo como **estimación**: la
  /// fecha definitiva la sella el servidor cuando la confirmación se publica,
  /// por eso el valor del servidor reemplaza al local al reconciliar (S2.3).
  Future<ResultadoRemisiones> confirmarRecibida({
    required Remision remision,
    required String receptorUid,
    required String receptorNombre,
  }) async {
    final local = await _repo.confirmarRemisionLocal(
      uuid: remision.uuid,
      receptorUid: receptorUid,
      receptorNombre: receptorNombre,
      // Estimación local hasta que el servidor resuelva la fecha del acuse.
      momento: _ahora(),
    );
    if (local.estado == EstadoRemision.recibida && local.sincronizada) {
      // Ya estaba confirmada en el servidor.
      return ResultadoRemisiones(
        exito: true,
        confirmadas: 0,
        remision: local,
        detalle: 'La remisión ya estaba confirmada.',
      );
    }
    if (_almacen.uid != receptorUid || !_sesionFirebase) {
      return ResultadoRemisiones(
        exito: true,
        errorRecuperable: true,
        pendientes: 1,
        remision: local,
        detalle:
            'Recepción guardada sin conexión con una fecha estimada. Se enviará '
            'al reintentar y el servidor confirmará la fecha.',
      );
    }
    try {
      final remota = await _almacen.confirmarRecibida(
        uuid: local.uuid,
        receptorUid: receptorUid,
        receptorNombre: receptorNombre,
      );
      final fusionada = await _repo.aplicarRemisionRemota(
        remota,
        fechaServidorAutoritativa: true,
      );
      return ResultadoRemisiones(
        exito: true,
        confirmadas: 1,
        remision: fusionada,
        detalle: 'Recepción confirmada.',
      );
    } catch (error) {
      return ResultadoRemisiones(
        exito: true,
        errorRecuperable: true,
        pendientes: 1,
        remision: local,
        detalle:
            'Recepción guardada localmente. No se pudo avisar al servidor: '
            '$error',
      );
    }
  }

  /// Envía confirmaciones guardadas offline.
  Future<ResultadoRemisiones> enviarConfirmacionesPendientes(
    String receptorUid, {
    required String receptorNombre,
  }) async {
    final pendientes = await _repo.remisionesPendientesConfirmacion(
      receptorUid,
    );
    if (pendientes.isEmpty) {
      return const ResultadoRemisiones(
        exito: true,
        detalle: 'No hay confirmaciones pendientes.',
      );
    }
    if (_almacen.uid != receptorUid || !_sesionFirebase) {
      return ResultadoRemisiones(
        exito: false,
        omitido: true,
        errorRecuperable: true,
        pendientes: pendientes.length,
        detalle: 'Sin sesión Firebase del receptor.',
      );
    }
    var confirmadas = 0;
    for (final remision in pendientes) {
      if (_almacen.uid != receptorUid) break;
      try {
        final remota = await _almacen.confirmarRecibida(
          uuid: remision.uuid,
          receptorUid: receptorUid,
          receptorNombre: receptorNombre,
        );
        await _repo.aplicarRemisionRemota(
          remota,
          fechaServidorAutoritativa: true,
        );
        confirmadas++;
      } catch (_) {
        // Se conserva pendiente para el siguiente intento.
      }
    }
    return ResultadoRemisiones(
      exito: confirmadas == pendientes.length,
      errorRecuperable: confirmadas < pendientes.length,
      confirmadas: confirmadas,
      pendientes: pendientes.length - confirmadas,
      detalle: 'Confirmaciones enviadas: $confirmadas.',
    );
  }

  /// Receptores del directorio administrado, con caché local para consultas
  /// sin red. La caché conserva institución, municipio y cargo.
  Future<List<ReceptorHabilitado>> listarReceptores({
    bool actualizar = true,
  }) async {
    if (actualizar && _sesionFirebase) {
      try {
        final remotos = await _almacen.leerReceptores();
        await _repo.guardarReceptores(remotos);
        return remotos;
      } catch (_) {
        // Se usa la caché local.
      }
    }
    return _repo.listarReceptores();
  }

  bool _puedeEnviarComo(String emisorUid) =>
      _sesionFirebase && _almacen.uid == emisorUid;
}
