// Herramienta de apoyo (no forma parte de la app).
//
// Siembra el **directorio administrado de receptores** del piloto en el
// emulador de Firestore, con **bypass de owner**. No usa Admin SDK, no usa la
// app y no toca Firebase de producción: solo el proyecto demo del emulador.
//
// Qué escribe (S1.1, S1.2, S1.3):
//   directorio_admin/{ADMIN_UID}      -> {activo: true} (allowlist de admin)
//   receptores/{UID}                 -> {nombre, institucion, municipio, cargo,
//                                        activo, actualizadoEn}
//
// Los documentos son ficticios (SC.2). Se incluye un receptor con
// `activo: false` para poder probar la baja entre captura y subida.
//
// Los UID los genera el emulador de Firebase Auth, no este script.
//
// Uso (con el emulador ya corriendo):
//   firebase emulators:start --only auth,firestore --project nutrilaguajira
//
//   El proyecto debe ser el del APK (`android/app/google-services.json`): en
//   Android la app por defecto la crea ese archivo y `Firebase.initializeApp`
//   la reutiliza ignorando sus opciones, así que el emulador tiene que servir
//   ese mismo proyecto o el directorio sembrado queda en otro namespace y las
//   reglas ven `receptores/{uid}` inexistente.
//
//   # 1) Crear las cuentas en Auth Emulator y anotar el "localId" de cada una.
//   #    (También se pueden crear desde la UI del emulador en
//   #     http://127.0.0.1:4000/auth)
//   curl -s -X POST \
//     "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key" \
//     -H 'Content-Type: application/json' \
//     -d '{"email":"admin@test.local","password":"secreta123","returnSecureToken":true}'
//   #    Respuesta: { "localId": "<UID de la cuenta>", ... }
//
//   # 2) Sembrar el directorio con esos UID.
//   dart run tool/sembrar_directorio_emulador.dart \
//     --admin  <UID admin> \
//     --receptor <UID Luis> \
//     --receptor <UID María> \
//     --deshabilitado <UID de baja>
//
//   # 3) Dar de baja a un receptor (idempotente: reescribe el documento).
//   dart run tool/sembrar_directorio_emulador.dart \
//     --admin <UID admin> --receptor <UID Luis> --receptor <UID María> \
//     --deshabilitado <UID Luis>
//
// Variables de entorno equivalentes (los argumentos tienen prioridad):
//   ADMIN_UID=<uid>
//   RECEPTOR_UIDS=<uid>,<uid>[,<uid>]
//   RECEPTORES_DESHABILITADOS=<uid>
//   EMULATOR_HOST=127.0.0.1        (host del emulador de Firestore)
//   EMULATOR_PROJECT=nutrilaguajira
//
// El bypass de owner es la cabecera `Authorization: Bearer owner`, que el
// emulador acepta sin evaluar `firestore.rules`. Así se siembra la allowlist
// `directorio_admin/{uid}` sin panel administrativo (SC.3) y sin Admin SDK.
//
// Reejecutarlo sobrescribe los mismos documentos: no duplica nada.
import 'dart:convert';
import 'dart:io';

/// Puerto por defecto del emulador de Firestore (ver `firebase.json` del
/// arnés de integración y `tool/ejecutar_integracion_firebase.sh`).
const int _puertoFirestore = 8081;

/// Proyecto del emulador: el mismo que usa el APK
/// (`android/app/google-services.json`) y `tool/ejecutar_integracion_firebase.sh`.
const String _proyectoPorDefecto = 'nutrilaguajira';

/// Perfiles ficticios. El orden define qué perfil recibe cada UID habilitado.
const List<Map<String, String>> _perfilesHabilitados = [
  {
    'nombre': 'Luis Ipuana',
    'institucion': 'IPS Uribia — ficticia',
    'municipio': 'Uribia',
    'cargo': 'Médico',
  },
  {
    'nombre': 'María Uriana',
    'institucion': 'Centro de Salud Manaure — ficticio',
    'municipio': 'Manaure',
    'cargo': 'Enfermera',
  },
  {
    'nombre': 'José Epieyu',
    'institucion': 'Hospital Riohacha — ficticio',
    'municipio': 'Riohacha',
    'cargo': 'Nutricionista',
  },
];

const Map<String, String> _perfilDeshabilitado = {
  'nombre': 'Receptor de prueba dado de baja',
  'institucion': 'IPS Maicao — ficticia',
  'municipio': 'Maicao',
  'cargo': 'Promotor',
};

const String _uso = '''
Siembra el directorio administrado de receptores en el emulador de Firestore.

Uso:
  dart run tool/sembrar_directorio_emulador.dart \\
    --admin <uid> --receptor <uid> --receptor <uid> --deshabilitado <uid>

Opciones:
  --admin <uid>         UID de la cuenta administradora del directorio.
  --receptor <uid>      UID de un receptor habilitado (2 a 3 veces).
  --deshabilitado <uid> UID del receptor con activo: false (una vez).
  --help                Muestra esta ayuda.

Variables de entorno (los argumentos tienen prioridad):
  ADMIN_UID, RECEPTOR_UIDS (separados por coma),
  RECEPTORES_DESHABILITADOS (separados por coma),
  EMULATOR_HOST (default 127.0.0.1), EMULATOR_PROJECT
  (default $_proyectoPorDefecto).''';

Future<void> main(List<String> argumentos) async {
  final List<String> habilitados;
  final List<String> deshabilitados;
  final String? admin;
  final String host;
  final String proyecto;

  try {
    if (argumentos.contains('--help') || argumentos.contains('-h')) {
      stdout.writeln(_uso);
      return;
    }
    final opciones = _leerArgumentos(argumentos);
    if (opciones.containsKey('desconocida')) {
      throw _ErrorUso(
        'Argumento no reconocido: --${opciones['desconocida']}.\n\n$_uso',
      );
    }
    admin = (opciones['admin']?.single ?? _entorno('ADMIN_UID'))?.trim();
    habilitados = _uids(opciones['receptor'] ?? _listaEntorno('RECEPTOR_UIDS'));
    deshabilitados = _uids(
      opciones['deshabilitado'] ?? _listaEntorno('RECEPTORES_DESHABILITADOS'),
    );
    host = (_entorno('EMULATOR_HOST') ?? '127.0.0.1').trim();
    proyecto = (_entorno('EMULATOR_PROJECT') ?? _proyectoPorDefecto).trim();

    if (admin == null || admin.isEmpty) {
      throw _ErrorUso('Falta --admin (UID administrador).\n\n$_uso');
    }
    if (habilitados.length < 2 || habilitados.length > 3) {
      throw _ErrorUso(
        'Se esperan entre 2 y 3 --receptor; llegaron ${habilitados.length}.'
        '\n\n$_uso',
      );
    }
    if (deshabilitados.length != 1) {
      throw _ErrorUso(
        'Se espera exactamente un --deshabilitado; llegaron '
        '${deshabilitados.length}.\n\n$_uso',
      );
    }
  } on _ErrorUso catch (error) {
    stderr.writeln(error.mensaje);
    exitCode = 64;
    return;
  }

  final sembrador = _Sembrador(host: host, proyecto: proyecto);
  final ahora = DateTime.now().toUtc().toIso8601String();
  stdout.writeln(
    'Sembrando directorio en http://$host:$_puertoFirestore '
    '(proyecto $proyecto) con bypass de owner…',
  );

  try {
    await sembrador.escribir('directorio_admin/$admin', <String, Object?>{
      'activo': true,
    });
    stdout.writeln('directorio_admin/$admin  activo=true');

    for (var i = 0; i < habilitados.length; i++) {
      final perfil = _perfilesHabilitados[i];
      final uid = habilitados[i];
      await sembrador.escribir('receptores/$uid', <String, Object?>{
        ...perfil,
        'activo': true,
        'actualizadoEn': ahora,
      });
      stdout.writeln(
        'receptores/$uid  activo=true  ${perfil['nombre']} · '
        '${perfil['institucion']} · ${perfil['municipio']} · '
        '${perfil['cargo']}',
      );
    }

    final uidBaja = deshabilitados.single;
    await sembrador.escribir('receptores/$uidBaja', <String, Object?>{
      ..._perfilDeshabilitado,
      'activo': false,
      'actualizadoEn': ahora,
    });
    stdout.writeln(
      'receptores/$uidBaja  activo=false  '
      '${_perfilDeshabilitado['nombre']} · '
      '${_perfilDeshabilitado['institucion']}',
    );

    stdout.writeln(
      'Listo. ${habilitados.length} receptor(es) habilitado(s), '
      '1 dado(s) de baja y 1 administrador del directorio.',
    );
  } on _ErrorSembrado catch (error) {
    stderr.writeln(error.mensaje);
    stderr.writeln(
      'Revisa que el emulador de Firestore esté corriendo en '
      'http://$host:$_puertoFirestore (firebase emulators:start '
      '--only auth,firestore --project $proyecto).',
    );
    exitCode = 1;
  } finally {
    sembrador.cerrar();
  }
}

/// Reparte `--clave valor` en listas, para admitir `--receptor` repetido.
Map<String, List<String>> _leerArgumentos(List<String> argumentos) {
  final opciones = <String, List<String>>{};
  const conValor = {'admin', 'receptor', 'deshabilitado'};
  for (var i = 0; i < argumentos.length; i++) {
    final argumento = argumentos[i];
    if (!argumento.startsWith('--')) {
      opciones.putIfAbsent('desconocida', () => <String>[]).add(argumento);
      continue;
    }
    final clave = argumento.substring(2);
    if (!conValor.contains(clave)) {
      opciones.putIfAbsent('desconocida', () => <String>[]).add(clave);
      continue;
    }
    if (i + 1 >= argumentos.length) {
      throw _ErrorUso('--$clave necesita un valor.\n\n$_uso');
    }
    opciones.putIfAbsent(clave, () => <String>[]).add(argumentos[++i]);
  }
  return opciones;
}

String? _entorno(String nombre) {
  final valor = Platform.environment[nombre];
  return (valor == null || valor.trim().isEmpty) ? null : valor;
}

List<String> _listaEntorno(String nombre) {
  final valor = _entorno(nombre);
  if (valor == null) return const <String>[];
  return valor.split(',');
}

List<String> _uids(List<String> crudos) {
  final limpios = crudos
      .map((uid) => uid.trim())
      .where((uid) => uid.isNotEmpty)
      .toList();
  final unicos = <String>[];
  for (final uid in limpios) {
    if (!unicos.contains(uid)) unicos.add(uid);
  }
  return unicos;
}

/// Cliente REST mínimo del emulador. `Authorization: Bearer owner` hace que el
/// emulador omita las reglas de seguridad: es el entorno de confianza (S1.2).
class _Sembrador {
  _Sembrador({required this.host, required this.proyecto});

  final String host;
  final String proyecto;
  final HttpClient _cliente = HttpClient();

  Future<void> escribir(String ruta, Map<String, Object?> campos) async {
    final url = Uri(
      scheme: 'http',
      host: host,
      port: _puertoFirestore,
      path: '/v1/projects/$proyecto/databases/(default)/documents/$ruta',
    );
    final HttpClientResponse respuesta;
    try {
      final peticion = await _cliente.patchUrl(url);
      peticion.headers.contentType = ContentType(
        'application',
        'json',
        charset: 'utf-8',
      );
      peticion.headers.set(HttpHeaders.authorizationHeader, 'Bearer owner');
      // `write()` codifica con latin1 y los perfiles ficticios usan guiones
      // largos («—»): se envían bytes UTF-8 explícitos.
      peticion.add(
        utf8.encode(jsonEncode(<String, Object?>{'fields': _campos(campos)})),
      );
      respuesta = await peticion.close();
    } on SocketException catch (error) {
      throw _ErrorSembrado('No se pudo conectar con el emulador: $error');
    }
    final cuerpo = await utf8.decoder.bind(respuesta).join();
    if (respuesta.statusCode != HttpStatus.ok) {
      throw _ErrorSembrado(
        'Firestore rechazó $ruta (${respuesta.statusCode}): $cuerpo',
      );
    }
  }

  void cerrar() => _cliente.close(force: true);
}

/// Convierte valores Dart a la forma `fields` de la API REST de Firestore.
Map<String, Object?> _campos(Map<String, Object?> campos) =>
    campos.map((clave, valor) => MapEntry(clave, _valor(valor)));

Map<String, Object?> _valor(Object? valor) {
  if (valor is bool) return <String, Object?>{'booleanValue': valor};
  if (valor is num) {
    return valor is int
        ? <String, Object?>{'integerValue': '$valor'}
        : <String, Object?>{'doubleValue': valor};
  }
  return <String, Object?>{'stringValue': '$valor'};
}

class _ErrorUso implements Exception {
  _ErrorUso(this.mensaje);

  final String mensaje;
}

class _ErrorSembrado implements Exception {
  _ErrorSembrado(this.mensaje);

  final String mensaje;
}
