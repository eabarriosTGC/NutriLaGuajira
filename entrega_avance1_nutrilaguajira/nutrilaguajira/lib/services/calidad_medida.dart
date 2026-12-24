import '../data/models/control_nutricional.dart';

/// Control de consistencia de campo. No reemplaza la medida primaria ni impide
/// registrar una evaluación si falta la repetición de peso.
class CalidadMedida {
  CalidadMedida(this.peso, this.segunda, this.tercera, this.sensibilidad);
  final double peso;
  final double? segunda, tercera, sensibilidad;
  int _g(double kg) => (kg * 1000).round();
  bool _valido(double? kg) => kg != null && kg >= 0.5 && kg <= 30;
  int? get diferencia =>
      !_valido(peso) || !_valido(segunda)
      ? null
      : (_g(peso) - _g(segunda!)).abs();
  bool get repetir =>
      diferencia != null && sensibilidad != null && diferencia! > sensibilidad!;
  bool get verificado {
    if (diferencia == null || sensibilidad == null || sensibilidad! <= 0) {
      return false;
    }
    if (!repetir) return true;
    if (!_valido(tercera)) return false;
    return (_g(tercera!) - _g(peso)).abs() <= sensibilidad! ||
        (_g(tercera!) - _g(segunda!)).abs() <= sensibilidad!;
  }

  String get estado => verificado ? 'Verificado' : 'No verificado';
  ControlNutricional adjuntar(ControlNutricional? original, String postura) =>
      ControlNutricional.desde({
        'modalidad': 'Tamizaje rápido',
        ...?original?.datos,
        'postura': postura,
        if (segunda != null) 'segundaKg': segunda.toString(),
        if (tercera != null) 'terceraKg': tercera.toString(),
        if (sensibilidad != null) 'sensibilidadG': sensibilidad.toString(),
        if (diferencia != null) 'diferenciaG': diferencia.toString(),
        'verificacionPeso': estado,
      });
}
