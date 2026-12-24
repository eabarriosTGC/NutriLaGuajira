import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/calidad_medida.dart';
import 'package:nutrilaguajira/data/models/control_nutricional.dart';

void main() {
  test('Sin repetir no se certifica una medida', () {
    expect(CalidadMedida(10, null, null, 100).verificado, isFalse);
    expect(CalidadMedida(10, 10, null, null).verificado, isFalse);
  });
  test('Sensibilidad en gramos, igualdad, discrepancia y tercera medida', () {
    expect(CalidadMedida(10, 10.1, null, 100).verificado, isTrue);
    expect(CalidadMedida(10, 10.101, null, 100).repetir, isTrue);
    expect(CalidadMedida(10, 10.2, 10.4, 100).verificado, isFalse);
    final c = CalidadMedida(10, 10.2, 10.22, 100);
    expect(c.verificado, isTrue);
    final vuelta = ControlNutricional.leer(c.adjuntar(null, 'De pie').json);
    expect(vuelta.datos['diferenciaG'], '200');
    expect(vuelta.datos['postura'], 'De pie');
    expect(vuelta.datos['terceraKg'], '10.22');
  });
}
