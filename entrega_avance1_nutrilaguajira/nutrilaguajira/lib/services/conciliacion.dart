import 'dart:convert';

/// Vista previa sin escrituras. Nunca autoriza cierres ni usa el reloj para
/// ordenar acciones. Conserva las dos evidencias cuando hay colisión de ID.
class Conciliacion {
  const Conciliacion(this.eventos, this.fase, this.conflicto);
  final List<Map<String, Object?>> eventos;
  final String? fase, conflicto;

  static Conciliacion unir(
    String uid,
    String gestion,
    List<Map<String, Object?>> a,
    List<Map<String, Object?>> b,
  ) {
    final unicos = <String, Map<String, Object?>>{};
    final union = <Map<String, Object?>>[];
    String? motivo;
    String canon(Map<String, Object?> e) {
      final claves = e.keys.where((k) => k != 'id').toList()..sort();
      return jsonEncode({for (final k in claves) k: e[k]});
    }

    for (final e in [...a, ...b]) {
      if (e['autor'] != uid || e['gestion'] != gestion) {
        throw StateError('Ámbito distinto');
      }
      final key = e['evento'];
      if (key is! String ||
          key.isEmpty ||
          e['dispositivo'] == null ||
          e['instante'] is! int) {
        union.add(e);
        motivo = 'Historial sin procedencia verificable';
        continue;
      }
      final previo = unicos[key];
      if (previo != null) {
        if (canon(previo) != canon(e)) {
          motivo = 'Dos contenidos para un mismo evento';
          union.add(e);
        }
        continue;
      }
      unicos[key] = e;
      union.add(e);
    }
    Conciliacion revisar(String razon) => Conciliacion(union, null, razon);
    if (motivo != null) return revisar(motivo);
    final hijos = <String?, Map<String, Object?>>{};
    for (final e in union) {
      final padre = e['padre'] as String?;
      if (hijos.containsKey(padre)) return revisar('Acciones en paralelo');
      hijos[padre] = e;
    }
    if (hijos[null]?['accion'] != 'Detectada') {
      return revisar('Falta el origen');
    }
    final orden = <Map<String, Object?>>[];
    const fases = ['Detectada', 'Notificada', 'Remitida', 'Atendida'];
    var indice = -1;
    String? padre;
    while (hijos.containsKey(padre)) {
      final e = hijos.remove(padre)!;
      orden.add(e);
      final accion = e['accion'];
      final i = fases.indexOf(accion as String);
      if (i >= 0) {
        if (i != indice + 1) return revisar('Secuencia incompleta');
        indice = i;
      } else if ([
        'Cerrada',
        'No aplica',
        'Solicitud rechazada',
      ].contains(accion)) {
        return revisar('Revisar la decisión firmada y su vigencia');
      } else if (!const [
        'SMS preparado',
        'Orientación a la familia',
        'Intento de contacto',
        'No localizado',
        'Rechazo de la remisión',
        'Familia no acepta',
        'Remisión vencida sin atención',
        'Pérdida de seguimiento',
        'Solicitar cierre administrativo',
        'Solicitar no aplica',
      ].contains(accion)) {
        return revisar('Acción desconocida');
      }
      padre = e['evento'] as String;
    }
    if (hijos.isNotEmpty) return revisar('Eventos sin antecedente o ciclo');
    return Conciliacion(orden, fases[indice], null);
  }
}
