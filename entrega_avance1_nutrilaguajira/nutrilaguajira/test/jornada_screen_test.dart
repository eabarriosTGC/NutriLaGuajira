import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/data/repositorio.dart';
import 'package:nutrilaguajira/screens/jornada_screen.dart';

class _RepoJornadaFalso extends Repositorio {
  _RepoJornadaFalso(this.resumen);

  final ResumenJornada resumen;
  final List<DateTime> consultas = <DateTime>[];

  @override
  Future<ResumenJornada> resumenJornada(DateTime dia) async {
    consultas.add(dia);
    return resumen;
  }
}

void main() {
  testWidgets('La jornada muestra el día y los tres estados de remisión', (
    tester,
  ) async {
    final repo = _RepoJornadaFalso((
      fichas: 12,
      pendientes: 3,
      ninos: 5,
      mediciones: 7,
      porEnviar: 2,
      sinConfirmar: 1,
      recibidas: 4,
    ));

    await tester.pumpWidget(MaterialApp(home: JornadaScreen(repo: repo)));
    await tester.pumpAndSettle();

    expect(find.text('Fichas disponibles en este teléfono'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Pendientes de envío'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Enviadas, sin acuse todavía'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // El cierre del día queda más abajo en la lista: hay que desplazarse.
    await tester.scrollUntilVisible(
      find.text('Con recepción confirmada'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Con recepción confirmada'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);

    // Se consulta el día civil en curso, normalizado a medianoche.
    final dia = repo.consultas.single;
    final ahora = DateTime.now();
    expect(dia.year, ahora.year);
    expect(dia.month, ahora.month);
    expect(dia.day, ahora.day);
    expect(dia.hour, 0);
    expect(dia.minute, 0);
    expect(dia.second, 0);
  });
}
