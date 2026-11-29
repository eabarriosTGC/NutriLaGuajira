/// Fila de una curva de referencia antropométrica (percentiles 3, 50 y 97).
///
/// Percentiles oficiales P3/P50/P97 derivados de los parámetros LMS de la OMS
/// (Child Growth Standards, 2006).
///
/// La tabla `who_curvas_referencia` se siembra desde
/// `DbNutriLaGuajira.curvasReferenciaOms` para dibujar el gráfico de evolución
/// del módulo 1 (0 a 60 meses).
///
/// [indice] usa las mismas claves que `IndiceAntropometrico.clave` en SQLite:
/// `talla_edad` y `peso_edad`.
class CurvaReferencia {
  const CurvaReferencia({
    required this.indice,
    required this.sexo,
    required this.edadMeses,
    required this.p3,
    required this.p50,
    required this.p97,
  });

  /// `talla_edad` o `peso_edad`.
  final String indice;

  /// 'M' = masculino, 'F' = femenino.
  final String sexo;

  /// Meses completos (0..60).
  final int edadMeses;

  /// Percentil 3 (límite inferior).
  final double p3;

  /// Percentil 50 (mediana).
  final double p50;

  /// Percentil 97 (límite superior).
  final double p97;

  Map<String, Object?> toMap() => {
    'indice': indice,
    'sexo': sexo,
    'edad_meses': edadMeses,
    'p3': p3,
    'p50': p50,
    'p97': p97,
  };

  factory CurvaReferencia.fromMap(Map<String, Object?> map) => CurvaReferencia(
    indice: map['indice'] as String,
    sexo: (map['sexo'] as String).toUpperCase(),
    edadMeses: (map['edad_meses'] as num).toInt(),
    p3: (map['p3'] as num).toDouble(),
    p50: (map['p50'] as num).toDouble(),
    p97: (map['p97'] as num).toDouble(),
  );

  @override
  String toString() =>
      'CurvaReferencia($indice, $sexo, ${edadMeses}m, '
      'p3=$p3, p50=$p50, p97=$p97)';
}
