part of 'repositorio.dart';

const fasesGestion = [
  'Detectada',
  'Notificada',
  'Remitida',
  'Atendida',
  'Cerrada',
];
const accionesGestion = [
  'Orientación a la familia',
  'Intento de contacto',
  'No localizado',
  'Rechazo de la remisión',
  'Familia no acepta',
  'Remisión vencida sin atención',
  'Pérdida de seguimiento',
  'SMS preparado',
  'No aplica',
];

class Gestion {
  Gestion(Map<String, Object?> r)
    : id = r['id'] as String,
      autor = r['autor'] as String,
      nombre = r['nombres'] as String,
      motivo = r['motivo'] as String,
      inicio = DateTime.fromMillisecondsSinceEpoch(r['inicio'] as int),
      limite = r['limite'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r['limite'] as int),
      fase = r['fase'] as String,
      accion = r['accion'] as String?,
      revision = r['revision'] as int,
      evaluacion = r['evaluacion'] as int?;
  final String id, autor, nombre, motivo, fase;
  final String? accion;
  final DateTime inicio;
  final DateTime? limite;
  final int revision;
  final int? evaluacion;
  bool get activa => fase != 'Cerrada' && fase != 'No aplica';
  bool get sinGestion => accion == null || accion == 'SMS preparado';
  bool vencida(DateTime ahora) =>
      activa && sinGestion && limite != null && !ahora.isBefore(limite!);
  List<String> get opciones => !activa
      ? []
      : [
          fasesGestion[fasesGestion.indexOf(fase) + 1],
          for (final a in accionesGestion)
            if (a != 'SMS preparado' &&
                (a != 'No aplica' || fase == 'Detectada') &&
                (a != 'Remisión vencida sin atención' || fase == 'Remitida'))
              a,
        ];
}

extension GestionLocal on Repositorio {
  void _exigir(String uid) {
    if (uid.isEmpty || uid != autorActual) throw StateError('Sesión no válida');
  }

  Future<void> detectar({
    required String uid,
    required int nino,
    required String borrador,
    required String motivo,
    required DateTime ahora,
    Duration? plazo,
  }) async {
    _exigir(uid);
    if (borrador.isEmpty ||
        motivo.trim().isEmpty ||
        plazo?.isNegative == true) {
      throw ArgumentError('Detección inválida');
    }
    await (await _base).transaction((tx) async {
      _exigir(uid);
      if ((await tx.rawQuery(
        'SELECT id FROM ninos WHERE id=? AND autor_uid=?',
        [nino, uid],
      )).isEmpty) {
        throw StateError('Ficha no disponible');
      }
      final filas = await tx.query(
        'gestiones',
        where: 'autor=? AND borrador=? AND motivo=?',
        whereArgs: [uid, borrador, motivo],
      );
      if (filas.isNotEmpty) return;
      final id = generarUuidLocal('gestion');
      await tx.insert('gestiones', {
        'id': id,
        'autor': uid,
        'nino': nino,
        'borrador': borrador,
        'motivo': motivo,
        'inicio': ahora.millisecondsSinceEpoch,
        'limite': plazo == null
            ? null
            : ahora.add(plazo).millisecondsSinceEpoch,
      });
      await tx.insert('eventos_gestion', {
        'gestion': id,
        'autor': uid,
        'instante': ahora.millisecondsSinceEpoch,
        'accion': 'Detectada',
        'evidencia': motivo,
      });
    });
  }

  Future<List<Gestion>> gestiones(String uid) async {
    _exigir(uid);
    final filas = await (await _base).rawQuery(
      """
      SELECT g.*, n.nombres FROM gestiones g JOIN ninos n ON n.id=g.nino AND n.autor_uid=g.autor
      WHERE g.autor=? ORDER BY g.limite IS NULL, g.limite, g.inicio
    """,
      [uid],
    );
    _exigir(uid);
    return filas.map(Gestion.new).toList();
  }

  Future<List<Map<String, Object?>>> eventosGestion(Gestion g) async {
    _exigir(g.autor);
    final rows = await (await _base).query(
      'eventos_gestion',
      where: 'gestion=? AND autor=?',
      whereArgs: [g.id, g.autor],
      orderBy: 'id DESC',
    );
    _exigir(g.autor);
    return rows;
  }

  Future<void> actuar(Gestion g, String accion, String nota) async {
    _exigir(g.autor);
    if (nota.trim().isEmpty ||
        nota.length > 400 ||
        !g.activa ||
        (!g.opciones.contains(accion) && accion != 'SMS preparado')) {
      throw ArgumentError('Acción o evidencia inválida');
    }
    await (await _base).transaction((tx) async {
      _exigir(g.autor);
      final cambio = fasesGestion.contains(accion) || accion == 'No aplica';
      final n = await tx.update(
        'gestiones',
        {
          if (cambio) 'fase': accion,
          if (accion != 'SMS preparado' || g.sinGestion) 'accion': accion,
          'revision': g.revision + 1,
        },
        where: 'id=? AND autor=? AND fase=? AND revision=?',
        whereArgs: [g.id, g.autor, g.fase, g.revision],
      );
      if (n != 1) throw StateError('Actualiza la cola antes de continuar');
      await tx.insert('eventos_gestion', {
        'gestion': g.id,
        'autor': g.autor,
        'instante': DateTime.now().millisecondsSinceEpoch,
        'accion': accion,
        'evidencia': nota.trim(),
      });
    });
  }
}
