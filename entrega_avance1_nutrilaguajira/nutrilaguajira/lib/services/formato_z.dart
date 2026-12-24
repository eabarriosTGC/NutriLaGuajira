/// Formato de Z-scores para la interfaz, reportes y observaciones.
///
/// Redondea a 2 decimales solo para presentación y evita
/// el artefacto `-0.00` cuando el valor es negativo pero menor que 0.005 en
/// magnitud.
String formatearZ(double z) {
  final redondeado = (z * 100).roundToDouble() / 100;
  return (redondeado == 0 ? 0.0 : redondeado).toStringAsFixed(2);
}

/// Igual que [formatearZ], pero devuelve [vacio] cuando el Z es nulo.
String formatearZOpcional(double? z, {String vacio = 'N/D'}) =>
    z == null ? vacio : formatearZ(z);

/// Conserva el lado del corte si presentarlo con dos decimales lo ocultaría.
String formatearPt(double z) {
  final entero = z.roundToDouble();
  if (entero.abs() >= 1 &&
      entero.abs() <= 3 &&
      (z - entero).abs() >= 1e-12 &&
      formatearZ(z) == formatearZ(entero)) {
    return '${z < entero ? "<" : ">"} ${formatearZ(entero)}';
  }
  return formatearZ(z);
}
