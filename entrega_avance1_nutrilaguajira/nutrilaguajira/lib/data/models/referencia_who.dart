/// Tipo de tabla Peso/Talla segun la edad del infante.
///
/// La OMS publica dos tablas que se solapan en talla pero **no** son iguales:
///  - `L` = peso para la **longitud** (niño acostado, 0 a 23 meses).
///  - `H` = peso para la **talla** (niño de pie, 24 a 59 meses).
///
/// A una misma talla (p. ej. 85 cm) la mediana difiere ~0.25 kg entre ambas,
/// por eso el motor elige la tabla con la edad y no solo con la talla.
enum TipoReferenciaPt {
  longitud('L', 'longitud'),
  talla('H', 'talla');

  const TipoReferenciaPt(this.clave, this.etiqueta);

  /// Clave estable que se persiste en SQLite ('L' | 'H').
  final String clave;

  /// Texto para los criterios del resultado.
  final String etiqueta;

  static TipoReferenciaPt desdeClave(String valor) {
    final normalizado = valor.trim().toUpperCase();
    for (final tipo in values) {
      if (tipo.clave == normalizado) return tipo;
    }
    return longitud;
  }
}

/// Fila de la tabla de referencia Peso/Talla en formato **LMS** (L, M, S).
///
/// El motor calcula el Z con `((X/M)^L - 1) / (L*S)` (o `ln(X/M)/S` si L=0),
/// que es la fórmula oficial de los WHO Child Growth Standards. Los valores
/// provienen de `assets/who_referencia_pt.csv` (tablas OMS 2006).
class ReferenciaWho {
  const ReferenciaWho({
    required this.sexo,
    required this.tallaCm,
    required this.l,
    required this.m,
    required this.s,
    this.tipo = TipoReferenciaPt.longitud,
  });

  /// 'M' = masculino, 'F' = femenino.
  final String sexo;

  /// Longitud/talla en centimetros. Es la clave de interpolacion.
  final double tallaCm;

  /// Tipo de tabla: longitud (0-23 meses) o talla (24-59 meses).
  final TipoReferenciaPt tipo;

  /// Parámetros LMS de la OMS.
  final double l;
  final double m;
  final double s;

  /// Mediana (M). Se conserva como alias legible.
  double get mediana => m;

  Map<String, Object?> toMap() => {
    'sexo': sexo,
    'talla_cm': tallaCm,
    'tipo': tipo.clave,
    'l': l,
    'm': m,
    's': s,
  };

  factory ReferenciaWho.fromMap(Map<String, Object?> map) {
    // Compatibilidad con filas antiguas (esquema v6: mediana/de, sin L).
    if (!map.containsKey('l')) {
      final mediana = (map['mediana'] as num).toDouble();
      final de = (map['de'] as num).toDouble();
      return ReferenciaWho(
        sexo: (map['sexo'] as String).toUpperCase(),
        tallaCm: (map['talla_cm'] as num).toDouble(),
        l: 1,
        m: mediana,
        s: mediana == 0 ? 0 : de / mediana,
      );
    }
    return ReferenciaWho(
      sexo: (map['sexo'] as String).toUpperCase(),
      tallaCm: (map['talla_cm'] as num).toDouble(),
      tipo: TipoReferenciaPt.desdeClave(map['tipo'] as String? ?? 'L'),
      l: (map['l'] as num).toDouble(),
      m: (map['m'] as num).toDouble(),
      s: (map['s'] as num).toDouble(),
    );
  }

  @override
  String toString() =>
      'ReferenciaWho($sexo, ${tipo.clave}, ${tallaCm}cm, '
      'L=$l, M=$m, S=$s)';
}
