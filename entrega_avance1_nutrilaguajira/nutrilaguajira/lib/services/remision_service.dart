import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../data/models/remision.dart';
import '../data/repositorio.dart';
import 'firebase_auth_service.dart';
import 'firebase_entorno.dart';
import 'uuid_local.dart';

/// Contrato de persistencia remota para remisiones. Se abstrae para probar la
/// cola offline, los reintentos y la confirmación sin emulador.
abstract class AlmacenRemisiones {
  bool get disponible;
  String? get uid;

  Future<Remision> crearOActualizar(Remision remision);
  Future<List<Remision>> leerAsignadas(String receptorUid);
  Future<List<Remision>> leerEmitidas(String emisorUid);
  Future<Remision> confirmarRecibida({
    required String uuid,
    required String receptorUid,
    required String receptorNombre,
    required DateTime momento,
  });
  Future<void> registrarReceptor({required String uid, required String nombre});
  Future<List<ReceptorHabilitado>> leerReceptores();
}

/// Implementación real con el SDK autenticado. Nunca usa Admin SDK.
class FirestoreAlmacenRemisiones implements AlmacenRemisiones {
  FirestoreAlmacenRemisiones({
    FirebaseFirestore? firestore,
    FirebaseAuthService? auth,
  }) : _firestoreInyectado = firestore,
       _auth = auth ?? FirebaseAuthService.instance;

  final FirebaseFirestore? _firestoreInyectado;
  final FirebaseAuthService _auth;

  FirebaseFirestore get _firestore =>
      _firestoreInyectado ?? FirebaseEntorno.firestore;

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
  Future<Remision> confirmarRecibida({
    required String uuid,
    required String receptorUid,
    required String receptorNombre,
    required DateTime momento,
  }) async {
    final doc = _firestore.collection('remisiones').doc(uuid);
    return _firestore.runTransaction((txn) async {
      final snapshot = await txn.get(doc);
      if (!snapshot.exists) {
        throw StateError('La remisión no existe en el servidor.');
      }
      final datos = snapshot.data() ?? const <String, dynamic>{};
      if (datos['receptorUid'] != receptorUid) {
        throw StateError('La remisión no está asignada a esta cuenta.');
      }
      if (datos['estado'] == EstadoRemision.recibida.clave) {
        return Remision.fromFirestore(snapshot.id, datos);
      }
      final cambios = <String, Object?>{
        'estado': EstadoRemision.recibida.clave,
        'confirmadaPor': receptorUid,
        'confirmadaPorNombre': receptorNombre,
        'confirmadaEn': momento.toIso8601String(),
        'actualizadaEn': momento.toIso8601String(),
      };
      txn.update(doc, cambios);
      return Remision.fromFirestore(snapshot.id, <String, Object?>{
        ...datos,
        ...cambios,
      });
    });
  }

  @override
  Future<void> registrarReceptor({
    required String uid,
    required String nombre,
  }) async {
    await _firestore.collection('receptores').doc(uid).set(<String, Object?>{
      'nombre': nombre,
      'activo': true,
      'actualizadoEn': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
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
  Future<ResultadoRemisiones> confirmarRecibida({
    required Remision remision,
    required String receptorUid,
    required String receptorNombre,
  }) async {
    final local = await _repo.confirmarRemisionLocal(
      uuid: remision.uuid,
      receptorUid: receptorUid,
      receptorNombre: receptorNombre,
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
        detalle: 'Recepción guardada sin conexión. Se enviará al reintentar.',
      );
    }
    try {
      final remota = await _almacen.confirmarRecibida(
        uuid: local.uuid,
        receptorUid: receptorUid,
        receptorNombre: receptorNombre,
        momento: local.confirmadaEn ?? _ahora(),
      );
      final fusionada = await _repo.aplicarRemisionRemota(remota);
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
          momento: remision.confirmadaEn ?? _ahora(),
        );
        await _repo.aplicarRemisionRemota(remota);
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

  /// Habilita la cuenta activa como receptora. Es explícito y mínimo.
  Future<ResultadoRemisiones> registrarReceptorActual({
    required String uid,
    required String nombre,
  }) async {
    if (_almacen.uid != uid || !_sesionFirebase) {
      return const ResultadoRemisiones(
        exito: false,
        omitido: true,
        errorRecuperable: true,
        detalle: 'Sin sesión Firebase para habilitar la recepción.',
      );
    }
    try {
      await _almacen.registrarReceptor(uid: uid, nombre: nombre);
      return const ResultadoRemisiones(
        exito: true,
        detalle: 'Cuenta habilitada para recibir remisiones.',
      );
    } catch (error) {
      return ResultadoRemisiones(
        exito: false,
        errorRecuperable: true,
        detalle: 'No se pudo habilitar la recepción: $error',
      );
    }
  }

  /// Receptores habilitados, con caché local para consultas sin red.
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
