import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/services/conciliacion.dart';

void main() {
  Map<String, Object?> e(String id, String? padre, String accion, int hora) => {
    'evento': id,
    'padre': padre,
    'accion': accion,
    'instante': hora,
    'gestion': 'g',
    'autor': 'ana',
    'dispositivo': hora.isEven ? 'A' : 'B',
  };
  final a = e('a', null, 'Detectada', 20);
  final b = e('b', 'a', 'Notificada', 15);
  final c = e('c', 'b', 'Remitida', 10);
  test('Una extensión causal gana al reloj y repetir no duplica', () {
    final r = Conciliacion.unir('ana', 'g', [b, a], [a, b, c]);
    expect(r.fase, 'Remitida');
    expect(r.eventos, [a, b, c]);
    expect(Conciliacion.unir('ana', 'g', [c, b, a], [a, b]).eventos, r.eventos);
  });
  test('No decide entre ramas ni descarta evidencia', () {
    final r = Conciliacion.unir(
      'ana',
      'g',
      [a, b],
      [a, e('x', 'a', 'No localizado', 35)],
    );
    expect(r.fase, isNull);
    expect(r.eventos, hasLength(3));
    final choque = Conciliacion.unir(
      'ana',
      'g',
      [a, b],
      [
        {...b, 'evidencia': 'otra'},
      ],
    );
    expect(choque.conflicto, isNotNull);
    expect(choque.eventos, hasLength(3));
  });
  test('Sin saltos, sin cierre implícito, sin cruces de cuenta', () {
    expect(Conciliacion.unir('ana', 'g', [a], [c]).fase, isNull);
    expect(
      Conciliacion.unir('ana', 'g', [a], [e('x', 'a', 'Cerrada', 30)]).fase,
      isNull,
    );
    expect(() => Conciliacion.unir('luis', 'g', [a], []), throwsStateError);
  });
}
