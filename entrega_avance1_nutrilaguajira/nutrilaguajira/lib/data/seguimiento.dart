part of 'repositorio.dart';

enum AccionVisita {
  programar('Programar visita'),
  reprogramar('Reprogramar'),
  intervenir('Registrar intervención'),
  completar('Completar visita'),
  cancelar('Cancelar visita');

  const AccionVisita(this.titulo);
  final String titulo;
}

/// El último movimiento de una ficha contiene el plan vigente. Las notas
/// conservan el turno y las visitas completadas o canceladas lo liberan.
class Seguimiento {
  Seguimiento.fromMap(Map<String, Object?> m)
    : id = m['id'] as int,
      ninoId = m['nino_id'] as int,
      nombre = '${m["nombres"]} ${m["apellidos"]}'.trim(),
      comunidad = m['comunidad'] as String,
      responsable = m['responsable'] as String,
      nota = m['nota'] as String,
      accion = AccionVisita.values.byName(m['accion'] as String),
      registrada = DateTime.parse(m['registrada'] as String),
      proxima = DateTime.tryParse(m['proxima'] as String? ?? '');
  final int id, ninoId;
  final String nombre, comunidad, responsable, nota;
  final AccionVisita accion;
  final DateTime registrada;
  final DateTime? proxima;
  bool vencida(DateTime ahora) => proxima?.isBefore(ahora) ?? false;
}

extension AgendaLocal on Repositorio {
  static const _consulta = '''
 SELECT s.*, n.nombres,n.apellidos,n.comunidad FROM seguimientos s
 JOIN ninos n ON n.id=s.nino_id AND n.autor_uid=s.autor_uid
 WHERE s.autor_uid=? ''';

  Future<List<Seguimiento>> visitasPendientes() => _leerAgenda(null);
  Future<List<Seguimiento>> movimientos(int ninoId) => _leerAgenda(ninoId);
  Future<List<Seguimiento>> _leerAgenda(int? ninoId) async {
    final uid = autorActual;
    if (uid == null) return [];
    final db = await _base;
    final filas = await db.rawQuery(
      ninoId == null
          ? '''
 $_consulta AND s.proxima IS NOT NULL AND s.id IN
 (SELECT MAX(id) FROM seguimientos WHERE autor_uid=? GROUP BY nino_id)
 ORDER BY s.proxima,s.id'''
          : '$_consulta AND s.nino_id=? ORDER BY s.id DESC',
      [uid, ninoId ?? uid],
    );
    return autorActual == uid ? filas.map(Seguimiento.fromMap).toList() : [];
  }

  Future<void> registrarVisita({
    required int ninoId,
    required String uid,
    required int? anterior,
    required AccionVisita accion,
    required String responsable,
    required String nota,
    DateTime? fecha,
  }) async {
    final db = await _base;
    await db.transaction((tx) async {
      final ficha = await tx.query(
        'ninos',
        columns: ['id'],
        where: 'id=? AND autor_uid=?',
        whereArgs: [ninoId, uid],
      );
      final filas = await tx.query(
        'seguimientos',
        where: 'nino_id=? AND autor_uid=?',
        whereArgs: [ninoId, uid],
        orderBy: 'id DESC',
        limit: 1,
      );
      final previa = filas.firstOrNull;
      if (uid != autorActual || ficha.isEmpty || previa?['id'] != anterior) {
        throw StateError('Vuelve a abrir la ficha.');
      }
      final activa = previa?['proxima'] as String?;
      final programa =
          accion == AccionVisita.programar ||
          accion == AccionVisita.reprogramar;
      final ahora = DateTime.now();
      if (responsable.trim().isEmpty ||
          (!programa && nota.trim().isEmpty) ||
          (programa && (fecha == null || !fecha.isAfter(ahora))) ||
          (accion != AccionVisita.intervenir &&
              (accion == AccionVisita.programar) != (activa == null))) {
        throw ArgumentError('Revisa los datos de la visita.');
      }
      final orden = ((previa?['orden'] as int?) ?? 0) + 1;
      await tx.insert('seguimientos', {
        'uuid': uuidMovimiento(orden),
        'orden': orden,
        'anterior_uuid': previa?['uuid'],
        'nino_id': ninoId,
        'autor_uid': uid,
        'accion': accion.name,
        'responsable': responsable.trim(),
        'nota': nota.trim(),
        'registrada': ahora.toIso8601String(),
        'proxima': programa
            ? fecha!.toLocal().toIso8601String()
            : accion == AccionVisita.intervenir
            ? activa
            : null,
      });
    });
  }
}
