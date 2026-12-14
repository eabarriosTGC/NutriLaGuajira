part of 'repositorio.dart';

typedef MovimientoParaSubir = ({
  int id,
  String uuid,
  Map<String, Object?> datos,
});
typedef DocumentoAgenda = ({String uuid, Map<String, Object?> datos});

extension RespaldoAgenda on Repositorio {
  Future<List<MovimientoParaSubir>> agendaPendiente(String uid) async {
    if (uid.startsWith('local:') || uid.isEmpty) return [];
    final db = await _base;
    final filas = await db.rawQuery(
      '''
      SELECT s.*,n.uuid AS ficha FROM seguimientos s
      JOIN ninos n ON n.id=s.nino_id AND n.autor_uid=s.autor_uid
      WHERE s.autor_uid=? AND s.sincronizado=0
      ORDER BY s.orden,s.id
    ''',
      [uid],
    );
    return [
      for (final f in filas)
        (
          id: f['id'] as int,
          uuid: f['uuid'] as String,
          datos: <String, Object?>{
            'promotorUid': uid,
            'ninoUuid': f['ficha'],
            'orden': f['orden'],
            'anteriorUuid': f['anterior_uuid'],
            'accion': f['accion'],
            'responsable': f['responsable'],
            'nota': f['nota'],
            'registrada': f['registrada'],
            'proxima': f['proxima'],
          },
        ),
    ];
  }

  Future<void> confirmarAgenda(
    String uid,
    List<MovimientoParaSubir> lote,
  ) async {
    final db = await _base;
    final batch = db.batch();
    for (final m in lote) {
      batch.update(
        'seguimientos',
        {'sincronizado': 1},
        where: 'id=? AND autor_uid=? AND uuid=?',
        whereArgs: [m.id, uid, m.uuid],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Solo se agrega al final de una cadena verificable. Una edición paralela
  /// en otro teléfono se reporta para revisión en vez de reemplazar el plan.
  Future<ResultadoImportacionHistorial> importarAgenda(
    String uid,
    Iterable<DocumentoAgenda> pagina,
  ) async {
    final db = await _base;
    final resumen = ResultadoImportacionHistorial();
    if (uid.startsWith('local:') || uid.isEmpty) {
      throw StateError('Se requiere una cuenta Firebase.');
    }
    // Dos dispositivos pudieron crear movimientos distintos con el mismo
    // antecesor. En una base vacía tampoco se debe elegir uno por azar.
    final ordenes = <(String, int)>{};
    final ambiguas = <String>{};
    for (final doc in pagina) {
      final ficha = doc.datos['ninoUuid'];
      final orden = doc.datos['orden'];
      if (ficha is String &&
          orden is int &&
          !ordenes.add((ficha, orden)) &&
          ambiguas.add(ficha)) {
        resumen.conflictos.add(
          'La ficha $ficha tiene dos versiones de la agenda. Revisa los equipos de origen.',
        );
      }
    }
    await db.transaction((tx) async {
      for (final doc in pagina) {
        if (autorActual != uid) throw StateError('Cambió la cuenta.');
        final d = doc.datos;
        final orden = d['orden'];
        final ficha = d['ninoUuid'];
        if (ambiguas.contains(ficha)) continue;
        final responsable = d['responsable'];
        final nota = d['nota'];
        final accion = AccionVisita.values
            .where((v) => v.name == d['accion'])
            .firstOrNull;
        final fecha = d['registrada'];
        final cita = d['proxima'];
        void revisar() => resumen.requierenRevision.add(
          'Movimiento de agenda ${doc.uuid} incompleto o sin ficha verificable.',
        );
        if (d['promotorUid'] != uid ||
            orden is! int ||
            orden < 1 ||
            !doc.uuid.startsWith("${orden.toString().padLeft(12, '0')}-mov-") ||
            ficha is! String ||
            ficha.isEmpty ||
            accion == null ||
            responsable is! String ||
            responsable.trim().isEmpty ||
            nota is! String ||
            fecha is! String ||
            DateTime.tryParse(fecha) == null ||
            !d.containsKey('proxima') ||
            !d.containsKey('anteriorUuid') ||
            (cita != null &&
                (cita is! String || DateTime.tryParse(cita) == null))) {
          revisar();
          continue;
        }
        final ninos = await tx.query(
          'ninos',
          columns: ['id'],
          where: 'uuid=? AND autor_uid=?',
          whereArgs: [ficha, uid],
        );
        if (ninos.length != 1) {
          revisar();
          continue;
        }
        final id = ninos.single['id'];
        final datos = <String, Object?>{
          'nino_id': id,
          'autor_uid': uid,
          'uuid': doc.uuid,
          'orden': orden,
          'anterior_uuid': d['anteriorUuid'],
          'accion': accion.name,
          'responsable': responsable,
          'nota': nota,
          'registrada': fecha,
          'proxima': cita,
        };
        final existe = await tx.query(
          'seguimientos',
          where: 'uuid=?',
          whereArgs: [doc.uuid],
        );
        if (existe.isNotEmpty) {
          if (datos.entries.any((e) => existe.single[e.key] != e.value)) {
            resumen.conflictos.add(
              'Movimiento ${doc.uuid} diferente. Se conserva el local.',
            );
          }
          continue;
        }
        final ultimo = (await tx.query(
          'seguimientos',
          where: 'nino_id=? AND autor_uid=?',
          whereArgs: [id, uid],
          orderBy: 'id DESC',
          limit: 1,
        )).firstOrNull;
        if (orden != ((ultimo?['orden'] as int?) ?? 0) + 1 ||
            d['anteriorUuid'] != ultimo?['uuid'] ||
            ultimo?['sincronizado'] == 0) {
          resumen.conflictos.add(
            'Secuencia distinta en ${doc.uuid}. Se conserva la agenda local.',
          );
          continue;
        }
        final previa = ultimo?['proxima'];
        final valido = switch (accion) {
          AccionVisita.programar => previa == null && cita != null,
          AccionVisita.reprogramar => previa != null && cita != null,
          AccionVisita.intervenir => cita == previa && nota.trim().isNotEmpty,
          AccionVisita.cancelar || AccionVisita.completar =>
            previa != null && cita == null && nota.trim().isNotEmpty,
        };
        if (!valido) {
          revisar();
          continue;
        }
        await tx.insert('seguimientos', {...datos, 'sincronizado': 1});
        resumen.insertados++;
      }
    });
    return resumen;
  }
}
