import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/models/evaluacion.dart';
import '../data/models/control_nutricional.dart';
import '../data/models/nino.dart';
import '../data/repositorio.dart';
import 'firebase_auth_service.dart';
import 'firebase_entorno.dart';

/// Origen de una página leída desde Firestore.
///
/// La recuperación real solo admite [servidor]. [cache] existe para que un
/// lector inyectado pueda exponer una lectura no confirmada y el servicio la
/// rechace sin escribir en SQLite.
enum OrigenLecturaRemota { servidor, cache }

/// Documento remoto mínimo: id estable del documento + campos.
class DocumentoHistorialRemoto {
  const DocumentoHistorialRemoto({required this.id, required this.datos});

  final String id;
  final Map<String, Object?> datos;
}

/// Página acotada de una colección remota.
class PaginaHistorialRemota {
  const PaginaHistorialRemota({
    required this.documentos,
    required this.cursor,
    required this.tieneMas,
    required this.origen,
  });

  final List<DocumentoHistorialRemoto> documentos;

  /// Cursor opaco que el lector reutiliza para pedir la siguiente página.
  final Object? cursor;
  final bool tieneMas;
  final OrigenLecturaRemota origen;
}

/// Contrato de lectura paginada. Se abstrae para probar la recuperación con
/// dobles y para que el lector real use el SDK autenticado de Firestore.
abstract class LectorHistorialNube {
  bool get disponible;
  String? get uid;

  Future<PaginaHistorialRemota> leerPagina({
    required String rutaColeccion,
    required int limite,
    Object? cursor,
  });
}

/// Lector real: solo servidor (`Source.server`), sin escrituras ni Admin SDK.
class FirestoreLectorHistorial implements LectorHistorialNube {
  FirestoreLectorHistorial({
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
  Future<PaginaHistorialRemota> leerPagina({
    required String rutaColeccion,
    required int limite,
    Object? cursor,
  }) async {
    var consulta = _firestore
        .collection(rutaColeccion)
        .orderBy(FieldPath.documentId)
        .limit(limite);
    final anterior = cursor;
    if (anterior is DocumentSnapshot<Map<String, dynamic>>) {
      consulta = consulta.startAfterDocument(anterior);
    }
    final snapshot = await consulta.get(
      const GetOptions(source: Source.server),
    );
    if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
      throw StateError(
        'Firestore devolvió una lectura sin confirmar. La recuperación exige '
        'confirmación del servidor.',
      );
    }
    final documentos = snapshot.docs
        .map((doc) => DocumentoHistorialRemoto(id: doc.id, datos: doc.data()))
        .toList(growable: false);
    return PaginaHistorialRemota(
      documentos: documentos,
      cursor: snapshot.docs.isEmpty ? cursor : snapshot.docs.last,
      tieneMas: snapshot.docs.length == limite,
      origen: snapshot.metadata.isFromCache
          ? OrigenLecturaRemota.cache
          : OrigenLecturaRemota.servidor,
    );
  }
}

/// Resultado explícito de una recuperación de historial.
class ResultadoRecuperacionHistorial {
  const ResultadoRecuperacionHistorial({
    required this.autorUid,
    required this.exito,
    required this.detalle,
    this.omitido = false,
    this.parcial = false,
    this.desdeServidor = true,
    this.interrumpidoPorSesion = false,
    this.ninosInsertados = 0,
    this.ninosActualizados = 0,
    this.evaluacionesInsertadas = 0,
    this.movimientosInsertados = 0,
    this.evaluacionesActualizadas = 0,
    this.conflictos = const <String>[],
    this.requierenRevision = const <String>[],
  });

  final String? autorUid;
  final bool exito;
  final bool omitido;
  final bool parcial;
  final bool desdeServidor;
  final bool interrumpidoPorSesion;
  final int ninosInsertados;
  final int ninosActualizados;
  final int evaluacionesInsertadas;
  final int movimientosInsertados;
  final int evaluacionesActualizadas;
  final List<String> conflictos;
  final List<String> requierenRevision;
  final String detalle;

  int get ninos => ninosInsertados + ninosActualizados;
  int get evaluaciones => evaluacionesInsertadas + evaluacionesActualizadas;
  int get total => ninos + evaluaciones + movimientosInsertados;

  bool get hayAdvertencias =>
      conflictos.isNotEmpty || requierenRevision.isNotEmpty;
}

/// Recupera el historial de la cuenta Firebase activa hacia SQLite.
///
/// Lee las colecciones propias por páginas. La agenda se aplica en una sola
/// transacción al terminar su lectura. Nunca usa `idLocal` del origen, no crea alertas, no encola
/// subidas, no envía SMS y no modifica la última subida confirmada.
class RecuperacionHistorialService {
  RecuperacionHistorialService({
    required Repositorio repo,
    LectorHistorialNube? lector,
    int tamanoPagina = 50,
  }) : _repo = repo, // ignore: prefer_initializing_formals
       _lector =
           lector ??
           FirestoreLectorHistorial(), // ignore: prefer_initializing_formals
       _tamanoPagina = tamanoPagina; // ignore: prefer_initializing_formals

  final Repositorio _repo;
  final LectorHistorialNube _lector;
  final int _tamanoPagina;

  bool _enCurso = false;

  bool get enCurso => _enCurso;

  Future<ResultadoRecuperacionHistorial> recuperar({String? autorUid}) async {
    if (_enCurso) {
      return const ResultadoRecuperacionHistorial(
        autorUid: null,
        exito: false,
        omitido: true,
        detalle: 'Ya hay una recuperación en curso',
      );
    }
    final uid = autorUid ?? _lector.uid;
    if (!_lector.disponible || uid == null || uid.isEmpty) {
      return const ResultadoRecuperacionHistorial(
        autorUid: null,
        exito: false,
        omitido: true,
        detalle:
            'La recuperación solo está disponible con una cuenta Firebase. '
            'La cuenta demo permanece local.',
      );
    }
    if (_lector.uid != uid) {
      return const ResultadoRecuperacionHistorial(
        autorUid: null,
        exito: false,
        omitido: true,
        detalle: 'La sesión cambió antes de iniciar la recuperación.',
      );
    }

    _enCurso = true;
    final acumulado = _AcumuladoRecuperacion();
    var paginasServidor = 0;
    var paginasCache = 0;
    var interrumpido = false;
    try {
      final ninos = await _leerYGuardarNinos(
        uid: uid,
        acumulado: acumulado,
        alLeerServidor: () => paginasServidor++,
        alLeerCache: () => paginasCache++,
        sesionCambiada: () => interrumpido = true,
      );
      if (ninos) {
        await _leerYGuardarEvaluaciones(
          uid: uid,
          acumulado: acumulado,
          alLeerServidor: () => paginasServidor++,
          alLeerCache: () => paginasCache++,
          sesionCambiada: () => interrumpido = true,
        );
      }
      if (ninos && !interrumpido && _lector.uid == uid) {
        // No aplicar una cita si la página que trae su cancelación se pierde.
        final agenda = <DocumentoAgenda>[];
        Object? cursor;
        do {
          final pagina = await _lector.leerPagina(
            rutaColeccion: 'promotores/$uid/seguimientos',
            limite: _tamanoPagina,
            cursor: cursor,
          );
          if (_lector.uid != uid) {
            interrumpido = true;
            break;
          }
          _contarOrigen(pagina, () => paginasServidor++, () => paginasCache++);
          if (pagina.origen != OrigenLecturaRemota.servidor) {
            throw StateError('La agenda requiere confirmación del servidor.');
          }
          agenda.addAll(
            pagina.documentos.map((d) => (uuid: d.id, datos: d.datos)),
          );
          if (!pagina.tieneMas) break;
          if (pagina.cursor == null ||
              pagina.cursor == cursor ||
              pagina.documentos.isEmpty) {
            throw StateError('La agenda llegó incompleta.');
          }
          cursor = pagina.cursor;
        } while (true);
        if (!interrumpido && agenda.isNotEmpty) {
          final resultado = await _repo.importarAgenda(uid, agenda);
          acumulado.movimientosInsertados = resultado.insertados;
          acumulado.conflictos.addAll(resultado.conflictos);
          acumulado.requierenRevision.addAll(resultado.requierenRevision);
        }
      }
      if (_lector.uid != uid) interrumpido = true;

      final desdeServidor = paginasCache == 0 && paginasServidor > 0;
      final detalle = _detalle(
        acumulado: acumulado,
        interrumpido: interrumpido,
        desdeServidor: desdeServidor,
      );
      return ResultadoRecuperacionHistorial(
        autorUid: uid,
        exito: !interrumpido,
        parcial: interrumpido && acumulado.total > 0,
        desdeServidor: desdeServidor,
        interrumpidoPorSesion: interrumpido,
        ninosInsertados: acumulado.ninosInsertados,
        ninosActualizados: acumulado.ninosActualizados,
        evaluacionesInsertadas: acumulado.evaluacionesInsertadas,
        movimientosInsertados: acumulado.movimientosInsertados,
        evaluacionesActualizadas: acumulado.evaluacionesActualizadas,
        conflictos: List<String>.unmodifiable(acumulado.conflictos),
        requierenRevision: List<String>.unmodifiable(
          acumulado.requierenRevision,
        ),
        detalle: detalle,
      );
    } catch (error) {
      final huboEscrituras = acumulado.total > 0;
      return ResultadoRecuperacionHistorial(
        autorUid: uid,
        exito: false,
        parcial: huboEscrituras,
        desdeServidor: paginasServidor > 0 && paginasCache == 0,
        interrumpidoPorSesion: _lector.uid != uid,
        ninosInsertados: acumulado.ninosInsertados,
        ninosActualizados: acumulado.ninosActualizados,
        evaluacionesInsertadas: acumulado.evaluacionesInsertadas,
        movimientosInsertados: acumulado.movimientosInsertados,
        evaluacionesActualizadas: acumulado.evaluacionesActualizadas,
        conflictos: List<String>.unmodifiable(acumulado.conflictos),
        requierenRevision: List<String>.unmodifiable(
          acumulado.requierenRevision,
        ),
        detalle: huboEscrituras
            ? 'Recuperación parcial: se guardaron algunas páginas y falló una '
                  'posterior. Puedes reintentar. Detalle: $error'
            : 'No se pudo recuperar el historial: $error',
      );
    } finally {
      _enCurso = false;
    }
  }

  Future<bool> _leerYGuardarNinos({
    required String uid,
    required _AcumuladoRecuperacion acumulado,
    required void Function() alLeerServidor,
    required void Function() alLeerCache,
    required void Function() sesionCambiada,
  }) async {
    Object? cursor;
    var hayMas = true;
    while (hayMas) {
      if (_lector.uid != uid) {
        sesionCambiada();
        return false;
      }
      final pagina = await _lector.leerPagina(
        rutaColeccion: 'promotores/$uid/ninos',
        limite: _tamanoPagina,
        cursor: cursor,
      );
      _contarOrigen(pagina, alLeerServidor, alLeerCache);
      if (pagina.origen == OrigenLecturaRemota.cache) {
        throw StateError(
          'La recuperación no admite páginas desde caché: se exige una '
          'lectura confirmada por el servidor.',
        );
      }
      final ninos = <Nino>[];
      for (final documento in pagina.documentos) {
        final parseado = _ninoDesdeDocumento(
          documento,
          autorUid: uid,
          problemas: acumulado.requierenRevision,
        );
        if (parseado != null) ninos.add(parseado);
      }
      if (ninos.isNotEmpty) {
        acumulado.sumarNinos(
          await _repo.importarNinosRecuperados(autorUid: uid, ninos: ninos),
        );
      }
      cursor = pagina.cursor;
      hayMas = pagina.tieneMas && pagina.documentos.isNotEmpty;
    }
    return true;
  }

  Future<void> _leerYGuardarEvaluaciones({
    required String uid,
    required _AcumuladoRecuperacion acumulado,
    required void Function() alLeerServidor,
    required void Function() alLeerCache,
    required void Function() sesionCambiada,
  }) async {
    Object? cursor;
    var hayMas = true;
    while (hayMas) {
      if (_lector.uid != uid) {
        sesionCambiada();
        return;
      }
      final pagina = await _lector.leerPagina(
        rutaColeccion: 'promotores/$uid/evaluaciones',
        limite: _tamanoPagina,
        cursor: cursor,
      );
      _contarOrigen(pagina, alLeerServidor, alLeerCache);
      if (pagina.origen == OrigenLecturaRemota.cache) {
        throw StateError(
          'La recuperación no admite páginas desde caché: se exige una '
          'lectura confirmada por el servidor.',
        );
      }
      final evaluaciones = <Evaluacion>[];
      for (final documento in pagina.documentos) {
        final parseado = _evaluacionDesdeDocumento(
          documento,
          autorUid: uid,
          problemas: acumulado.requierenRevision,
        );
        if (parseado != null) evaluaciones.add(parseado);
      }
      if (evaluaciones.isNotEmpty) {
        acumulado.sumarEvaluaciones(
          await _repo.importarEvaluacionesRecuperadas(
            autorUid: uid,
            evaluaciones: evaluaciones,
          ),
        );
      }
      cursor = pagina.cursor;
      hayMas = pagina.tieneMas && pagina.documentos.isNotEmpty;
    }
  }

  static void _contarOrigen(
    PaginaHistorialRemota pagina,
    void Function() servidor,
    void Function() cache,
  ) {
    if (pagina.origen == OrigenLecturaRemota.servidor) {
      servidor();
    } else {
      cache();
    }
  }

  static String _detalle({
    required _AcumuladoRecuperacion acumulado,
    required bool interrumpido,
    required bool desdeServidor,
  }) {
    final base =
        'Recuperados ${acumulado.total} registros nuevos o '
        'actualizados.';
    final partes = <String>[base];
    if (!desdeServidor) {
      partes.add('La lectura no fue confirmada por el servidor.');
    }
    if (interrumpido) {
      partes.add('La sesión cambió durante la recuperación; se detuvo.');
    }
    if (acumulado.conflictos.isNotEmpty) {
      partes.add(
        '${acumulado.conflictos.length} conflicto(s) con datos locales '
        'conservado(s).',
      );
    }
    if (acumulado.requierenRevision.isNotEmpty) {
      partes.add(
        '${acumulado.requierenRevision.length} documento(s) requieren '
        'revisión.',
      );
    }
    return partes.join(' ');
  }

  static Nino? _ninoDesdeDocumento(
    DocumentoHistorialRemoto documento, {
    required String autorUid,
    required List<String> problemas,
  }) {
    final datos = documento.datos;
    final uuid = documento.id.trim().isEmpty
        ? _texto(datos['uuid'])
        : documento.id.trim();
    if (uuid == null || uuid.isEmpty) {
      problemas.add('Ficha remota sin UUID');
      return null;
    }
    final autor = _texto(datos['promotorUid']);
    if (autor != null && autor != autorUid) {
      problemas.add('Ficha $uuid con promotorUid distinto de la sesión');
      return null;
    }
    final nombres = _texto(datos['nombres']);
    final apellidos = _texto(datos['apellidos']);
    final documentoNino = _texto(datos['documento']);
    final fechaNacimiento = _fecha(datos['fechaNacimiento']);
    final sexo = _texto(datos['sexo']);
    final tutor = _texto(datos['tutor']);
    final comunidad = _texto(datos['comunidad']);
    if (nombres == null ||
        apellidos == null ||
        documentoNino == null ||
        fechaNacimiento == null ||
        sexo == null ||
        tutor == null ||
        comunidad == null) {
      problemas.add('Ficha $uuid incompleta: faltan campos obligatorios');
      return null;
    }
    final creado = _fecha(datos['createdAt']) ?? fechaNacimiento;
    final actualizado = _fecha(datos['actualizadoEnLocal']) ?? creado;
    return Nino(
      nombres: nombres,
      apellidos: apellidos,
      documento: documentoNino,
      fechaNacimiento: fechaNacimiento,
      sexo: sexo.toUpperCase(),
      tutor: tutor,
      comunidad: comunidad,
      createdAt: creado,
      uuid: uuid,
      sincronizado: true,
      updatedAt: actualizado,
      autorUid: autorUid,
      origen: _texto(datos['origen']),
    );
  }

  static Evaluacion? _evaluacionDesdeDocumento(
    DocumentoHistorialRemoto documento, {
    required String autorUid,
    required List<String> problemas,
  }) {
    final datos = documento.datos;
    final uuid = documento.id.trim().isEmpty
        ? _texto(datos['uuid'])
        : documento.id.trim();
    if (uuid == null || uuid.isEmpty) {
      problemas.add('Evaluación remota sin UUID');
      return null;
    }
    final autor = _texto(datos['promotorUid']);
    if (autor != null && autor != autorUid) {
      problemas.add('Evaluación $uuid con promotorUid distinto de la sesión');
      return null;
    }
    final ninoUuid = _texto(datos['ninoUuid']);
    if (ninoUuid == null || ninoUuid.isEmpty) {
      problemas.add('Evaluación $uuid sin ninoUuid: requiere revisión');
      return null;
    }
    final fecha = _fecha(datos['fecha']);
    final edadMeses = _entero(datos['edadMeses']);
    final pesoKg = _decimal(datos['pesoKg']);
    final tallaCm = _decimal(datos['tallaCm']);
    final muacCm = _decimal(datos['muacCm']);
    final zPesoTalla = _decimal(datos['zPesoTalla']);
    final clasificacion = _texto(datos['clasificacion']);
    final color = _texto(datos['color']);
    final edema = _booleano(datos['edema']);
    if (fecha == null ||
        edadMeses == null ||
        pesoKg == null ||
        tallaCm == null ||
        muacCm == null ||
        zPesoTalla == null ||
        clasificacion == null ||
        color == null ||
        edema == null) {
      problemas.add('Evaluación $uuid incompleta: faltan campos obligatorios');
      return null;
    }
    ControlNutricional? control;
    if (datos['controlNutricional'] != null) {
      try {
        control = ControlNutricional.leer(datos['controlNutricional']);
      } on FormatException {
        problemas.add(
          'Evaluación $uuid con control nutricional inválido. Requiere revisión.',
        );
        return null;
      }
    }
    return Evaluacion(
      control: control,
      // La FK real la resuelve el repositorio por `ninoUuid` dentro de la
      // transacción. Este 0 nunca se persiste.
      ninoId: 0,
      fecha: fecha,
      edadMeses: edadMeses,
      pesoKg: pesoKg,
      tallaCm: tallaCm,
      muacCm: muacCm,
      edema: edema,
      zPesoTalla: zPesoTalla,
      zTallaEdad: _decimal(datos['zTallaEdad']),
      zPesoEdad: _decimal(datos['zPesoEdad']),
      clasificacion: clasificacion,
      color: color,
      observacion: _texto(datos['observacion']) ?? '',
      sincronizado: true,
      ninoUuid: ninoUuid,
      lat: _decimal(datos['lat']),
      lng: _decimal(datos['lng']),
      uuid: uuid,
      updatedAt: _fecha(datos['actualizadoEnLocal']) ?? fecha,
      autorUid: autorUid,
      origen: _texto(datos['origen']),
    );
  }

  static String? _texto(Object? valor) {
    if (valor == null) return null;
    final texto = valor.toString().trim();
    return texto.isEmpty ? null : texto;
  }

  static DateTime? _fecha(Object? valor) {
    if (valor is DateTime) return valor;
    if (valor is Timestamp) return valor.toDate();
    if (valor == null) return null;
    return DateTime.tryParse(valor.toString());
  }

  static int? _entero(Object? valor) {
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    return int.tryParse(valor?.toString() ?? '');
  }

  static double? _decimal(Object? valor) {
    if (valor is num) return valor.toDouble();
    return double.tryParse(valor?.toString() ?? '');
  }

  static bool? _booleano(Object? valor) {
    if (valor is bool) return valor;
    if (valor is num) return valor != 0;
    if (valor == null) return null;
    final texto = valor.toString().toLowerCase();
    if (texto == 'true' || texto == '1') return true;
    if (texto == 'false' || texto == '0') return false;
    return null;
  }
}

/// Acumulador tipado para no confundir fichas con evaluaciones.
class _AcumuladoRecuperacion {
  int ninosInsertados = 0;
  int ninosActualizados = 0;
  int evaluacionesInsertadas = 0;
  int movimientosInsertados = 0;
  int evaluacionesActualizadas = 0;
  final List<String> conflictos = <String>[];
  final List<String> requierenRevision = <String>[];

  int get total =>
      ninosInsertados +
      ninosActualizados +
      evaluacionesInsertadas +
      evaluacionesActualizadas +
      movimientosInsertados;

  void sumarNinos(ResultadoImportacionHistorial resultado) {
    ninosInsertados += resultado.insertados;
    ninosActualizados += resultado.actualizados;
    conflictos.addAll(resultado.conflictos);
    requierenRevision.addAll(resultado.requierenRevision);
  }

  void sumarEvaluaciones(ResultadoImportacionHistorial resultado) {
    evaluacionesInsertadas += resultado.insertados;
    evaluacionesActualizadas += resultado.actualizados;
    conflictos.addAll(resultado.conflictos);
    requierenRevision.addAll(resultado.requierenRevision);
  }
}
