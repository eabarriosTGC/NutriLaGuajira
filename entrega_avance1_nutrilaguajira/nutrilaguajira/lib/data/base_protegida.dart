import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cifrado;

/// Solo Android. Los ensayos FFI emplean una ruta inyectada independiente.
class BaseProtegida {
  static const _almacen = FlutterSecureStorage();
  static const _id = 'nutri.sqlite.v1';
  static Future<bool> _plana(File archivo) async {
    final h = await archivo.open();
    try {
      return latin1.decode(await h.read(16)) == 'SQLite format 3\x00';
    } finally {
      await h.close();
    }
  }

  static Future<void> _motor(Database db) async {
    final r = await db.rawQuery('PRAGMA cipher_version');
    if (r.isEmpty || r.first.values.first.toString().isEmpty) {
      throw StateError('SQLCipher no está disponible');
    }
    await db.rawQuery('SELECT count(*) FROM sqlite_master');
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _migrar(
    File original,
    String clave,
    OpenDatabaseOptions opciones,
  ) async {
    final ruta = original.path;
    final copia = File('$ruta.nueva');
    for (final sufijo in ['', '-wal', '-shm', '-journal']) {
      final previo = File('${copia.path}$sufijo');
      if (await previo.exists()) await previo.delete();
    }
    // La base original se mantiene hasta haber reabierto y verificado la copia.
    final antes = await openDatabase(ruta, singleInstance: false);
    late int version;
    try {
      await antes.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      final modo = await antes.rawQuery('PRAGMA journal_mode=DELETE');
      if (modo.first.values.first != 'delete') throw StateError('Base ocupada');
      version = await antes.getVersion();
      if (version < 1) throw StateError('Versión de origen no identificada');
    } finally {
      await antes.close();
    }
    final nueva = await cifrado.openDatabase(
      copia.path,
      password: clave,
      singleInstance: false,
      onConfigure: _motor,
    );
    try {
      await nueva.rawQuery('PRAGMA journal_mode=DELETE');
      await nueva.execute('PRAGMA foreign_keys=OFF');
      await nueva.execute('DROP TABLE IF EXISTS android_metadata');
      await nueva.execute("ATTACH DATABASE ? AS legado KEY ''", [ruta]);
      await nueva.rawQuery("SELECT sqlcipher_export('main','legado')");
      await nueva.setVersion(version);
      final tablas = await nueva.rawQuery(
        "SELECT name FROM legado.sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
      );
      for (final fila in tablas) {
        final nombre = (fila['name'] as String).replaceAll('"', '""');
        final conteo = await nueva.rawQuery(
          'SELECT (SELECT count(*) FROM main."$nombre") = (SELECT count(*) FROM legado."$nombre") AS coincide',
        );
        if (conteo.single['coincide'] != 1) {
          throw StateError('Copia incompleta');
        }
      }
      await nueva.execute('DETACH DATABASE legado');
    } finally {
      await nueva.close();
    }
    if (await _plana(copia)) throw StateError('Copia sin protección');
    // Incluso la actualización de esquema debe terminar antes del reemplazo.
    final actualizada = await cifrado.openDatabase(
      copia.path,
      password: clave,
      singleInstance: false,
      version: opciones.version,
      onConfigure: _motor,
      onUpgrade: opciones.onUpgrade,
    );
    await actualizada.close();
    final prueba = await cifrado.openDatabase(
      copia.path,
      password: clave,
      singleInstance: false,
      onConfigure: _motor,
    );
    try {
      final integridad = await prueba.rawQuery('PRAGMA integrity_check');
      if (await prueba.getVersion() != (opciones.version ?? version) ||
          (await prueba.rawQuery('PRAGMA foreign_key_check')).isNotEmpty ||
          integridad.single.values.first != 'ok') {
        throw StateError('Copia inválida');
      }
    } finally {
      await prueba.close();
    }
    for (final rutaBase in [ruta, copia.path]) {
      for (final ext in ['-wal', '-shm', '-journal']) {
        if (await File('$rutaBase$ext').exists()) {
          throw StateError('Transacción pendiente');
        }
      }
    }
    await copia.rename(ruta);
  }

  static Future<Database> abrir(
    String ruta,
    OpenDatabaseOptions opciones, {
    bool diagnosticoFicticio = false,
  }) async {
    try {
      final archivo = File(ruta);
      final existe = await archivo.exists();
      final plana = existe && await _plana(archivo);
      var clave = await _almacen.read(key: _id);
      if (clave == null) {
        if (existe && !plana) throw StateError('Clave ausente');
        final random = Random.secure();
        clave = base64UrlEncode(List.generate(32, (_) => random.nextInt(256)));
        await _almacen.write(key: _id, value: clave);
        if (await _almacen.read(key: _id) != clave) {
          throw StateError('No se guardó la clave');
        }
      }
      if (clave.length != 44) throw StateError('Clave inválida');
      if (plana) await _migrar(archivo, clave, opciones);
      return await cifrado.openDatabase(
        ruta,
        password: clave,
        version: opciones.version,
        onConfigure: _motor,
        onCreate: opciones.onCreate,
        onUpgrade: opciones.onUpgrade,
      );
    } catch (_) {
      if (diagnosticoFicticio) rethrow;
      throw StateError(
        'No se pudo abrir la base protegida. Conserva la instalación y solicita asistencia. No borres los datos.',
      );
    }
  }
}
