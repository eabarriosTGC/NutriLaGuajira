import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/referencia_who.dart';
import 'package:nutrilaguajira/services/nutricion_service.dart';

/// Contraste ejecutable con la Resolución 2465 de 2016 (menores de 5 años).
///
/// La tabla de prueba usa L=1, M=10 y S=0.1, de modo que
/// `Z = (peso - 10) / (10 * 0.1) = peso - 10`. Así cada caso cae exactamente
/// en el punto de corte que se quiere documentar.
///
/// El documento completo está en
/// `../CONTRASTE_RESOLUCION_2465.md`.
void main() {
  final servicio = NutricionService(const [
    ReferenciaWho(sexo: 'M', tallaCm: 75, l: 1, m: 10, s: 0.1),
  ]);

  ResultadoNutricional evaluar({
    required double peso,
    double muac = 13.5,
    bool edema = false,
  }) => servicio.evaluar(
    sexo: 'M',
    edadMeses: 12,
    pesoKg: peso,
    tallaCm: 75,
    muacCm: muac,
    edema: edema,
  );

  group('P/T: lado del déficit (coincide con la resolución)', () {
    test('Z = -1,00 -> Peso adecuado (VERDE)', () {
      expect(evaluar(peso: 9).clasificacion, ClasificacionNutricional.verde);
    });

    test('Z = -1,01 -> Riesgo de desnutrición aguda (AMARILLO)', () {
      expect(
        evaluar(peso: 8.99).clasificacion,
        ClasificacionNutricional.amarillo,
      );
    });

    test('Z = -2,00 -> sigue en riesgo (AMARILLO)', () {
      expect(evaluar(peso: 8).clasificacion, ClasificacionNutricional.amarillo);
    });

    test('Z = -2,01 -> Desnutrición aguda moderada (ROJO)', () {
      expect(evaluar(peso: 7.99).clasificacion, ClasificacionNutricional.rojo);
    });

    test('Z = -3,00 -> moderada; Z = -3,01 -> severa; ambas ROJO', () {
      expect(evaluar(peso: 7).clasificacion, ClasificacionNutricional.rojo);
      expect(evaluar(peso: 6.99).clasificacion, ClasificacionNutricional.rojo);
    });
  });

  group('P/T: lado del exceso (brecha conocida)', () {
    // La app todavía no implementa sobrepeso/obesidad. Esta prueba documenta
    // la brecha: si algún día se agrega, debe cambiar y actualizar el contraste.
    test('Z = +1,50 (riesgo de sobrepeso oficial) hoy da VERDE', () {
      expect(evaluar(peso: 11.5).clasificacion, ClasificacionNutricional.verde);
    });
  });

  group('MUAC (Resolución 2465: < 11,5 cm es criterio independiente)', () {
    test('11,4 cm -> ROJO', () {
      expect(
        evaluar(peso: 10, muac: 11.4).clasificacion,
        ClasificacionNutricional.rojo,
      );
    });

    test('11,5 cm -> AMARILLO (banda local, no normativa)', () {
      expect(
        evaluar(peso: 10, muac: 11.5).clasificacion,
        ClasificacionNutricional.amarillo,
      );
    });

    test('12,5 cm -> AMARILLO (banda local, no normativa)', () {
      expect(
        evaluar(peso: 10, muac: 12.5).clasificacion,
        ClasificacionNutricional.amarillo,
      );
    });

    test('12,6 cm -> VERDE', () {
      expect(
        evaluar(peso: 10, muac: 12.6).clasificacion,
        ClasificacionNutricional.verde,
      );
    });

    test('se ignora antes de los 6 meses', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 5,
        pesoKg: 10,
        tallaCm: 75,
        muacCm: 10,
        edema: false,
      );
      expect(resultado.muacEvaluado, isFalse);
      expect(resultado.clasificacion, ClasificacionNutricional.verde);
    });
  });

  group('Edema (criterio local, no aparece en la resolución)', () {
    test('edema bilateral fuerza ROJO con Z normal', () {
      final resultado = evaluar(peso: 10, edema: true);
      expect(resultado.clasificacion, ClasificacionNutricional.rojo);
      expect(resultado.observacion, contains('Edema'));
    });
  });
}
