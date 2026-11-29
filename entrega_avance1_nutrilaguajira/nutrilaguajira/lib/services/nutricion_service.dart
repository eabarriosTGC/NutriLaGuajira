import 'dart:math' as math;

import '../data/models/referencia_edad.dart';
import '../data/models/referencia_who.dart';
import 'formato_z.dart';

/// Clasificacion del semaforo nutricional.
///
/// La severidad se usa para combinar criterios: cuando el Z-score y el MUAC
/// no coinciden se conserva el criterio MAS GRAVE (criterio de seguridad).
enum ClasificacionNutricional {
  verde('VERDE', 'Estado nutricional adecuado', 0),
  amarillo('AMARILLO', 'Riesgo de desnutrición', 1),
  rojo('ROJO', 'Desnutrición aguda', 2);

  const ClasificacionNutricional(
    this.etiqueta,
    this.descripcion,
    this.severidad,
  );

  final String etiqueta;
  final String descripcion;
  final int severidad;

  /// Clave estable que se persiste en SQLite ('verde', 'amarillo', 'rojo').
  String get clave => name;

  static ClasificacionNutricional desdeClave(String valor) => values.firstWhere(
    (c) => c.name == valor.toLowerCase(),
    orElse: () => verde,
  );
}

/// Referencia ya interpolada a la talla exacta del infante.
class ReferenciaInterpolada {
  const ReferenciaInterpolada({
    required this.tallaCm,
    required this.tipo,
    required this.l,
    required this.m,
    required this.s,
    required this.interpolada,
  });

  final double tallaCm;
  final TipoReferenciaPt tipo;

  /// Parámetros LMS interpolados.
  final double l;
  final double m;
  final double s;

  /// Mediana (M). Alias legible para la interfaz.
  double get mediana => m;

  /// false si la talla coincidio exactamente con una fila de la tabla.
  final bool interpolada;

  @override
  String toString() =>
      'talla=${tallaCm.toStringAsFixed(1)} '
      'tipo=${tipo.clave} L=${l.toStringAsFixed(4)} '
      'M=${m.toStringAsFixed(2)} S=${s.toStringAsFixed(4)} '
      'interpolada=$interpolada';
}

/// Resultado completo del tamizaje. Es un objeto puro (sin Flutter ni SQLite)
/// para que pueda testearse de forma aislada.
class ResultadoNutricional {
  const ResultadoNutricional({
    required this.zPesoTalla,
    required this.clasificacion,
    required this.recomendacion,
    required this.criterios,
    required this.referencia,
    required this.muacEvaluado,
    required this.edema,
    this.zTallaEdad,
    this.zPesoEdad,
  });

  final double zPesoTalla;
  final ClasificacionNutricional clasificacion;
  final String recomendacion;

  /// Explicacion de cada criterio aplicado (se muestra y se guarda).
  final List<String> criterios;

  final ReferenciaInterpolada referencia;

  /// false cuando el infante tiene menos de 6 meses (MUAC no aplica).
  final bool muacEvaluado;

  final bool edema;

  /// Z Talla/Edad y Z Peso/Edad. Son **informativos**: no cambian el semáforo.
  /// Quedan `null` si el motor no recibió referencias por edad.
  final double? zTallaEdad;
  final double? zPesoEdad;

  String get zTexto => formatearZ(zPesoTalla);

  String get zTallaEdadTexto => formatearZOpcional(zTallaEdad);

  String get zPesoEdadTexto => formatearZOpcional(zPesoEdad);

  /// Texto compacto que se guarda en `evaluaciones.observacion`.
  String get observacion => criterios.join(' | ');
}

/// Motor de calculo del Z-score Peso/Talla y del semaforo nutricional.
///
/// Tambien calcula Talla/Edad y Peso/Edad con referencias LMS por edad, pero
/// esos indices son **informativos**: el semaforo se clasifica solo con
/// Peso/Talla + MUAC + edema (regla clinica aprobada).
///
/// No depende de Flutter ni de SQLite: recibe las tablas de referencia por
/// inyeccion; las tablas oficiales viven en CSV y pueden actualizarse sin
/// tocar la logica ni las pruebas.
class NutricionService {
  NutricionService(
    List<ReferenciaWho> referencias, {
    List<ReferenciaEdad> referenciasEdad = const [],
  }) : _referencias = List<ReferenciaWho>.unmodifiable(referencias),
       _referenciasEdad = List<ReferenciaEdad>.unmodifiable(referenciasEdad) {
    if (_referencias.isEmpty) {
      throw ArgumentError('La tabla de referencia no puede estar vacia');
    }
  }

  final List<ReferenciaWho> _referencias;
  final List<ReferenciaEdad> _referenciasEdad;

  // Umbrales clinicos del tamizaje (ver especificacion del Avance 1).
  static const double zRojoSevero = -3.0;
  static const double zRojoModerado = -2.0;
  static const double zAmarillo = -1.0;

  static const double muacRojoCm = 11.5;
  static const double muacAmarilloCm = 12.5;
  static const int muacEdadMinimaMeses = 6;

  // Rangos aceptados de entrada (los mismos del formulario).
  static const double pesoMinKg = 0.5;
  static const double pesoMaxKg = 30.0;
  static const double tallaMinCm = 30.0;
  static const double tallaMaxCm = 130.0;
  static const double muacMinCm = 5.0;
  static const double muacMaxCm = 25.0;
  static const int edadMinMeses = 0;
  static const int edadMaxMeses = 59;

  /// Interpola linealmente L, M y S segun sexo, edad y talla.
  ///
  /// La OMS publica dos tablas P/T que se solapan en talla: **longitud**
  /// (niño acostado, 0-23 meses) y **talla** (niño de pie, 24-59 meses). A una
  /// misma talla la mediana difiere, por eso [edadMeses] decide la tabla. Si no
  /// se conoce la edad se usa la de longitud cuando la talla esta cubierta.
  ///
  /// Si la talla cae fuera del rango tabulado se usa el extremo mas cercano
  /// (y se informa con [ReferenciaInterpolada.interpolada] = true), de modo
  /// que el calculo nunca falla por falta de una fila exacta.
  ReferenciaInterpolada referenciaPara({
    required String sexo,
    required double tallaCm,
    int? edadMeses,
  }) {
    final sexoNormalizado = sexo.toUpperCase();
    final delSexo = _referencias
        .where((r) => r.sexo == sexoNormalizado)
        .toList();
    if (delSexo.isEmpty) {
      throw StateError(
        'La tabla de referencia no contiene filas para el sexo "$sexoNormalizado"',
      );
    }

    final tipo = edadMeses == null
        ? null
        : (edadMeses < 24 ? TipoReferenciaPt.longitud : TipoReferenciaPt.talla);
    var filas = tipo == null
        ? delSexo
        : delSexo.where((r) => r.tipo == tipo).toList();
    if (tipo == null) {
      // Sin edad: se prefiere la tabla de longitud si cubre la talla; si no,
      // la de talla (por ejemplo, tallas > 110 cm).
      final longitud = delSexo
          .where((r) => r.tipo == TipoReferenciaPt.longitud)
          .toList();
      final usaLongitud =
          longitud.isNotEmpty && tallaCm <= longitud.last.tallaCm;
      filas = usaLongitud
          ? longitud
          : delSexo.where((r) => r.tipo == TipoReferenciaPt.talla).toList();
    }
    if (filas.isEmpty) {
      throw StateError(
        'La tabla de referencia no contiene filas para el sexo '
        '"$sexoNormalizado" y la edad ${edadMeses ?? "desconocida"} meses',
      );
    }
    filas.sort((a, b) => a.tallaCm.compareTo(b.tallaCm));

    ReferenciaInterpolada desde(ReferenciaWho fila, bool interpolada) =>
        ReferenciaInterpolada(
          tallaCm: tallaCm,
          tipo: fila.tipo,
          l: fila.l,
          m: fila.m,
          s: fila.s,
          interpolada: interpolada,
        );

    if (filas.length == 1) {
      return desde(filas.first, false);
    }

    if (tallaCm <= filas.first.tallaCm) {
      return desde(filas.first, tallaCm != filas.first.tallaCm);
    }
    if (tallaCm >= filas.last.tallaCm) {
      return desde(filas.last, tallaCm != filas.last.tallaCm);
    }

    for (var i = 0; i < filas.length - 1; i++) {
      final inferior = filas[i];
      final superior = filas[i + 1];
      if (tallaCm < inferior.tallaCm || tallaCm > superior.tallaCm) continue;

      // Coincidencia exacta con un extremo: se devuelve la fila tal cual,
      // sin interpolar. Evita que un factor 1.0 introduzca error de coma
      // flotante justo en los bordes de clasificacion (Z = -2, Z = -1...).
      if (tallaCm == inferior.tallaCm) return desde(inferior, false);
      if (tallaCm == superior.tallaCm) return desde(superior, false);

      final rango = superior.tallaCm - inferior.tallaCm;
      final factor = rango == 0 ? 0.0 : (tallaCm - inferior.tallaCm) / rango;
      return ReferenciaInterpolada(
        tallaCm: tallaCm,
        tipo: inferior.tipo,
        l: inferior.l + (superior.l - inferior.l) * factor,
        m: inferior.m + (superior.m - inferior.m) * factor,
        s: inferior.s + (superior.s - inferior.s) * factor,
        interpolada: true,
      );
    }

    // Inalcanzable por los guardas anteriores; se deja por seguridad.
    return desde(filas.last, true);
  }

  /// Busca la fila LMS para un índice, sexo y mes exacto (0..59).
  ///
  /// Devuelve `null` si el motor no recibió referencias por edad. Lanza
  /// [StateError] si hay referencias pero falta la combinación pedida.
  ReferenciaEdad? referenciaEdadPara({
    required IndiceAntropometrico indice,
    required String sexo,
    required int edadMeses,
  }) {
    if (_referenciasEdad.isEmpty) return null;
    final sexoNormalizado = sexo.toUpperCase();
    for (final referencia in _referenciasEdad) {
      if (referencia.indice == indice &&
          referencia.sexo == sexoNormalizado &&
          referencia.edadMeses == edadMeses) {
        return referencia;
      }
    }
    throw StateError(
      'La tabla por edad no contiene ${indice.clave} para sexo '
      '"$sexoNormalizado" y $edadMeses meses',
    );
  }

  /// Z-score LMS: `((X/M)^L - 1) / (L*S)`, o `ln(X/M)/S` cuando `L = 0`.
  ///
  /// Es la formula oficial de los WHO Child Growth Standards (2006). Con
  /// `L = 1` se reduce a `(X - M) / S`.
  static double zLms({
    required double x,
    required double l,
    required double m,
    required double s,
  }) {
    if (x <= 0 || m <= 0 || s <= 0) {
      throw StateError('Valores LMS invalidos (x=$x, m=$m, s=$s)');
    }
    if (l.abs() < 1e-9) return math.log(x / m) / s;
    return (math.pow(x / m, l) - 1) / (l * s);
  }

  /// Calcula el Z-score Peso/Talla y clasifica el semaforo.
  ///
  /// Reglas (Avance 1):
  ///  - Edema bilateral presente => ROJO, sin importar el Z.
  ///  - Z < -3 => ROJO (desnutricion aguda severa).
  ///  - -3 <= Z < -2 => ROJO (desnutricion aguda moderada).
  ///  - -2 <= Z < -1 => AMARILLO (riesgo).
  ///  - Z >= -1 => VERDE (adecuado).
  ///  - MUAC solo si edad >= 6 meses: < 11.5 => ROJO, 11.5..12.5 => AMARILLO.
  ///    Se conserva el criterio mas grave entre Z y MUAC.
  ResultadoNutricional evaluar({
    required String sexo,
    required int edadMeses,
    required double pesoKg,
    required double tallaCm,
    required double muacCm,
    required bool edema,
    bool validarRangos = true,
  }) {
    if (validarRangos) _validarRangos(pesoKg, tallaCm, muacCm, edadMeses);

    final referencia = referenciaPara(
      sexo: sexo,
      tallaCm: tallaCm,
      edadMeses: edadMeses,
    );
    if (referencia.m <= 0 || referencia.s <= 0) {
      throw StateError(
        'Parámetros LMS inválidos (M=${referencia.m}, S=${referencia.s})',
      );
    }

    final z = zLms(
      x: pesoKg,
      l: referencia.l,
      m: referencia.m,
      s: referencia.s,
    );

    final criterios = <String>[];
    // Se clasifica con el Z redondeado a 2 decimales (los mismos que se
    // muestran y se guardan). Sin esto, el error de coma flotante empuja
    // casos limite como -2.0000000000000009 a la categoria siguiente aunque
    // en pantalla se lea "-2.00".
    final porZ = _clasificarPorZ(_redondearZ(z));

    criterios.add(
      'P/T: ${pesoKg.toStringAsFixed(2)} kg con L '
      '${referencia.l.toStringAsFixed(4)}, M '
      '${referencia.m.toStringAsFixed(2)} kg y S '
      '${referencia.s.toStringAsFixed(4)} para '
      '${referencia.tallaCm.toStringAsFixed(1)} cm '
      '(${referencia.tipo.etiqueta}; '
      '${referencia.interpolada ? 'valor interpolado' : 'valor exacto de tabla'}).',
    );
    criterios.add('Z Peso/Talla = ${formatearZ(z)} -> ${porZ.etiqueta}.');

    // T/E y P/E: se calculan con LMS y se reportan, pero NO clasifican.
    double? zTallaEdad;
    double? zPesoEdad;
    if (_referenciasEdad.isNotEmpty) {
      final refTe = referenciaEdadPara(
        indice: IndiceAntropometrico.tallaEdad,
        sexo: sexo,
        edadMeses: edadMeses,
      )!;
      final refPe = referenciaEdadPara(
        indice: IndiceAntropometrico.pesoEdad,
        sexo: sexo,
        edadMeses: edadMeses,
      )!;
      zTallaEdad = zLms(x: tallaCm, l: refTe.l, m: refTe.m, s: refTe.s);
      zPesoEdad = zLms(x: pesoKg, l: refPe.l, m: refPe.m, s: refPe.s);
      criterios.add(
        'T/E: ${tallaCm.toStringAsFixed(1)} cm con M '
        '${refTe.m.toStringAsFixed(2)} y S ${refTe.s.toStringAsFixed(2)} '
        '(L ${refTe.l.toStringAsFixed(2)}) -> Z = '
        '${formatearZ(zTallaEdad)} (informativo, no clasifica).',
      );
      criterios.add(
        'P/E: ${pesoKg.toStringAsFixed(2)} kg con M '
        '${refPe.m.toStringAsFixed(2)} y S ${refPe.s.toStringAsFixed(2)} '
        '(L ${refPe.l.toStringAsFixed(2)}) -> Z = '
        '${formatearZ(zPesoEdad)} (informativo, no clasifica).',
      );
    } else {
      criterios.add(
        'T/E y P/E no calculados: no se cargaron referencias por edad.',
      );
    }

    var clasificacion = porZ;
    var muacEvaluado = false;

    if (edadMeses >= muacEdadMinimaMeses) {
      muacEvaluado = true;
      final porMuac = _clasificarPorMuac(muacCm);
      criterios.add(
        'MUAC ${muacCm.toStringAsFixed(1)} cm -> ${porMuac.etiqueta} '
        '(aplica desde los $muacEdadMinimaMeses meses).',
      );
      if (porMuac.severidad > clasificacion.severidad) {
        clasificacion = porMuac;
      }
    } else {
      criterios.add(
        'MUAC no evaluado: el infante tiene $edadMeses meses '
        '(< $muacEdadMinimaMeses meses).',
      );
    }

    if (edema) {
      criterios.add(
        'Edema bilateral presente -> ROJO (criterio independiente).',
      );
      clasificacion = ClasificacionNutricional.rojo;
    }

    return ResultadoNutricional(
      zPesoTalla: z,
      clasificacion: clasificacion,
      recomendacion: recomendacionPara(clasificacion, edema: edema),
      criterios: criterios,
      referencia: referencia,
      muacEvaluado: muacEvaluado,
      edema: edema,
      zTallaEdad: zTallaEdad,
      zPesoEdad: zPesoEdad,
    );
  }

  /// Redondeo a 2 decimales para clasificar (misma precision que la UI).
  static double _redondearZ(double z) => (z * 100).roundToDouble() / 100;

  ClasificacionNutricional _clasificarPorZ(double z) {
    if (z < zRojoSevero) return ClasificacionNutricional.rojo;
    if (z < zRojoModerado) return ClasificacionNutricional.rojo;
    if (z < zAmarillo) return ClasificacionNutricional.amarillo;
    return ClasificacionNutricional.verde;
  }

  ClasificacionNutricional _clasificarPorMuac(double muacCm) {
    if (muacCm < muacRojoCm) return ClasificacionNutricional.rojo;
    if (muacCm <= muacAmarilloCm) return ClasificacionNutricional.amarillo;
    return ClasificacionNutricional.verde;
  }

  /// Recomendacion textual segun la clasificacion.
  ///
  /// Es estatica y publica porque las pantallas de historial y detalle solo
  /// tienen la evaluacion guardada (no el objeto de resultado completo).
  static String recomendacionPara(
    ClasificacionNutricional clasificacion, {
    required bool edema,
  }) {
    switch (clasificacion) {
      case ClasificacionNutricional.rojo:
        if (edema) {
          return 'Remisión inmediata al centro de salud: el edema bilateral es '
              'un signo de gravedad. Registrar el caso y acompañar a la familia '
              'hasta la valoración médica.';
        }
        return 'Remisión inmediata al centro de salud para valoración médica y '
            'nutricional. No iniciar tratamiento sin indicación profesional.';
      case ClasificacionNutricional.amarillo:
        return 'Agendar control nutricional en los próximos 7 días, reforzar '
            'consejería alimentaria con la familia y verificar acceso a agua '
            'segura y alimentos.';
      case ClasificacionNutricional.verde:
        return 'Mantener alimentación y controles de crecimiento habituales. '
            'Reforzar lactancia materna y alimentación complementaria.';
    }
  }

  void _validarRangos(
    double pesoKg,
    double tallaCm,
    double muacCm,
    int edadMeses,
  ) {
    if (pesoKg < pesoMinKg || pesoKg > pesoMaxKg) {
      throw ArgumentError.value(
        pesoKg,
        'pesoKg',
        'Fuera de rango (0.5 - 30 kg)',
      );
    }
    if (tallaCm < tallaMinCm || tallaCm > tallaMaxCm) {
      throw ArgumentError.value(
        tallaCm,
        'tallaCm',
        'Fuera de rango (30 - 130 cm)',
      );
    }
    if (muacCm < muacMinCm || muacCm > muacMaxCm) {
      throw ArgumentError.value(muacCm, 'muacCm', 'Fuera de rango (5 - 25 cm)');
    }
    if (edadMeses < edadMinMeses || edadMeses > edadMaxMeses) {
      throw ArgumentError.value(
        edadMeses,
        'edadMeses',
        'Fuera de rango (0 - 59 meses)',
      );
    }
  }
}
