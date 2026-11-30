import 'package:flutter/services.dart' show rootBundle;

import '../data/models/referencia_edad.dart';
import 'referencias_edad_csv.dart';

/// Carga la tabla de referencia por edad (LMS) desde el CSV de assets.
///
/// El asset (`assets/who_referencia_edad.csv`) contiene las tablas oficiales
/// de la OMS para Talla/Edad y Peso/Edad (0 a 59 meses).
class ReferenciasEdadLoader {
  ReferenciasEdadLoader._();

  static const String rutaAsset = 'assets/who_referencia_edad.csv';

  static Future<List<ReferenciaEdad>> cargarDesdeAssets() async {
    final contenido = await rootBundle.loadString(rutaAsset);
    return ReferenciasEdadCsv.parsear(contenido);
  }

  static List<ReferenciaEdad> desdeCsv(String contenido) =>
      ReferenciasEdadCsv.parsear(contenido);
}
