import '../data/models/referencia_who.dart';

/// Parser del CSV de referencia Peso/Talla.
///
/// Es Dart puro (sin Flutter ni SQLite) para que el mismo código se use en la
/// app, en los tests y en las herramientas.
///
/// Formato oficial: `sexo,talla_cm,tipo,l,m,s` (tipo = `L` longitud | `H` talla).
/// Tambien acepta el formato antiguo `sexo,talla_cm,mediana,de` (tabla DEMO):
/// en ese caso se asume `L=1` y `S=de/mediana`, que reproduce `(X-M)/DE`.
/// Ignora lineas vacias y comentarios que empiezan con '#'.
class ReferenciasCsv {
  ReferenciasCsv._();

  static List<ReferenciaWho> parsear(String contenido) {
    final filas = <ReferenciaWho>[];
    for (final linea in contenido.split('\n')) {
      final limpia = linea.trim();
      if (limpia.isEmpty || limpia.startsWith('#')) continue;
      final partes = limpia.split(',').map((p) => p.trim()).toList();

      final sexo = partes[0].toUpperCase();
      if (sexo != 'M' && sexo != 'F') continue; // salta el encabezado

      final talla = double.tryParse(partes[1]);
      if (talla == null) continue;

      if (partes.length >= 6) {
        // Formato oficial LMS: sexo,talla_cm,tipo,l,m,s
        final tipo = TipoReferenciaPt.desdeClave(partes[2]);
        final l = double.tryParse(partes[3]);
        final m = double.tryParse(partes[4]);
        final s = double.tryParse(partes[5]);
        if (l == null || m == null || s == null || m <= 0 || s <= 0) continue;
        filas.add(
          ReferenciaWho(
            sexo: sexo,
            tallaCm: talla,
            tipo: tipo,
            l: l,
            m: m,
            s: s,
          ),
        );
      } else if (partes.length >= 4) {
        // Formato antiguo: sexo,talla_cm,mediana,de
        final mediana = double.tryParse(partes[2]);
        final de = double.tryParse(partes[3]);
        if (mediana == null || de == null || mediana <= 0 || de <= 0) {
          continue;
        }
        filas.add(
          ReferenciaWho(
            sexo: sexo,
            tallaCm: talla,
            l: 1,
            m: mediana,
            s: de / mediana,
          ),
        );
      }
    }
    filas.sort((a, b) {
      final porSexo = a.sexo.compareTo(b.sexo);
      if (porSexo != 0) return porSexo;
      final porTipo = a.tipo.clave.compareTo(b.tipo.clave);
      return porTipo != 0 ? porTipo : a.tallaCm.compareTo(b.tallaCm);
    });
    return filas;
  }
}
