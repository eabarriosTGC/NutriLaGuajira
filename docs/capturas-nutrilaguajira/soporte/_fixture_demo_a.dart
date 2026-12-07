// Temporal, solo para generar el fixture local de capturas. No se commitea.
import 'dart:convert';
import 'dart:io';

import 'package:nutrilaguajira/services/edad.dart';
import 'package:nutrilaguajira/services/nutricion_service.dart';
import 'package:nutrilaguajira/services/referencias_csv.dart';
import 'package:nutrilaguajira/services/referencias_edad_csv.dart';

void main() {
  final pt = File('assets/who_referencia_pt.csv').readAsStringSync();
  final edad = File('assets/who_referencia_edad.csv').readAsStringSync();
  final servicio = NutricionService(
    ReferenciasCsv.parsear(pt),
    referenciasEdad: ReferenciasEdadCsv.parsear(edad),
  );

  final nacimiento = DateTime(2024, 6, 15);
  final casos = <List<Object>>[
    [DateTime(2026, 6, 20, 9, 15), 9.5, 84.0, 11.4],
    [DateTime(2026, 9, 10, 10, 30), 10.5, 86.0, 12.0],
    [DateTime(2026, 11, 25, 11, 45), 12.0, 87.0, 13.5],
  ];

  final salida = <Map<String, Object?>>[];
  for (final caso in casos) {
    final fecha = caso[0] as DateTime;
    final meses = Edad.enMeses(nacimiento, fecha);
    final r = servicio.evaluar(
      sexo: 'M',
      edadMeses: meses,
      pesoKg: caso[1] as double,
      tallaCm: caso[2] as double,
      muacCm: caso[3] as double,
      edema: false,
    );
    salida.add({
      'fecha': fecha.toIso8601String(),
      'edad_meses': meses,
      'z_peso_talla': r.zPesoTalla,
      'z_talla_edad': r.zTallaEdad,
      'z_peso_edad': r.zPesoEdad,
      'clasificacion': r.clasificacion.etiqueta,
      'color': r.clasificacion.clave,
      'observacion': r.observacion,
    });
  }
  File(
    r'C:\Users\UCV\AppData\Local\Temp\opencode\nutri\fixture_caso_demo_a.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(salida));
}
