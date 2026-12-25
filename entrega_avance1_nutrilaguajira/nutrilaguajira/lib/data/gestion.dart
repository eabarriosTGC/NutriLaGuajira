part of 'repositorio.dart';

const fasesGestion = [
  'Detectada',
  'Notificada',
  'Remitida',
  'Atendida',
  'Solicitar cierre administrativo',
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
  'Solicitar no aplica',
];

class Gestion {
  Gestion(Map<String, Object?> r, [this.perfil])
    : recuperada = r['ficha_resguardo'] != null,
      ultimoEvento = r['ultimo_evento'] as String?,
      solicitud = r['solicitud'] as String?,
      politica = r['politica'] as String?,
      revisionHasta = r['revision_hasta'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r['revision_hasta'] as int),
      revisionMinutos = r['revision_minutos'] as int?,
      regla = r['regla'] as String? ?? 'Histórica sin versión',
      nivel = r['nivel'] as String? ?? 'sin nivel',
      institucion = r['institucion'] as String?,
      territorio = r['territorio'] as String?,
      _destino = r['destino'] as String?,
      revisar = r['revision_pendiente'] == 1,
      fueraTabla = r['fuera_tabla'] == 1,
      plazos = [
        for (final clave in ['notificar', 'remitir', 'atender'])
          r[clave] as int?,
      ],
      id = r['id'] as String,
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
  final String? politica, solicitud, ultimoEvento;
  final DateTime? revisionHasta;
  final bool recuperada;
  final int? revisionMinutos;
  final PerfilFirmado? perfil;
  bool get controlado => PerfilFirmado.raiz.isNotEmpty;
  String? get destino => controlado
      ? (perfil?.habilita(autor, institucion, territorio) == true
            ? RutaAlerta.buscar(
                territorio!,
                nivel,
                perfil: perfil!.rutas,
              )?.telefono
            : null)
      : _destino;
  Supervisor? get supervisor => controlado
      ? perfil?.supervisor(autor, institucion, territorio)
      : Supervisor.para(institucion, territorio, autor);
  bool escalar(DateTime ahora) =>
      activa &&
      revisar &&
      (supervisor == null ||
          solicitud == null ||
          revisionHasta == null ||
          !ahora.isBefore(revisionHasta!));
  String get encargado =>
      perfil?.institucion == institucion && perfil?.vigente == true
      ? perfil!.responsable
      : 'Coordinación de brigada';

  String get reto {
    final tipo = solicitud == 'Solicitar no aplica' ? 'EXCLUSION' : 'CIERRE';
    final huella = sha256.convert(
      utf8.encode(
        jsonEncode([
          id,
          autor,
          institucion,
          territorio,
          solicitud,
          ultimoEvento,
          if (controlado) perfil?.secuencia,
          politica,
          fase,
          revision,
          regla,
          inicio.millisecondsSinceEpoch,
        ]),
      ),
    );
    return 'NLG1-$tipo-$huella';
  }

  final String regla, nivel;
  final String? institucion, territorio, _destino;
  final List<int?> plazos;
  final bool revisar, fueraTabla;
  String get codigo => 'NLG-${id.substring(id.length - 12).toUpperCase()}';
  Uri? get sms => destino == null
      ? null
      : Uri(
          scheme: 'sms',
          path: destino,
          query:
              'body=${Uri.encodeComponent("Caso $codigo. Solicito contacto por el canal institucional. Confirme recepción con este código.")}',
        );
  DateTime? get proximo {
    final i = fasesGestion.indexOf(fase);
    if (i < 0 || i > 2) return null;
    final ms = plazos[i];
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  String get meta => switch (fase) {
    'Detectada' => 'Notificar',
    'Notificada' => 'Remitir',
    'Remitida' => 'Verificar atención',
    _ => 'Sin plazo siguiente',
  };
  String get descripcion =>
      fase == 'Cerrada' ? 'Cerrada administrativamente' : fase;
  final String id, autor, nombre, motivo, fase;
  final String? accion;
  final DateTime inicio;
  final DateTime? limite;
  final int revision;
  final int? evaluacion;
  bool get activa => fase != 'Cerrada' && fase != 'No aplica';
  bool get sinGestion => accion == null || accion == 'SMS preparado';
  bool vencida(DateTime ahora) {
    final t = proximo ?? (sinGestion ? limite : null);
    return activa &&
        ((t != null && !ahora.isBefore(t)) ||
            (revisar &&
                revisionHasta != null &&
                !ahora.isBefore(revisionHasta!)));
  }

  bool retraso(DateTime ahora) =>
      activa && proximo != null && !ahora.isBefore(proximo!);
  List<String> get opciones => !activa
      ? []
      : [
          if (fase != 'Atendida' || !revisar)
            fasesGestion[fasesGestion.indexOf(fase) + 1],
          for (final a in accionesGestion)
            if (a != 'SMS preparado' &&
                (a != 'Solicitar no aplica' ||
                    (fase == 'Detectada' && !revisar)) &&
                (a != 'Pérdida de seguimiento' || retraso(DateTime.now())) &&
                (a != 'Remisión vencida sin atención' ||
                    (fase == 'Remitida' && retraso(DateTime.now()))))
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
    String regla = 'legado.v1',
    String nivel = 'sin nivel',
    String perfil = const String.fromEnvironment('RUTAS_GESTION_JSON'),
  }) async {
    _exigir(uid);
    if (borrador.isEmpty ||
        motivo.trim().isEmpty ||
        plazo?.isNegative == true) {
      throw ArgumentError('Detección inválida');
    }
    await (await _base).transaction((tx) async {
      _exigir(uid);
      final ninos = await tx.rawQuery(
        'SELECT comunidad FROM ninos WHERE id=? AND autor_uid=?',
        [nino, uid],
      );
      if (ninos.isEmpty) {
        throw StateError('Ficha no disponible');
      }
      final filas = await tx.query(
        'gestiones',
        where: 'autor=? AND borrador=? AND motivo=?',
        whereArgs: [uid, borrador, motivo],
      );
      if (filas.isNotEmpty) return;
      final id = generarUuidLocal('gestion');
      final firmado = await _perfil(tx);
      final zona = (ninos.single['comunidad'] as String).trim();
      final ruta = RutaAlerta.buscar(
        ninos.single['comunidad'] as String,
        nivel,
        perfil: PerfilFirmado.raiz.isEmpty
            ? perfil
            : firmado?.habilita(uid, firmado.institucion, zona) == true
            ? firmado!.rutas
            : '',
      );
      int? meta(int i) => ruta == null
          ? null
          : ahora
                .add(Duration(minutes: ruta.minutos[i]))
                .millisecondsSinceEpoch;
      await tx.insert('gestiones', {
        'id': id,
        'autor': uid,
        'nino': nino,
        'borrador': borrador,
        'motivo': motivo,
        'regla': regla,
        'nivel': nivel,
        'institucion': ruta?.institucion,
        'politica': ruta?.politica,
        'revision_minutos': ruta?.revision,
        'territorio': zona,
        'destino': ruta?.telefono,
        'notificar': meta(0),
        'remitir': meta(1),
        'atender': meta(2),
        'inicio': ahora.millisecondsSinceEpoch,
        'limite': plazo == null
            ? null
            : ahora.add(plazo).millisecondsSinceEpoch,
      });
      await _evento(tx, {
        'gestion': id,
        'autor': uid,
        'instante': ahora.millisecondsSinceEpoch,
        'accion': 'Detectada',
        'evidencia': motivo,
      });
    });
  }

  Future<void> marcarFueraTabla(String uid, String borrador) async {
    _exigir(uid);
    await (await _base).update(
      'gestiones',
      {'fuera_tabla': 1},
      where: 'autor=? AND borrador=? AND evaluacion IS NULL',
      whereArgs: [uid, borrador],
    );
  }

  Future<List<Gestion>> gestiones(String uid) async {
    _exigir(uid);
    final filas = await (await _base).rawQuery(
      """
      SELECT g.*,COALESCE(n.nombres,g.nombre_resguardo) AS nombres,(SELECT e.evento FROM eventos_gestion e WHERE e.gestion=g.id AND e.autor=g.autor ORDER BY e.id DESC LIMIT 1) AS ultimo_evento FROM gestiones g LEFT JOIN ninos n ON n.id=g.nino AND n.autor_uid=g.autor
      WHERE (n.id IS NOT NULL OR g.nino IS NULL) AND g.autor=? ORDER BY g.limite IS NULL, g.limite, g.inicio
    """,
      [uid],
    );
    _exigir(uid);
    final politica = await _perfil(await _base);
    _exigir(uid);
    return filas.map((r) => Gestion(r, politica)).toList();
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
        (accion == 'SMS preparado'
            ? g.sms == null
            : !g.opciones.contains(accion))) {
      throw ArgumentError('Acción o evidencia inválida');
    }
    await (await _base).transaction((tx) async {
      _exigir(g.autor);
      if (accion == 'SMS preparado' && g.controlado) {
        final perfil = await _perfil(tx);
        if (perfil == null ||
            perfil.secuencia != g.perfil?.secuencia ||
            g.sms == null) {
          throw StateError('Actualiza la ruta');
        }
      }
      final solicitud = accion.startsWith('Solicitar ');
      final ahora = DateTime.now();
      final cambio = fasesGestion.contains(accion) && !solicitud;
      final n = await tx.update(
        'gestiones',
        {
          if (cambio) 'fase': accion,
          if (solicitud) 'revision_pendiente': 1,
          if (solicitud) 'solicitud': accion,
          if (solicitud)
            'revision_hasta': g.revisionMinutos == null
                ? null
                : ahora
                      .add(Duration(minutes: g.revisionMinutos!))
                      .millisecondsSinceEpoch,
          if (accion != 'SMS preparado' || g.sinGestion) 'accion': accion,
          'revision': g.revision + 1,
        },
        where: 'id=? AND autor=? AND fase=? AND revision=?',
        whereArgs: [g.id, g.autor, g.fase, g.revision],
      );
      if (n != 1) throw StateError('Actualiza la cola antes de continuar');
      await _evento(tx, {
        'gestion': g.id,
        'autor': g.autor,
        'instante': DateTime.now().millisecondsSinceEpoch,
        'accion': accion,
        'evidencia': nota.trim(),
      });
    });
  }

  Future<void> _evento(Transaction tx, Map<String, Object?> datos) async {
    final origen = (await tx.query('identidad_cola')).single['origen'];
    final ultimo = await tx.query(
      'eventos_gestion',
      columns: ['evento'],
      where: 'gestion=? AND autor=?',
      whereArgs: [datos['gestion'], datos['autor']],
      orderBy: 'id DESC',
      limit: 1,
    );
    await tx.insert('eventos_gestion', {
      ...datos,
      'evento': generarUuidLocal('evt'),
      'dispositivo': origen,
      'padre': ultimo.isEmpty ? null : ultimo.single['evento'],
      'responsable': datos['responsable'] ?? datos['autor'],
    });
  }

  Future<void> revisarSolicitud(Gestion solicitada, String respuesta) async {
    _exigir(solicitada.autor);
    await (await _base).transaction((tx) async {
      final fila = (await tx.rawQuery(
        'SELECT g.*,COALESCE(n.nombres,g.nombre_resguardo) AS nombres,(SELECT e.evento FROM eventos_gestion e WHERE e.gestion=g.id AND e.autor=g.autor ORDER BY e.id DESC LIMIT 1) AS ultimo_evento FROM gestiones g LEFT JOIN ninos n ON n.id=g.nino AND n.autor_uid=g.autor WHERE g.id=? AND g.autor=? AND g.revision=?',
        [solicitada.id, solicitada.autor, solicitada.revision],
      )).single;
      final g = Gestion(fila, await _perfil(tx));
      final supervisor = g.supervisor;
      if (!g.activa ||
          !g.revisar ||
          g.solicitud == null ||
          g.ultimoEvento == null ||
          supervisor == null) {
        throw StateError('Sin revisión autorizada');
      }
      final resultado = await supervisor.validar(g.reto, respuesta);
      _exigir(g.autor);
      final exclusion = g.solicitud == 'Solicitar no aplica';
      if (resultado.aprobar &&
          g.fase != (exclusion ? 'Detectada' : 'Atendida')) {
        throw StateError('Fase incompatible');
      }
      final fase = exclusion ? 'No aplica' : 'Cerrada';
      final accion = resultado.aprobar ? fase : 'Solicitud rechazada';
      await tx.update(
        'gestiones',
        {
          'fase': resultado.aprobar ? fase : g.fase,
          'accion': accion,
          'revision': g.revision + 1,
          'revision_pendiente': 0,
          'solicitud': null,
          'revision_hasta': null,
        },
        where: 'id=? AND autor=?',
        whereArgs: [g.id, g.autor],
      );
      await _evento(tx, {
        'gestion': g.id,
        'autor': g.autor,
        'instante': DateTime.now().millisecondsSinceEpoch,
        'accion': accion,
        'evidencia': resultado.motivo,
        'responsable': supervisor.uid,
        'firma': respuesta,
      });
      _exigir(g.autor);
    });
  }
}
