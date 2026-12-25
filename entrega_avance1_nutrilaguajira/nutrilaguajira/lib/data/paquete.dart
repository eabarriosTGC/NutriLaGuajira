part of 'repositorio.dart';

/// Instantánea portátil, nunca la clave que abre SQLite.
extension Resguardo on Repositorio {
  static const maxBytes = 8 * 1024 * 1024;
  void _validarCuenta(String uid) {
    if (uid.isEmpty || uid.startsWith('local:') || autorActual != uid) {
      throw StateError('Se requiere la cuenta original');
    }
  }

  Future<({Uint8List archivo, String clave})> resguardar(String uid) async {
    _validarCuenta(uid);
    final datos = await (await _base).transaction((tx) async {
      final filas = await tx.rawQuery(
        'SELECT g.*,COALESCE(n.uuid,g.ficha_resguardo) AS ficha,COALESCE(n.nombres,g.nombre_resguardo) AS nombres FROM gestiones g LEFT JOIN ninos n ON g.nino=n.id AND n.autor_uid=g.autor WHERE g.autor=?',
        [uid],
      );
      if (filas.isEmpty) throw StateError('Cola vacía');
      final eventos = await tx.rawQuery(
        'SELECT e.* FROM eventos_gestion e JOIN gestiones g ON g.id=e.gestion AND g.autor=e.autor WHERE e.autor=? ORDER BY e.id',
        [uid],
      );
      return jsonEncode({
        'fecha': DateTime.now().toUtc().toIso8601String(),
        if (PerfilFirmado.raiz.isNotEmpty)
          'perfilSecuencia': (await _perfil(tx))?.secuencia,
        'gestiones': filas,
        'eventos': eventos,
      });
    });
    _validarCuenta(uid);
    final aes = AesGcm.with256bits();
    final key = await aes.newSecretKey();
    final clave = base64UrlEncode(await key.extractBytes());
    final bytes = utf8.encode(datos);
    if (bytes.length > maxBytes - 28) {
      throw StateError('Paquete demasiado grande');
    }
    final caja = await aes.encrypt(
      bytes,
      secretKey: key,
      aad: utf8.encode('NLG/1/$uid'),
    );
    _validarCuenta(uid);
    return (archivo: Uint8List.fromList(caja.concatenation()), clave: clave);
  }

  Future<Map<String, dynamic>> consultarResguardo(
    String uid,
    List<int> archivo,
    String clave,
  ) async {
    _validarCuenta(uid);
    if (archivo.length < 28 ||
        archivo.length > maxBytes ||
        clave.length != 44) {
      throw const FormatException();
    }
    final aes = AesGcm.with256bits();
    final caja = SecretBox.fromConcatenation(
      archivo,
      nonceLength: 12,
      macLength: 16,
    );
    final bytes = await aes.decrypt(
      caja,
      secretKey: SecretKey(base64Url.decode(clave)),
      aad: utf8.encode('NLG/1/$uid'),
    );
    _validarCuenta(uid);
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }
}

extension Perfiles on Repositorio {
  Future<PerfilFirmado?> _perfil(DatabaseExecutor db) async {
    final filas = await db.query(
      'perfiles_firmados',
      orderBy: 'secuencia DESC',
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return PerfilFirmado.leer(filas.first['paquete'] as String);
  }

  Future<String> instalarPerfil(String uid, String texto) async {
    _validarCuenta(uid);
    final nuevo = await PerfilFirmado.leer(texto);
    if (!nuevo.vigente) throw StateError('Perfil vencido');
    return (await _base).transaction((tx) async {
      final previo = await _perfil(tx);
      if (previo != null &&
          (nuevo.secuencia <= previo.secuencia ||
              nuevo.institucion != previo.institucion ||
              !(nuevo.datos['revocadas'] as List).toSet().containsAll(
                previo.datos['revocadas'] as List,
              ))) {
        throw StateError('Perfil anterior o incompatible');
      }
      _validarCuenta(uid);
      await tx.insert('perfiles_firmados', {
        'secuencia': nuevo.secuencia,
        'paquete': texto,
      });
      _validarCuenta(uid);
      return '${nuevo.institucion} · versión ${nuevo.secuencia}';
    });
  }
}

/// El llamador selecciona una alerta. Se autentica el fichero de nuevo y se
/// lee la cola dentro de la transacción, sin confiar en la previsualización.
extension Continuidad on Repositorio {
  Future<bool> continuarAlerta(
    String uid,
    List<int> archivo,
    String clave,
    String id,
  ) async {
    final datos = await consultarResguardo(uid, archivo, clave);
    final r = Map<String, Object?>.from(
      (datos['gestiones'] as List).singleWhere((x) => x['id'] == id),
    );
    final g = Gestion(r);
    final ficha = r['ficha'];
    final externos = [
      for (final e in datos['eventos'] as List)
        if (e['gestion'] == id) Map<String, Object?>.from(e),
    ];
    if (g.autor != uid ||
        ficha is! String ||
        ficha.isEmpty ||
        !g.activa ||
        g.revisar ||
        !id.startsWith('gestion-')) {
      throw StateError('Requiere revisión');
    }
    return (await _base).transaction((tx) async {
      _validarCuenta(uid);
      final perfil = await _perfil(tx);
      if (perfil == null ||
          !perfil.habilita(uid, g.institucion, g.territorio)) {
        throw StateError('Falta perfil vigente');
      }
      final actual = await tx.rawQuery(
        'SELECT g.*,COALESCE(n.uuid,g.ficha_resguardo) AS ficha FROM gestiones g LEFT JOIN ninos n ON g.nino=n.id AND n.autor_uid=g.autor WHERE g.id=?',
        [id],
      );
      if (actual.isNotEmpty) {
        final a = actual.single;
        if (a['revision_pendiente'] == 1 ||
            a['fase'] == 'Cerrada' ||
            a['fase'] == 'No aplica' ||
            [
              'autor',
              'ficha',
              'territorio',
              'institucion',
              'regla',
              'motivo',
              'inicio',
              'politica',
              'notificar',
              'remitir',
              'atender',
              'nivel',
              'borrador',
            ].any((k) => a[k] != r[k])) {
          throw StateError('Conflicto de identidad o política');
        }
      }
      final local = await tx.query(
        'eventos_gestion',
        where: 'autor=? AND gestion=?',
        whereArgs: [uid, id],
      );
      final entrante = Conciliacion.unir(uid, id, [], externos);
      final total = Conciliacion.unir(uid, id, local, externos);
      if (entrante.fase != g.fase ||
          total.fase == null ||
          externos.any(
            (e) =>
                e['responsable'] != uid ||
                e['firma'] != null ||
                (e['accion'] as String).startsWith('Solicitar '),
          )) {
        throw StateError('Conciliación manual');
      }
      final conocidos = local.map((e) => e['evento']).toSet();
      final faltan = total.eventos
          .where((e) => !conocidos.contains(e['evento']))
          .toList();
      if (faltan.isEmpty) return false;
      if (local.length !=
          total.eventos
              .takeWhile((e) => conocidos.contains(e['evento']))
              .length) {
        throw StateError('Rama incompatible');
      }
      final ultima = total.eventos.lastWhere(
        (e) => e['accion'] != 'SMS preparado',
        orElse: () => total.eventos.last,
      );
      final estado = {
        'fase': total.fase,
        'accion': ultima['accion'] == 'Detectada' ? null : ultima['accion'],
        'revision': total.eventos.length - 1,
      };
      if (actual.isEmpty) {
        await tx.insert('gestiones', {
          for (final k in [
            'id',
            'autor',
            'borrador',
            'motivo',
            'inicio',
            'limite',
            'nivel',
            'regla',
            'politica',
            'territorio',
            'institucion',
            'notificar',
            'remitir',
            'atender',
            'revision_minutos',
            'fuera_tabla',
          ])
            k: r[k],
          'ficha_resguardo': ficha,
          'nombre_resguardo': g.nombre,
          ...estado,
        });
      } else {
        await tx.update(
          'gestiones',
          estado,
          where: 'id=? AND autor=?',
          whereArgs: [id, uid],
        );
      }
      for (final e in faltan) {
        await tx.insert('eventos_gestion', {
          for (final k in [
            'gestion',
            'autor',
            'instante',
            'accion',
            'evidencia',
            'evento',
            'dispositivo',
            'padre',
            'responsable',
          ])
            k: e[k],
        });
      }
      _validarCuenta(uid);
      return true;
    });
  }
}
