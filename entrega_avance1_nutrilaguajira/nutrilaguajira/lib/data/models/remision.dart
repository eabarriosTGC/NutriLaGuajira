/// Estado de una remisión de una evaluación concreta.
///
/// [pendiente] y [recibida] son los únicos estados que existen en
/// `remisiones/{uuid}`: `firestore.rules` los exige literalmente. [rechazada]
/// es un estado **local** (solo SQLite): el servidor nunca aceptó la remisión,
/// así que no hay documento que actualizar y la fila conserva el borrador con
/// [Remision.rechazoMotivo]. Nunca se deriva de un documento del servidor.
enum EstadoRemision {
  pendiente('PENDIENTE', 'Pendiente'),
  recibida('RECIBIDA', 'Recibida'),
  rechazada('RECHAZADA', 'Rechazada');

  const EstadoRemision(this.clave, this.etiqueta);

  final String clave;
  final String etiqueta;

  /// Estados literales que el contrato del servidor permite publicar.
  static const Set<String> clavesDelServidor = <String>{
    'PENDIENTE',
    'RECIBIDA',
  };

  /// Estado de una fila local. Tolera valores desconocidos cayendo en
  /// [pendiente].
  static EstadoRemision desdeClave(String valor) => values.firstWhere(
    (estado) => estado.clave == valor.toUpperCase(),
    orElse: () => pendiente,
  );

  /// Estado leído de un documento del servidor: un valor desconocido (o el
  /// local [rechazada], que el contrato prohíbe) se trata como [pendiente].
  static EstadoRemision desdeServidor(String? valor) {
    final clave = (valor ?? 'PENDIENTE').toUpperCase();
    return clavesDelServidor.contains(clave) ? desdeClave(clave) : pendiente;
  }
}

/// Remisión mínima de una evaluación a un receptor habilitado.
///
/// [emisorUid] es el autor original y no cambia. [receptorUid] es el asignado.
/// [confirmadaPor] es quien acusó recibo, que debe ser el receptor. La remisión
/// no cambia la autoría de la ficha ni de la evaluación.
///
/// [rechazoMotivo] solo tiene valor cuando el estado local es
/// [EstadoRemision.rechazada]: el servidor rechazó la publicación y el borrador
/// se conserva en el teléfono para que la emisora elija otro receptor o
/// reintente de forma explícita. No viaja a Firestore.
class Remision {
  const Remision({
    this.id,
    required this.uuid,
    required this.evaluacionUuid,
    required this.ninoUuid,
    required this.emisorUid,
    required this.receptorUid,
    this.emisorNombre,
    this.receptorNombre,
    this.estado = EstadoRemision.pendiente,
    required this.creadaEn,
    this.confirmadaEn,
    this.confirmadaPor,
    this.confirmadaPorNombre,
    this.sincronizada = false,
    this.actualizadaEn,
    this.rechazoMotivo,
    required this.ninoNombre,
    required this.comunidad,
    required this.fechaEvaluacion,
    this.edadMeses,
    this.pesoKg,
    this.tallaCm,
    this.muacCm,
    this.edema,
    this.clasificacion,
    this.color,
    this.observacion,
    this.lat,
    this.lng,
    this.origen,
  });

  final int? id;
  final String uuid;
  final String evaluacionUuid;
  final String ninoUuid;
  final String emisorUid;
  final String receptorUid;
  final String? emisorNombre;
  final String? receptorNombre;
  final EstadoRemision estado;
  final DateTime creadaEn;
  final DateTime? confirmadaEn;
  final String? confirmadaPor;
  final String? confirmadaPorNombre;
  final bool sincronizada;
  final DateTime? actualizadaEn;

  /// Motivo legible del rechazo definitivo del servidor. Solo local.
  final String? rechazoMotivo;

  // Instantánea mínima compartida con el receptor. No incluye documento,
  // tutor ni fecha de nacimiento del menor.
  final String ninoNombre;
  final String comunidad;
  final DateTime fechaEvaluacion;
  final int? edadMeses;
  final double? pesoKg;
  final double? tallaCm;
  final double? muacCm;
  final bool? edema;
  final String? clasificacion;
  final String? color;
  final String? observacion;
  final double? lat;
  final double? lng;
  final String? origen;

  bool get recibida => estado == EstadoRemision.recibida;

  /// El servidor rechazó la publicación: el borrador se conserva en SQLite y
  /// la cola de envío deja de intentarla hasta un reintento manual.
  bool get rechazada => estado == EstadoRemision.rechazada;

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'uuid': uuid,
    'evaluacion_uuid': evaluacionUuid,
    'nino_uuid': ninoUuid,
    'emisor_uid': emisorUid,
    'receptor_uid': receptorUid,
    'emisor_nombre': emisorNombre,
    'receptor_nombre': receptorNombre,
    'estado': estado.clave,
    'creada_en': creadaEn.toIso8601String(),
    'confirmada_en': confirmadaEn?.toIso8601String(),
    'confirmada_por': confirmadaPor,
    'confirmada_por_nombre': confirmadaPorNombre,
    'sincronizada': sincronizada ? 1 : 0,
    'actualizada_en': actualizadaEn?.toIso8601String(),
    'rechazo_motivo': rechazoMotivo,
    'nino_nombre': ninoNombre,
    'comunidad': comunidad,
    'fecha_evaluacion': fechaEvaluacion.toIso8601String(),
    'edad_meses': edadMeses,
    'peso_kg': pesoKg,
    'talla_cm': tallaCm,
    'muac_cm': muacCm,
    'edema': edema == null ? null : (edema! ? 1 : 0),
    'clasificacion': clasificacion,
    'color': color,
    'observacion': observacion,
    'lat': lat,
    'lng': lng,
    'origen': origen,
  };

  factory Remision.fromMap(Map<String, Object?> map) => Remision(
    id: map['id'] as int?,
    uuid: map['uuid'] as String,
    evaluacionUuid: map['evaluacion_uuid'] as String,
    ninoUuid: map['nino_uuid'] as String,
    emisorUid: map['emisor_uid'] as String,
    receptorUid: map['receptor_uid'] as String,
    emisorNombre: map['emisor_nombre'] as String?,
    receptorNombre: map['receptor_nombre'] as String?,
    estado: EstadoRemision.desdeClave(map['estado'] as String),
    creadaEn: DateTime.parse(map['creada_en'] as String),
    confirmadaEn: map['confirmada_en'] == null
        ? null
        : DateTime.tryParse(map['confirmada_en'] as String),
    confirmadaPor: map['confirmada_por'] as String?,
    confirmadaPorNombre: map['confirmada_por_nombre'] as String?,
    sincronizada: ((map['sincronizada'] as num?)?.toInt() ?? 0) == 1,
    actualizadaEn: map['actualizada_en'] == null
        ? null
        : DateTime.tryParse(map['actualizada_en'] as String),
    rechazoMotivo: map['rechazo_motivo'] as String?,
    ninoNombre: map['nino_nombre'] as String,
    comunidad: map['comunidad'] as String,
    fechaEvaluacion: DateTime.parse(map['fecha_evaluacion'] as String),
    edadMeses: (map['edad_meses'] as num?)?.toInt(),
    pesoKg: (map['peso_kg'] as num?)?.toDouble(),
    tallaCm: (map['talla_cm'] as num?)?.toDouble(),
    muacCm: (map['muac_cm'] as num?)?.toDouble(),
    edema: map['edema'] == null ? null : (map['edema'] as num).toInt() == 1,
    clasificacion: map['clasificacion'] as String?,
    color: map['color'] as String?,
    observacion: map['observacion'] as String?,
    lat: (map['lat'] as num?)?.toDouble(),
    lng: (map['lng'] as num?)?.toDouble(),
    origen: map['origen'] as String?,
  );

  /// Campos que viajan a `remisiones/{uuid}` en Firestore.
  ///
  /// Las claves opcionales se **omiten** cuando son nulas: el contrato de
  /// creación de las reglas exige `hasAll` sobre las obligatorias y prohíbe
  /// `confirmadaEn`/`confirmadaPor`/`confirmadaPorNombre` en una remisión
  /// nueva. Si se escribieran como `null`, el campo existiría en el documento
  /// y una remisión pendiente parecería tener un acuse anticipado.
  ///
  /// [rechazoMotivo] **no** se incluye: el rechazo es local y el servidor no
  /// conoce el estado `RECHAZADA`.
  Map<String, Object?> toFirestore() => {
    'uuid': uuid,
    'evaluacionUuid': evaluacionUuid,
    'ninoUuid': ninoUuid,
    'emisorUid': emisorUid,
    'receptorUid': receptorUid,
    if (emisorNombre != null) 'emisorNombre': emisorNombre,
    if (receptorNombre != null) 'receptorNombre': receptorNombre,
    'estado': estado.clave,
    'creadaEn': creadaEn.toIso8601String(),
    if (confirmadaEn != null) 'confirmadaEn': confirmadaEn!.toIso8601String(),
    if (confirmadaPor != null) 'confirmadaPor': confirmadaPor,
    if (confirmadaPorNombre != null) 'confirmadaPorNombre': confirmadaPorNombre,
    'actualizadaEn': (actualizadaEn ?? creadaEn).toIso8601String(),
    'ninoNombre': ninoNombre,
    'comunidad': comunidad,
    'fechaEvaluacion': fechaEvaluacion.toIso8601String(),
    if (edadMeses != null) 'edadMeses': edadMeses,
    if (pesoKg != null) 'pesoKg': pesoKg,
    if (tallaCm != null) 'tallaCm': tallaCm,
    if (muacCm != null) 'muacCm': muacCm,
    if (edema != null) 'edema': edema,
    if (clasificacion != null) 'clasificacion': clasificacion,
    if (color != null) 'color': color,
    if (observacion != null) 'observacion': observacion,
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
    if (origen != null) 'origen': origen,
  };

  factory Remision.fromFirestore(
    String id,
    Map<String, Object?> data, {
    bool sincronizada = true,
  }) {
    DateTime? fecha(Object? valor) {
      if (valor is DateTime) return valor;
      if (valor is! String) {
        // Timestamp de Firestore sin importar cloud_firestore aquí.
        try {
          final dynamic v = valor;
          final dynamic convertido = v.toDate();
          if (convertido is DateTime) return convertido;
        } catch (_) {}
      }
      if (valor == null) return null;
      return DateTime.tryParse(valor.toString());
    }

    double? decimal(Object? valor) => valor is num
        ? valor.toDouble()
        : double.tryParse(valor?.toString() ?? '');
    int? entero(Object? valor) =>
        valor is num ? valor.toInt() : int.tryParse(valor?.toString() ?? '');
    bool? booleano(Object? valor) =>
        valor is bool ? valor : (valor is num ? valor != 0 : null);

    return Remision(
      uuid: id,
      evaluacionUuid: data['evaluacionUuid'] as String? ?? '',
      ninoUuid: data['ninoUuid'] as String? ?? '',
      emisorUid: data['emisorUid'] as String? ?? '',
      receptorUid: data['receptorUid'] as String? ?? '',
      emisorNombre: data['emisorNombre'] as String?,
      receptorNombre: data['receptorNombre'] as String?,
      estado: EstadoRemision.desdeServidor(data['estado'] as String?),
      creadaEn:
          fecha(data['creadaEn']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      confirmadaEn: fecha(data['confirmadaEn']),
      confirmadaPor: data['confirmadaPor'] as String?,
      confirmadaPorNombre: data['confirmadaPorNombre'] as String?,
      sincronizada: sincronizada,
      actualizadaEn: fecha(data['actualizadaEn']),
      ninoNombre: data['ninoNombre'] as String? ?? '',
      comunidad: data['comunidad'] as String? ?? '',
      fechaEvaluacion:
          fecha(data['fechaEvaluacion']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      edadMeses: entero(data['edadMeses']),
      pesoKg: decimal(data['pesoKg']),
      tallaCm: decimal(data['tallaCm']),
      muacCm: decimal(data['muacCm']),
      edema: booleano(data['edema']),
      clasificacion: data['clasificacion'] as String?,
      color: data['color'] as String?,
      observacion: data['observacion'] as String?,
      lat: decimal(data['lat']),
      lng: decimal(data['lng']),
      origen: data['origen'] as String?,
    );
  }

  Remision copyWith({
    int? id,
    EstadoRemision? estado,
    DateTime? confirmadaEn,
    String? confirmadaPor,
    String? confirmadaPorNombre,
    bool? sincronizada,
    DateTime? actualizadaEn,
    String? rechazoMotivo,
    bool limpiarRechazoMotivo = false,
  }) => Remision(
    id: id ?? this.id,
    uuid: uuid,
    evaluacionUuid: evaluacionUuid,
    ninoUuid: ninoUuid,
    emisorUid: emisorUid,
    receptorUid: receptorUid,
    emisorNombre: emisorNombre,
    receptorNombre: receptorNombre,
    estado: estado ?? this.estado,
    creadaEn: creadaEn,
    confirmadaEn: confirmadaEn ?? this.confirmadaEn,
    confirmadaPor: confirmadaPor ?? this.confirmadaPor,
    confirmadaPorNombre: confirmadaPorNombre ?? this.confirmadaPorNombre,
    sincronizada: sincronizada ?? this.sincronizada,
    actualizadaEn: actualizadaEn ?? this.actualizadaEn,
    rechazoMotivo: limpiarRechazoMotivo
        ? null
        : rechazoMotivo ?? this.rechazoMotivo,
    ninoNombre: ninoNombre,
    comunidad: comunidad,
    fechaEvaluacion: fechaEvaluacion,
    edadMeses: edadMeses,
    pesoKg: pesoKg,
    tallaCm: tallaCm,
    muacCm: muacCm,
    edema: edema,
    clasificacion: clasificacion,
    color: color,
    observacion: observacion,
    lat: lat,
    lng: lng,
    origen: origen,
  );
}

/// Receptor del directorio del piloto: cuenta habilitada por el equipo
/// administrador para recibir remisiones (S1.1).
///
/// [institucion] es obligatoria en el contrato del servidor; las filas legadas
/// (esquema v10) quedan con cadena vacía y no muestran segunda línea en el
/// selector. Las cuentas ordinarias no pueden escribir este documento: lo
/// mantiene el directorio administrado (`directorio_admin/{uid}`).
class ReceptorHabilitado {
  const ReceptorHabilitado({
    required this.uid,
    required this.nombre,
    this.institucion = '',
    this.cargo,
    this.municipio,
    this.activo = true,
    this.actualizadoEn,
  });

  final String uid;
  final String nombre;
  final String institucion;
  final String? cargo;
  final String? municipio;
  final bool activo;
  final DateTime? actualizadoEn;

  /// Segunda línea del selector: `institución · municipio · cargo`.
  ///
  /// Omite los datos ausentes para no dejar un separador colgando. Un receptor
  /// sin institución (fila anterior al directorio) no muestra segunda línea.
  String get etiquetaSecundaria {
    final institucionLimpia = institucion.trim();
    if (institucionLimpia.isEmpty) return '';
    return <String>[
      institucionLimpia,
      if ((municipio ?? '').trim().isNotEmpty) municipio!.trim(),
      if ((cargo ?? '').trim().isNotEmpty) cargo!.trim(),
    ].join(' · ');
  }

  Map<String, Object?> toMap() => {
    'uid': uid,
    'nombre': nombre,
    'institucion': institucion,
    'cargo': cargo,
    'municipio': municipio,
    'activo': activo ? 1 : 0,
    'actualizado_en': (actualizadoEn ?? DateTime.now()).toIso8601String(),
  };

  factory ReceptorHabilitado.fromMap(Map<String, Object?> map) =>
      ReceptorHabilitado(
        uid: map['uid'] as String,
        nombre: map['nombre'] as String,
        institucion: map['institucion'] as String? ?? '',
        cargo: map['cargo'] as String?,
        municipio: map['municipio'] as String?,
        activo: ((map['activo'] as num?)?.toInt() ?? 1) == 1,
        actualizadoEn: map['actualizado_en'] == null
            ? null
            : DateTime.tryParse(map['actualizado_en'] as String),
      );

  factory ReceptorHabilitado.fromFirestore(
    String uid,
    Map<String, Object?> data,
  ) => ReceptorHabilitado(
    uid: uid,
    nombre: data['nombre'] as String? ?? uid,
    institucion: data['institucion'] as String? ?? '',
    cargo: data['cargo'] as String?,
    municipio: data['municipio'] as String?,
    activo: data['activo'] == true,
    actualizadoEn: data['actualizadoEn'] == null
        ? null
        : DateTime.tryParse(data['actualizadoEn'].toString()),
  );

  Map<String, Object?> toFirestore() => {
    'nombre': nombre,
    'institucion': institucion,
    'cargo': cargo,
    'municipio': municipio,
    'activo': activo,
    'actualizadoEn': (actualizadoEn ?? DateTime.now()).toIso8601String(),
  };
}
