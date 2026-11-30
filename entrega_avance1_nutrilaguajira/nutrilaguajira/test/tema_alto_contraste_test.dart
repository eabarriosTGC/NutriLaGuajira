import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilaguajira/theme/tema.dart';

/// S6.1-S6.2: sistema de temas y tema de alto contraste.
///
/// El tema normal conserva su firma positional (15 pruebas del repo dependen de
/// ella); el alto contraste se pide con una función aparte para no romperla.
void main() {
  test('el tema normal sigue funcionando con la firma positional', () {
    expect(construirTema(Brightness.light).brightness, Brightness.light);
    expect(construirTema(Brightness.dark).brightness, Brightness.dark);
  });

  test('el tema de alto contraste usa fondo blanco puro y texto negro', () {
    final tema = construirTemaAltoContraste();

    expect(tema.scaffoldBackgroundColor, Colors.white);
    expect(tema.colorScheme.onSurface, Colors.black);
    expect(tema.brightness, Brightness.light);
  });

  test('el tema de alto contraste escala la tipografía 1.2x en negrita', () {
    // El tema normal no declara `fontSize` (lo hereda de Material), así que la
    // referencia es la escala Material 3 y el 1.2x se exige explícito.
    final baseMaterial =
        Typography.material2021().englishLike.bodyMedium!.fontSize!;
    final alto = construirTemaAltoContraste();

    expect(
      alto.textTheme.bodyMedium!.fontSize!,
      closeTo(baseMaterial * escalaTipograficaAltoContraste, 0.05),
    );
    expect(alto.textTheme.bodyMedium!.fontSize!, greaterThan(baseMaterial));
    expect(alto.textTheme.bodyMedium!.fontWeight, FontWeight.w700);
    expect(alto.textTheme.titleLarge!.fontWeight, FontWeight.w700);
  });

  test('el tema normal conserva el fondo y los botones de siempre', () {
    final normal = construirTema(Brightness.light);

    expect(normal.scaffoldBackgroundColor, const Color(0xFFF6F8F7));
    expect(
      normal.filledButtonTheme.style!.minimumSize!.resolve({})!.height,
      58,
    );
  });

  test('el tema de alto contraste agranda los botones por encima de 58 px', () {
    final tema = construirTemaAltoContraste();

    final altoFilled = tema.filledButtonTheme.style!.minimumSize!.resolve({})!;
    final altoOutlined = tema.outlinedButtonTheme.style!.minimumSize!.resolve(
      {},
    )!;

    expect(altoFilled.height, greaterThan(58));
    expect(altoOutlined.height, greaterThan(58));
  });
}
