import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/models/remision.dart';

/// Directorio del piloto (S1.1, S1.3, S1.4): un receptor habilitado conserva
/// institución, cargo y municipio tanto en SQLite como en Firestore, y expone
/// una segunda línea legible para el selector.
void main() {
  test('round-trip SQLite conserva institución, cargo y municipio', () {
    final original = ReceptorHabilitado(
      uid: 'uid-luis',
      nombre: 'Luis Ipuana',
      institucion: 'IPS Uribia — ficticia',
      municipio: 'Uribia',
      cargo: 'Médico',
      actualizadoEn: DateTime(2026, 12, 1, 9, 30),
    );

    final recuperado = ReceptorHabilitado.fromMap(original.toMap());

    expect(recuperado.uid, 'uid-luis');
    expect(recuperado.nombre, 'Luis Ipuana');
    expect(recuperado.institucion, 'IPS Uribia — ficticia');
    expect(recuperado.municipio, 'Uribia');
    expect(recuperado.cargo, 'Médico');
    expect(recuperado.activo, isTrue);
    expect(recuperado.actualizadoEn, DateTime(2026, 12, 1, 9, 30));
  });

  test('round-trip Firestore usa las claves camelCase del directorio', () {
    const original = ReceptorHabilitado(
      uid: 'uid-luis',
      nombre: 'Luis Ipuana',
      institucion: 'IPS Uribia — ficticia',
      municipio: 'Uribia',
      cargo: 'Médico',
    );

    final data = original.toFirestore();
    expect(data['institucion'], 'IPS Uribia — ficticia');
    expect(data['municipio'], 'Uribia');
    expect(data['cargo'], 'Médico');

    final recuperado = ReceptorHabilitado.fromFirestore('uid-luis', data);
    expect(recuperado.nombre, 'Luis Ipuana');
    expect(recuperado.institucion, 'IPS Uribia — ficticia');
    expect(recuperado.municipio, 'Uribia');
    expect(recuperado.cargo, 'Médico');
  });

  test('etiquetaSecundaria con institución, municipio y cargo no duplica separadores', () {
    const receptor = ReceptorHabilitado(
      uid: 'uid-luis',
      nombre: 'Luis Ipuana',
      institucion: 'IPS Uribia — ficticia',
      municipio: 'Uribia',
      cargo: 'Médico',
    );

    expect(
      receptor.etiquetaSecundaria,
      'IPS Uribia — ficticia · Uribia · Médico',
    );
  });

  test('etiquetaSecundaria sin municipio no deja separador colgando', () {
    const receptor = ReceptorHabilitado(
      uid: 'uid-luis',
      nombre: 'Luis Ipuana',
      institucion: 'IPS Uribia — ficticia',
      cargo: 'Médico',
    );

    expect(receptor.etiquetaSecundaria, 'IPS Uribia — ficticia · Médico');
  });

  test('un receptor legado sin institución no muestra segunda línea', () {
    const receptor = ReceptorHabilitado(uid: 'uid-legado', nombre: 'Luis');
    final desdeMap = ReceptorHabilitado.fromMap(<String, Object?>{
      'uid': 'uid-legado',
      'nombre': 'Luis',
      'activo': 1,
      'actualizado_en': DateTime(2026, 12, 1).toIso8601String(),
    });

    expect(receptor.etiquetaSecundaria, isEmpty);
    expect(desdeMap.institucion, isEmpty);
    expect(desdeMap.cargo, isNull);
    expect(desdeMap.municipio, isNull);
    expect(desdeMap.etiquetaSecundaria, isEmpty);
  });
}
