import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositorio.dart';
import 'conectividad_service.dart';
import 'firestore_strategy.dart';

/// Confirmación del servidor sobre los datos de la cuenta activa (S3).
///
/// Un `bool` no alcanza: hay que distinguir «nunca se habló con la nube» de
/// «el servidor respondió y no había nada nuevo». Por eso la lectura remota es
/// un estado explícito de tres valores y la tarjeta nunca deduce la copia
/// remota solo de `pendientes == 0`.
enum LecturaRemota {
  /// La cuenta no tiene ninguna confirmación del servidor en este teléfono.
  sinLectura,

  /// Se intentó leer o subir y el servidor no confirmó (error, caché o fallo
  /// de red).
  noConfirmada,

  /// El servidor confirmó una lectura o una subida de la cuenta activa.
  ///
  /// También cubre una lectura confirmada que no trajo fichas nuevas: el
  /// servidor respondió, aunque el resultado esté vacío.
  confirmada,
}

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
    this.lecturaRemota = LecturaRemota.sinLectura,
    this.mensaje,
  });

  final bool enLinea;
  final bool sincronizando;

  /// Infantes, evaluaciones y agenda de la cuenta activa con `sincronizado = 0`.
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

  /// Última confirmación del servidor para esta cuenta.
  ///
  /// Es independiente de [ultimaSubidaConfirmada]: una cuenta recuperada en un
  /// teléfono nuevo puede tener lectura confirmada y ninguna subida propia.
  final LecturaRemota lecturaRemota;

  final String? mensaje;

  /// `true` si no hay registros locales pendientes de subir.
  ///
  /// No implica que exista una copia remota confirmada: para eso está
  /// [lecturaRemota].
  bool get todoSincronizado => pendientes == 0;

  EstadoSync copyWith({
    bool? enLinea,
    bool? sincronizando,
    int? pendientes,
    int? fichasHeredadas,
    DateTime? ultimaSubidaConfirmada,
    LecturaRemota? lecturaRemota,
    String? mensaje,
  }) => EstadoSync(
    enLinea: enLinea ?? this.enLinea,
    sincronizando: sincronizando ?? this.sincronizando,
    pendientes: pendientes ?? this.pendientes,
    fichasHeredadas: fichasHeredadas ?? this.fichasHeredadas,
    ultimaSubidaConfirmada:
        ultimaSubidaConfirmada ?? this.ultimaSubidaConfirmada,
    lecturaRemota: lecturaRemota ?? this.lecturaRemota,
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
  String? _agendaEnEspera;

  /// Si se guardó durante una subida, su lote pudo haberse tomado ya.
  /// Varias ediciones en ese intervalo necesitan una sola pasada adicional.
  void agendaModificada(String uid) {
    if (uid != _autorUid || uid.startsWith('local:')) return;
    if (_enCurso) {
      _agendaEnEspera = uid;
    } else {
      unawaited(solicitarSincronizacion());
    }
  }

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
  /// nunca muestre pendientes, una fecha o una lectura remota que no
  /// pertenecen al usuario actual.
  Future<void> cambiarCuenta(String? autorUid) async {
    _autorUid = autorUid;
    estado.value = EstadoSync(
      enLinea: estado.value.enLinea,
      sincronizando: estado.value.sincronizando,
    );
    await refrescar();
  }

  /// Publica el resultado de la última lectura del historial en la nube.
  ///
  /// Lo usa la recuperación explícita: [confirmada] solo es `true` si
  /// Firestore respondió desde el servidor, y [mensaje] es el texto que ve el
  /// promotor en el panel (S6). Tanto la lectura como su mensaje se ignoran si
  /// la cuenta cambió, porque la confirmación pertenece a la cuenta que leyó
  /// (S8).
  void registrarLecturaRemota({
    required String autorUid,
    required bool confirmada,
    String? mensaje,
  }) {
    if (autorUid != _autorUid) return;
    estado.value = estado.value.copyWith(
      lecturaRemota: confirmada
          ? LecturaRemota.confirmada
          : LecturaRemota.noConfirmada,
      mensaje: mensaje,
    );
  }

  Future<void> detener() async {
    await _suscripcion?.cancel();
    _suscripcion = null;
    _iniciado = false;
    _enCurso = false;
    _agendaEnEspera = null;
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
        lecturaRemota: actual.lecturaRemota,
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
      lecturaRemota: actual.lecturaRemota,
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
        final falloDeRed = !resultado.exito && !resultado.omitido;
        final bool enLinea;
        if (falloDeRed) {
          // La radio puede decir «hay red» y Firestore no responder: el intento
          // fallido es la única evidencia real de que no hay alcance (S5).
          enLinea = false;
        } else if (resultado.omitido) {
          enLinea = await _conectividad.hayRed();
        } else {
          enLinea = true;
        }
        estado.value = EstadoSync(
          enLinea: enLinea,
          sincronizando: false,
          pendientes: vigente.pendientes,
          fichasHeredadas: vigente.fichasHeredadas,
          // Se relee de SQLite; una ejecución vacía o fallida conserva la
          // fecha anterior porque la estrategia no la reescribió.
          ultimaSubidaConfirmada: vigente.ultimaSubidaConfirmada,
          lecturaRemota: _lecturaTrasSincronizar(
            vigente.lecturaRemota,
            resultado,
          ),
          mensaje: resultado.detalle,
        );
      }
      return resultado;
    } catch (error) {
      // Defensa extra: la estrategia ya captura sus errores.
      debugPrint('[NutriLaGuajira] Sincronización inesperada: $error');
      if (uid == _autorUid) {
        estado.value = EstadoSync(
          enLinea: false,
          sincronizando: false,
          pendientes: estado.value.pendientes,
          fichasHeredadas: estado.value.fichasHeredadas,
          ultimaSubidaConfirmada: estado.value.ultimaSubidaConfirmada,
          lecturaRemota: LecturaRemota.noConfirmada,
          mensaje: 'No se pudo sincronizar',
        );
      }
      return null;
    } finally {
      _enCurso = false;
      final espera = _agendaEnEspera;
      _agendaEnEspera = null;
      if (espera != null && espera == _autorUid) {
        unawaited(solicitarSincronizacion());
      }
    }
  }

  /// Lectura remota que deja un intento de sincronización.
  ///
  /// Solo una subida con escrituras confirmadas prueba que el servidor tiene
  /// la copia; una ejecución vacía no toca la nube y no se atribuye.
  static LecturaRemota _lecturaTrasSincronizar(
    LecturaRemota anterior,
    ResultadoSincronizacion resultado,
  ) {
    if (resultado.exito) {
      return resultado.huboEscrituras ? LecturaRemota.confirmada : anterior;
    }
    return resultado.omitido ? anterior : LecturaRemota.noConfirmada;
  }
}
