import 'control_nutricional.dart';

/// Evaluacion antropometrica de un infante.
///
/// [clasificacion] guarda la etiqueta legible (VERDE / AMARILLO / ROJO) y
/// [color] la clave usada por la UI ('verde', 'amarillo', 'rojo').
class Evaluacion {
  const Evaluacion({
    this.id,
    required this.ninoId,
    required this.fecha,
    required this.edadMeses,
    required this.pesoKg,
    required this.tallaCm,
    required this.muacCm,
    required this.edema,
    required this.zPesoTalla,
    this.zTallaEdad,
    this.zPesoEdad,
    required this.clasificacion,
    required this.color,
    required this.observacion,
    this.sincronizado = false,
    this.ninoNombre,
    this.ninoUuid,
    this.comunidad,
    this.lat,
    this.lng,
    this.uuid,
    this.updatedAt,
    this.autorUid,
    this.origen,
    this.control,
  });

  final int? id;
  final int ninoId;
  final DateTime fecha;
  final int edadMeses;
  final double pesoKg;
  final double tallaCm;
  final double muacCm;
  final bool edema;
  final double zPesoTalla;

  /// Z Talla/Edad y Z Peso/Edad (tabla LMS OMS). Son informativos y
  /// quedan `null` en evaluaciones anteriores a la migración v4.
  final double? zTallaEdad;
  final double? zPesoEdad;

  final String clasificacion;
  final String color;
  final String observacion;
  final ControlNutricional? control;

  /// Siempre false en el Avance 1: no hay sincronizacion (proximo sprint).
  final bool sincronizado;

  /// Solo se llenan cuando la evaluacion viene de un JOIN con `ninos`.
  final String? ninoNombre;
  final String? ninoUuid;
  final String? comunidad;

  /// Identificador estable para Firestore
  /// (`promotores/{uid}/evaluaciones/{uuid}`).
  final String? uuid;

  /// Última modificación local (estrategia "última escritura gana").
  final DateTime? updatedAt;

  /// Identidad que capturó la evaluación. Se hereda del infante al insertar,
  /// de modo que la relación niño–evaluación conserve una atribución coherente.
  final String? autorUid;

  /// Procedencia registrada en el documento remoto (`origen`).
  final String? origen;

  /// Coordenadas de la ranchería en el momento del tamizaje. Son opcionales:
  /// en zonas sin señal GPS quedan en `null` y el tamizaje es igualmente válido.
  final double? lat;
  final double? lng;

  /// true si esta evaluación capturó coordenadas.
  bool get tieneUbicacion => lat != null && lng != null;

  /// Coordenadas legibles ('12.34567, -71.23456') o null si no hay ubicación.
  String? get ubicacionTexto => tieneUbicacion
      ? '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}'
      : null;

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'nino_id': ninoId,
    'fecha': fecha.toIso8601String(),
    'edad_meses': edadMeses,
    'peso_kg': pesoKg,
    'talla_cm': tallaCm,
    'muac_cm': muacCm,
    'edema': edema ? 1 : 0,
    'z_peso_talla': zPesoTalla,
    'z_talla_edad': zTallaEdad,
    'z_peso_edad': zPesoEdad,
    'clasificacion': clasificacion,
    'color': color,
    'observacion': observacion,
    if (control != null) 'control_nutricional': control!.json,
    'sincronizado': sincronizado ? 1 : 0,
    'lat': lat,
    'lng': lng,
    if (uuid != null) 'uuid': uuid,
    if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    'autor_uid': autorUid,
    'origen': origen,
  };

  /// Copia con el id asignado por SQLite (la insercion devuelve el rowid).
  Evaluacion copyWithId(int id) => Evaluacion(
    id: id,
    ninoId: ninoId,
    fecha: fecha,
    edadMeses: edadMeses,
    pesoKg: pesoKg,
    tallaCm: tallaCm,
    muacCm: muacCm,
    edema: edema,
    zPesoTalla: zPesoTalla,
    zTallaEdad: zTallaEdad,
    zPesoEdad: zPesoEdad,
    clasificacion: clasificacion,
    color: color,
    observacion: observacion,
    control: control,
    sincronizado: sincronizado,
    ninoNombre: ninoNombre,
    ninoUuid: ninoUuid,
    comunidad: comunidad,
    lat: lat,
    lng: lng,
    uuid: uuid,
    updatedAt: updatedAt,
    autorUid: autorUid,
    origen: origen,
  );

  factory Evaluacion.fromMap(Map<String, Object?> map) => Evaluacion(
    id: map['id'] as int?,
    ninoId: map['nino_id'] as int,
    fecha: DateTime.parse(map['fecha'] as String),
    edadMeses: map['edad_meses'] as int,
    pesoKg: (map['peso_kg'] as num).toDouble(),
    tallaCm: (map['talla_cm'] as num).toDouble(),
    muacCm: (map['muac_cm'] as num).toDouble(),
    edema: (map['edema'] as num).toInt() == 1,
    zPesoTalla: (map['z_peso_talla'] as num).toDouble(),
    zTallaEdad: (map['z_talla_edad'] as num?)?.toDouble(),
    zPesoEdad: (map['z_peso_edad'] as num?)?.toDouble(),
    clasificacion: map['clasificacion'] as String,
    color: map['color'] as String,
    control: map['control_nutricional'] == null
        ? null
        : ControlNutricional.leer(map['control_nutricional']),
    observacion: (map['observacion'] as String?) ?? '',
    sincronizado: ((map['sincronizado'] as num?)?.toInt() ?? 0) == 1,
    ninoNombre: map['nino_nombre'] as String?,
    ninoUuid: map['nino_uuid'] as String?,
    comunidad: map['comunidad'] as String?,
    lat: (map['lat'] as num?)?.toDouble(),
    lng: (map['lng'] as num?)?.toDouble(),
    uuid: map['uuid'] as String?,
    updatedAt: map['updated_at'] == null
        ? null
        : DateTime.tryParse(map['updated_at'] as String),
    autorUid: map['autor_uid'] as String?,
    origen: map['origen'] as String?,
  );
}
