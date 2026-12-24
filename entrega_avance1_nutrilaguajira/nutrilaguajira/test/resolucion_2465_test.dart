import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/decision_campo.dart';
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

  test('P/T completo y límites sin redondear para decidir', () {
    for (final e in <double, CategoriaPt>{
      -3.001: CategoriaPt.severa,
      -3: CategoriaPt.moderada,
      -2.001: CategoriaPt.moderada,
      -2: CategoriaPt.riesgo,
      -1.001: CategoriaPt.riesgo,
      -1: CategoriaPt.adecuado,
      1: CategoriaPt.adecuado,
      1.001: CategoriaPt.riesgoExceso,
      2: CategoriaPt.riesgoExceso,
      2.001: CategoriaPt.sobrepeso,
      3: CategoriaPt.sobrepeso,
      3.001: CategoriaPt.obesidad,
    }.entries) {
      expect(CategoriaPt.de(e.key), e.value);
      expect(evaluar(peso: 10 + e.key).observacion, contains(e.value.texto));
    }
    expect(evaluar(peso: 7.999).clasificacion, ClasificacionNutricional.rojo);
    expect(
      evaluar(peso: 11.5).recomendacion,
      contains('valoración nutricional'),
    );
    expect(() => CategoriaPt.de(double.nan), throwsArgumentError);
  });

  test('Sin extrapolación fuera de longitud y talla OMS', () {
    expect(CategoriaPt.enTabla(23, 45), isTrue);
    expect(CategoriaPt.enTabla(23, 110), isTrue);
    expect(CategoriaPt.enTabla(24, 65), isTrue);
    expect(CategoriaPt.enTabla(59, 120), isTrue);
    for (final par in [(23, 44.9), (23, 110.1), (24, 64.9), (59, 120.1)]) {
      expect(
        () => servicio.evaluar(
          sexo: 'M',
          edadMeses: par.$1,
          pesoKg: 10,
          tallaCm: par.$2,
          muacCm: 13,
          edema: false,
        ),
        throwsArgumentError,
      );
    }
  });

  test('Las barreras generan apoyo y no crean un diagnóstico', () {
    final d = DecisionCampo(
      edema: false,
      respuestas: {
        'transporte': 'No',
        'mediacion': 'Sí',
        'alerta': 'No evaluado',
      },
    );
    expect(d.urgente, isFalse);
    expect(d.motivos, isEmpty);
    expect(d.apoyos, hasLength(2));
    expect(DecisionCampo(edema: false, respuestas: {}).visible, isFalse);
  });

  test('Aviso local independiente del semáforo y del texto libre', () {
    final d = DecisionCampo(
      edema: false,
      respuestas: {
        'alerta': 'Sí',
        'rechazo': 'Sí',
        'transporte': 'No',
        'plan': 'Texto privado',
      },
    );
    expect(d.urgente, isTrue);
    expect(d.texto, contains('urgencias'));
    expect(d.texto, contains('traslado'));
    expect(d.texto, isNot(contains('Texto privado')));
    expect(DecisionCampo(edema: true, respuestas: {}).urgente, isTrue);
    for (final k in ['rechazo', 'liquidos']) {
      expect(
        DecisionCampo(edema: false, respuestas: {k: 'Sí'}).accion,
        contains('valoración inmediata'),
      );
    }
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
