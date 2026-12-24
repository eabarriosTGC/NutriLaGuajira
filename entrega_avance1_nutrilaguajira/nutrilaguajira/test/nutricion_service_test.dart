import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/referencia_edad.dart';
import 'package:nutrilaguajira/data/models/referencia_who.dart';
import 'package:nutrilaguajira/services/formato_z.dart';
import 'package:nutrilaguajira/services/nutricion_service.dart';
import 'package:nutrilaguajira/services/referencias_edad_loader.dart';
import 'package:nutrilaguajira/services/referencias_loader.dart';

/// Pruebas del motor de cálculo.
///
/// Usan los CSV oficiales que se embarcan en la app (WHO Child Growth
/// Standards 2006, LMS), de modo que si alguien cambia la tabla estas pruebas
/// detectan el efecto sobre el cálculo y la clasificación.
void main() {
  late List<ReferenciaWho> referencias;
  late List<ReferenciaEdad> referenciasEdad;
  late NutricionService servicio;
  late NutricionService servicioEdad;

  setUpAll(() {
    final csv = File('assets/who_referencia_pt.csv').readAsStringSync();
    referencias = ReferenciasLoader.desdeCsv(csv);
    final csvEdad = File('assets/who_referencia_edad.csv').readAsStringSync();
    referenciasEdad = ReferenciasEdadLoader.desdeCsv(csvEdad);
    servicio = NutricionService(referencias);
    servicioEdad = NutricionService(
      referencias,
      referenciasEdad: referenciasEdad,
    );
  });

  group('tabla de referencia oficial P/T', () {
    test('carga 484 filas (242 por sexo) con LMS válidos', () {
      expect(referencias.length, 484);
      expect(referencias.where((r) => r.sexo == 'M').length, 242);
      expect(referencias.where((r) => r.sexo == 'F').length, 242);
      expect(referencias.every((r) => r.s > 0), isTrue);
      expect(referencias.every((r) => r.m > 0), isTrue);
      // 131 filas de longitud (45-110 cm) + 111 de talla (65-120 cm).
      expect(
        referencias
            .where((r) => r.sexo == 'M' && r.tipo == TipoReferenciaPt.longitud)
            .length,
        131,
      );
      expect(
        referencias
            .where((r) => r.sexo == 'M' && r.tipo == TipoReferenciaPt.talla)
            .length,
        111,
      );
    });

    test('interpola linealmente L, M y S entre tallas', () {
      // Entre 77 cm (M 9.8963) y 77.5 cm (M 9.9902) para masculino.
      final referencia = servicio.referenciaPara(
        sexo: 'M',
        tallaCm: 77.25,
        edadMeses: 18,
      );
      expect(referencia.tipo, TipoReferenciaPt.longitud);
      expect(referencia.m, closeTo(9.94325, 1e-6));
      expect(referencia.s, closeTo(0.083155, 1e-6));
      expect(referencia.l, closeTo(-0.3521, 1e-6));
      expect(referencia.interpolada, isTrue);
    });

    test('usa el valor exacto cuando la talla coincide con una fila', () {
      final referencia = servicio.referenciaPara(
        sexo: 'F',
        tallaCm: 80,
        edadMeses: 12,
      );
      expect(referencia.m, closeTo(10.0891, 1e-6));
      expect(referencia.s, closeTo(0.0894, 1e-6));
      expect(referencia.interpolada, isFalse);
    });

    test('elige longitud (<24 meses) o talla (>=24 meses) a igual talla', () {
      // La OMS publica tablas distintas: a 85 cm la mediana cambia.
      final longitud = servicio.referenciaPara(
        sexo: 'M',
        tallaCm: 85,
        edadMeses: 23,
      );
      final talla = servicio.referenciaPara(
        sexo: 'M',
        tallaCm: 85,
        edadMeses: 24,
      );
      expect(longitud.tipo, TipoReferenciaPt.longitud);
      expect(talla.tipo, TipoReferenciaPt.talla);
      expect(longitud.m, closeTo(11.5007, 1e-6));
      expect(talla.m, closeTo(11.6707, 1e-6));
    });
  });

  group('formato de Z', () {
    test('las fronteras próximas mantienen visible el lado del corte', () {
      expect(formatearPt(-2.001), '< -2.00');
      expect(formatearPt(-2.000000000000001), '-2.00');
      expect(formatearPt(1.001), '> 1.00');
    });

    test('evita el artefacto -0.00', () {
      expect(formatearZ(-0.0041), '0.00');
      expect(formatearZ(-1.2), '-1.20');
      expect(formatearZ(0.3158), '0.32');
      expect(formatearZOpcional(null), 'N/D');
    });
  });

  group('casos obligatorios del semáforo', () {
    test('1. VERDE: sin edema y Z >= -1', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 11,
        pesoKg: 9.5,
        tallaCm: 75,
        muacCm: 13.5,
        edema: false,
      );
      expect(resultado.zPesoTalla, closeTo(0.0, 0.01));
      expect(resultado.zPesoTalla, greaterThanOrEqualTo(-1));
      expect(resultado.clasificacion, ClasificacionNutricional.verde);
    });

    test('2. AMARILLO: sin edema y -2 <= Z < -1', () {
      final resultado = servicio.evaluar(
        sexo: 'F',
        edadMeses: 18,
        pesoKg: 8.7,
        tallaCm: 80,
        muacCm: 12.2,
        edema: false,
      );
      expect(resultado.zPesoTalla, closeTo(-1.70, 0.01));
      expect(resultado.clasificacion, ClasificacionNutricional.amarillo);
    });

    test('3. ROJO por Z: sin edema y Z < -2', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 24,
        pesoKg: 8.8,
        tallaCm: 85,
        muacCm: 12.0,
        edema: false,
      );
      expect(resultado.zPesoTalla, closeTo(-3.64, 0.01));
      expect(resultado.clasificacion, ClasificacionNutricional.rojo);
    });

    test('4. ROJO por edema bilateral aunque el Z sea normal', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 25,
        pesoKg: 12.0,
        tallaCm: 86,
        muacCm: 12.4,
        edema: true,
      );
      expect(resultado.zPesoTalla, greaterThan(-1));
      expect(resultado.clasificacion, ClasificacionNutricional.rojo);
      expect(resultado.observacion, contains('Edema'));
    });

    test('desnutrición aguda severa (Z < -3) también es ROJO', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 14,
        pesoKg: 5.5,
        tallaCm: 70,
        muacCm: 12.4,
        edema: false,
      );
      expect(resultado.zPesoTalla, lessThan(-3));
      expect(resultado.clasificacion, ClasificacionNutricional.rojo);
    });
  });

  group('bordes de clasificación', () {
    // Tabla mínima con L=1 para forzar Z = (X - M) / (M*S) exacto.
    final referenciasSd = <ReferenciaWho>[
      const ReferenciaWho(sexo: 'M', tallaCm: 75, l: 1, m: 10, s: 0.1),
    ];
    final servicioSd = NutricionService(referenciasSd);

    test('Z exactamente -1 es VERDE (la regla es Z >= -1)', () {
      // (9 - 10) / (10 * 0.1) = -1.00
      final resultado = servicioSd.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 9,
        tallaCm: 75,
        muacCm: 13.5,
        edema: false,
      );
      expect(resultado.zPesoTalla, closeTo(-1.0, 1e-9));
      expect(resultado.clasificacion, ClasificacionNutricional.verde);
    });

    test('Z exactamente -2 es AMARILLO (la regla es -2 <= Z < -1)', () {
      // (8 - 10) / (10 * 0.1) = -2.00
      final resultado = servicioSd.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 8,
        tallaCm: 75,
        muacCm: 13.5,
        edema: false,
      );
      expect(resultado.zPesoTalla, closeTo(-2.0, 1e-9));
      expect(resultado.clasificacion, ClasificacionNutricional.amarillo);
    });
  });

  group('reglas del MUAC', () {
    test('se ignora en menores de 6 meses', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 3,
        pesoKg: 9.5,
        tallaCm: 75,
        muacCm: 10.0, // sería ROJO si aplicara
        edema: false,
      );
      expect(resultado.muacEvaluado, isFalse);
      expect(resultado.clasificacion, ClasificacionNutricional.verde);
      expect(resultado.observacion, contains('MUAC no evaluado'));
    });

    test('aplica desde los 6 meses y agrava el resultado', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 9.5, // Z normal (verde)
        tallaCm: 75,
        muacCm: 11.0, // ROJO por MUAC
        edema: false,
      );
      expect(resultado.muacEvaluado, isTrue);
      expect(resultado.clasificacion, ClasificacionNutricional.rojo);
    });

    test('MUAC entre 11.5 y 12.5 deja AMARILLO', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 9.5,
        tallaCm: 75,
        muacCm: 12.0,
        edema: false,
      );
      expect(resultado.clasificacion, ClasificacionNutricional.amarillo);
    });
  });

  group('validación de rangos del motor', () {
    test('rechaza peso fuera de rango', () {
      expect(
        () => servicio.evaluar(
          sexo: 'M',
          edadMeses: 12,
          pesoKg: -1,
          tallaCm: 75,
          muacCm: 13,
          edema: false,
        ),
        throwsArgumentError,
      );
    });

    test('rechaza talla fuera de rango', () {
      expect(
        () => servicio.evaluar(
          sexo: 'M',
          edadMeses: 12,
          pesoKg: 9,
          tallaCm: 200,
          muacCm: 13,
          edema: false,
        ),
        throwsArgumentError,
      );
    });

    test('rechaza edad mayor a 59 meses', () {
      expect(
        () => servicio.evaluar(
          sexo: 'M',
          edadMeses: 60,
          pesoKg: 9,
          tallaCm: 75,
          muacCm: 13,
          edema: false,
        ),
        throwsArgumentError,
      );
    });

    test('rechaza un sexo sin filas en la tabla', () {
      expect(
        () => servicio.evaluar(
          sexo: 'X',
          edadMeses: 12,
          pesoKg: 9,
          tallaCm: 75,
          muacCm: 13,
          edema: false,
        ),
        throwsStateError,
      );
    });
  });

  group('T/E y P/E (tablas LMS oficiales, informativos)', () {
    test('calcula T/E y P/E en la mediana (Z = 0)', () {
      final resultado = servicioEdad.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 9.6479,
        tallaCm: 75.7488,
        muacCm: 13.5,
        edema: false,
      );

      expect(resultado.zTallaEdad, closeTo(0, 1e-9));
      expect(resultado.zPesoEdad, closeTo(0, 1e-9));
      expect(resultado.clasificacion, ClasificacionNutricional.verde);
    });

    test('T/E y P/E no alteran el semáforo', () {
      // Talla muy baja para la edad (T/E muy negativo) pero P/T normal.
      final resultado = servicioEdad.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 9.5,
        tallaCm: 60,
        muacCm: 13.5,
        edema: false,
      );

      expect(resultado.zTallaEdad, lessThan(-3));
      expect(resultado.clasificacion, ClasificacionNutricional.verde);
    });

    test('sin referencias por edad, T/E y P/E son null', () {
      final resultado = servicio.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 9.5,
        tallaCm: 75,
        muacCm: 13.5,
        edema: false,
      );

      expect(resultado.zTallaEdad, isNull);
      expect(resultado.zPesoEdad, isNull);
      expect(resultado.observacion, contains('no calculados'));
    });

    test('soporta L != 0 en la fórmula LMS', () {
      final custom = <ReferenciaEdad>[
        const ReferenciaEdad(
          indice: IndiceAntropometrico.tallaEdad,
          sexo: 'M',
          edadMeses: 12,
          l: 2,
          m: 10,
          s: 0.1,
        ),
        const ReferenciaEdad(
          indice: IndiceAntropometrico.pesoEdad,
          sexo: 'M',
          edadMeses: 12,
          l: 2,
          m: 10,
          s: 0.1,
        ),
      ];
      final servicioCustom = NutricionService(
        referencias,
        referenciasEdad: custom,
      );

      final resultado = servicioCustom.evaluar(
        sexo: 'M',
        edadMeses: 12,
        pesoKg: 11,
        tallaCm: 11,
        muacCm: 13,
        edema: false,
        validarRangos: false,
      );

      // ((11/10)^2 - 1) / (2 * 0.1) = 1.05
      expect(resultado.zTallaEdad, closeTo(1.05, 1e-9));
      expect(resultado.zPesoEdad, closeTo(1.05, 1e-9));
    });

    test('cubre los bordes de edad 0 y 59 meses', () {
      final enCero = servicioEdad.evaluar(
        sexo: 'M',
        edadMeses: 0,
        pesoKg: 3.3,
        tallaCm: 49.9,
        muacCm: 10,
        edema: false,
      );
      final enCincuentaYNueve = servicioEdad.evaluar(
        sexo: 'M',
        edadMeses: 59,
        pesoKg: 18.3,
        tallaCm: 110,
        muacCm: 13.5,
        edema: false,
      );

      expect(enCero.zTallaEdad, isNotNull);
      expect(enCero.zPesoEdad, isNotNull);
      expect(enCincuentaYNueve.zTallaEdad, isNotNull);
      expect(enCincuentaYNueve.zPesoEdad, isNotNull);
    });
  });
}
