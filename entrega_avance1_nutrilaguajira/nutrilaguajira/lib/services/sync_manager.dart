import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositorio.dart';
import 'conectividad_service.dart';
import 'firestore_strategy.dart';

/// Estado observable de la sincronización, consumido por la pantalla principal.
///
/// Todo lo que se muestra pertenece a **la cuenta activa**. Los registros
/// antiguos sin autor verificable se informan aparte y nunca se suman a
/// [pendientes] ni se envían automáticamente.
@immutable
class EstadoSync {
  const EstadoSync({
    this.enLinea = false,
    this.sincronizando = false,
    this.pendientes = 0,
    this.fichasHeredadas = 0,
    this.ultimaSubidaConfirmada,
    this.mensaje,
  });

  final bool enLinea;
  final bool sincronizando;

  /// Infantes + evaluaciones de la cuenta activa con `sincronizado = 0`.
  final int pendientes;

  /// Fichas heredadas (`autor_uid = NULL`) pendientes de revisión.
  ///
  /// Es el único dato de los registros heredados que ve la cuenta activa. No
  /// se suman a [pendientes] ni se envían automáticamente.
  final int fichasHeredadas;

  /// Alias de compatibilidad con la versión anterior del campo.
  int get pendientesSinAutor => fichasHeredadas;

  /// Última operación de la cuenta con escrituras confirmadas por Firestore.
  ///
  /// `null` significa que esta cuenta nunca confirmó una subida en este
  /// teléfono. No se hereda de otra cuenta ni de una preferencia global.
  final DateTime? ultimaSubidaConfirmada;

  final String? mensaje;

  bool get todoSincronizado => pendientes == 0;

  EstadoSync copyWith({
    bool? enLinea,
    bool? sincronizando,
    int? pendientes,
    int? fichasHeredadas,
    DateTime? ultimaSubidaConfirmada,
    String? mensaje,
  }) => EstadoSync(
    enLinea: enLinea ?? this.enLinea,
    sincronizando: sincronizando ?? this.sincronizando,
    pendientes: pendientes ?? this.pendientes,
    fichasHeredadas: fichasHeredadas ?? this.fichasHeredadas,
    ultimaSubidaConfirmada:
        ultimaSubidaConfirmada ?? this.ultimaSubidaConfirmada,
    mensaje: mensaje ?? this.mensaje,
  );
}

/// Orquesta la sincronización offline-first:
/// - escucha los cambios de conectividad y dispara el envío al recuperar red;
/// - expone el número de registros pendientes de la cuenta activa;
/// - restaura la última subida confirmada desde SQLite al iniciar o cambiar de
///   cuenta;
/// - nunca propaga errores a la UI (se registran y se reintenta después).
class SyncManager {
  SyncManager({
    required FirestoreStrategy estrategia,
    required Repositorio repo,
    Conectividad? conectividad,
  }) : _estrategia = estrategia, // ignore: prefer_initializing_formals
       _repo = repo, // ignore: prefer_initializing_formals
       _conectividad = conectividad ?? ConectividadPlus();

  final FirestoreStrategy _estrategia;
  final Repositorio _repo;
  final Conectividad _conectividad;

  final ValueNotifier<EstadoSync> estado = ValueNotifier(const EstadoSync());

  StreamSubscription<bool>? _suscripcion;
  bool _iniciado = false;
  bool _enCurso = false;

  /// Identidad activa. El login la fija con [iniciar] o [cambiarCuenta].
  String? _autorUid;

  String? get autorUid => _autorUid;

  /// Arranca la escucha de conectividad. Es idempotente y no bloquea la UI.
  Future<void> iniciar({String? autorUid}) async {
    if (autorUid != null) _autorUid = autorUid;
    if (_iniciado) {
      await refrescar();
      return;
    }
    _iniciado = true;

    await refrescar();

    _suscripcion = _conectividad.cambios().listen(
      (hayRed) {
        estado.value = estado.value.copyWith(enLinea: hayRed);
        // Transición offline -> online: se envía lo acumulado.
        if (hayRed) unawaited(solicitarSincronizacion());
      },
      onError: (Object _) {
        // Sin plugin de conectividad: se mantiene el modo offline.
      },
    );

    final hayRed = await _conectividad.hayRed();
    estado.value = estado.value.copyWith(enLinea: hayRed);
    if (hayRed) {
      unawaited(solicitarSincronizacion());
    }
  }

  /// Cambia la cuenta activa sin reiniciar la escucha de conectividad.
  ///
  /// Limpia inmediatamente el estado de la cuenta anterior para que la tarjeta
  /// nunca muestre pendientes o una fecha que no pertenecen al usuario actual.
  Future<void> cambiarCuenta(String? autorUid) async {
    _autorUid = autorUid;
    estado.value = EstadoSync(
      enLinea: estado.value.enLinea,
      sincronizando: estado.value.sincronizando,
    );
    await refrescar();
  }

  Future<void> detener() async {
    await _suscripcion?.cancel();
    _suscripcion = null;
    _iniciado = false;
    _enCurso = false;
    _autorUid = null;
    // No se conserva el estado de la cuenta que cierra sesión.
    estado.value = const EstadoSync();
  }

  /// Recalcula pendientes, registros sin autor y última subida confirmada de
  /// la cuenta activa desde SQLite.
  Future<void> refrescar() async {
    final uid = _autorUid;
    if (uid == null) {
      estado.value = EstadoSync(
        enLinea: estado.value.enLinea,
        sincronizando: estado.value.sincronizando,
      );
      return;
    }
    try {
      final resultados = await Future.wait<Object?>([
        _repo.contarPendientes(autorUid: uid),
        _repo.contarFichasHeredadas(),
        _repo.ultimaSubidaConfirmada(uid),
      ]);
      // La cuenta pudo cambiar mientras se consultaba: no se pisa el estado
      // de la cuenta nueva con resultados de la anterior.
      if (uid != _autorUid) return;
      final actual = estado.value;
      estado.value = EstadoSync(
        enLinea: actual.enLinea,
        sincronizando: actual.sincronizando,
        pendientes: resultados[0]! as int,
        fichasHeredadas: resultados[1]! as int,
        ultimaSubidaConfirmada: resultados[2] as DateTime?,
        mensaje: actual.mensaje,
      );
    } catch (error) {
      debugPrint('[NutriLaGuajira] No se pudo contar pendientes: $error');
    }
  }

  /// Lanza una sincronización (sin esperar al llamador si se usa sin `await`).
  /// Devuelve el resultado o `null` si no hay cuenta o ya había una en curso.
  Future<ResultadoSincronizacion?> solicitarSincronizacion({
    bool forzar = false,
  }) async {
    final uid = _autorUid;
    if (uid == null || _enCurso) return null;
    _enCurso = true;
    final actual = estado.value;
    estado.value = EstadoSync(
      enLinea: actual.enLinea,
      sincronizando: true,
      pendientes: actual.pendientes,
      fichasHeredadas: actual.fichasHeredadas,
      ultimaSubidaConfirmada: actual.ultimaSubidaConfirmada,
      mensaje: actual.mensaje,
    );

    try {
      final resultado = await _estrategia.sincronizar(
        forzar: forzar,
        autorUid: uid,
      );
      // Si la sesión cambió durante la subida, la confirmación es de la cuenta
      // que la inició: no debe modificar la tarjeta de la cuenta nueva.
      if (uid == _autorUid) {
        await refrescar();
        final vigente = estado.value;
        estado.value = EstadoSync(
          enLinea: resultado.omitido
              ? vigente.enLinea
              : (resultado.exito ? true : vigente.enLinea),
          sincronizando: false,
          pendientes: vigente.pendientes,
          fichasHeredadas: vigente.fichasHeredadas,
          // Se relee de SQLite; una ejecución vacía o fallida conserva la
          // fecha anterior porque la estrategia no la reescribió.
          ultimaSubidaConfirmada: vigente.ultimaSubidaConfirmada,
          mensaje: resultado.detalle,
        );
      }
      return resultado;
    } catch (error) {
      // Defensa extra: la estrategia ya captura sus errores.
      debugPrint('[NutriLaGuajira] Sincronización inesperada: $error');
      if (uid == _autorUid) {
        estado.value = EstadoSync(
          enLinea: estado.value.enLinea,
          sincronizando: false,
          pendientes: estado.value.pendientes,
          fichasHeredadas: estado.value.fichasHeredadas,
          ultimaSubidaConfirmada: estado.value.ultimaSubidaConfirmada,
          mensaje: 'No se pudo sincronizar',
        );
      }
      return null;
    } finally {
      _enCurso = false;
    }
  }
}
