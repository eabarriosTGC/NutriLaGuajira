import 'package:flutter/material.dart';

/// Factor de escala tipográfica del modo de alto contraste (S6.2).
const double escalaTipograficaAltoContraste = 1.2;

/// Semilla de marca compartida por el tema normal y el de alto contraste.
const Color semillaTema = Color(0xFF00695C);

/// Tema Material 3 de NutriLaGuajira.
///
/// Decision de diseño: se prefirio un tema claro por defecto porque la app se
/// usa en campo, muchas veces a plena luz del dia; el tema oscuro queda
/// disponible si el sistema lo pide. Se usa alto contraste y textos grandes
/// para favorecer la legibilidad de promotores y familias.
ThemeData construirTema(Brightness brillo) {
  final esquema = ColorScheme.fromSeed(
    seedColor: semillaTema,
    brightness: brillo,
    contrastLevel: 0.6,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    brightness: brillo,
    scaffoldBackgroundColor: brillo == Brightness.light
        ? const Color(0xFFF6F8F7)
        : null,
  );

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      backgroundColor: esquema.primary,
      foregroundColor: esquema.onPrimary,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: esquema.onPrimary,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: brillo == Brightness.light ? Colors.white : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: esquema.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(58),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: esquema.outlineVariant),
      ),
    ),
    listTileTheme: ListTileThemeData(
      // El color debe declararse explicitamente: un titleTextStyle sin color
      // deja el texto con el color por defecto (casi blanco) y el nombre del
      // infante se vuelve ilegible sobre la tarjeta clara.
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: esquema.onSurface,
      ),
    ),
  );
}

/// Tema de **alto contraste** para uso a plena luz del sol (S6.1-S6.2).
///
/// Parte del tema claro normal (misma identidad, `seedColor` [semillaTema]) y
/// lo endurece: fondo blanco puro, texto negro, tipografía
/// [escalaTipograficaAltoContraste] (1.2x) más grande y en negrita, botones más
/// altos y esquinas holgadas.
///
/// Se aplica la escala en `textTheme` (no en `MediaQuery`) para que sea
/// verificable desde las pruebas: `construirTemaAltoContraste().textTheme`.
ThemeData construirTemaAltoContraste() {
  final base = construirTema(Brightness.light);
  final esquema =
      ColorScheme.fromSeed(
        seedColor: semillaTema,
        brightness: Brightness.light,
        contrastLevel: 1,
      ).copyWith(
        onSurface: Colors.black,
        onSurfaceVariant: Colors.black,
        surface: Colors.white,
        outline: Colors.black,
      );

  final texto = _textoAltoContraste(base.textTheme);

  return base.copyWith(
    colorScheme: esquema,
    scaffoldBackgroundColor: Colors.white,
    canvasColor: Colors.white,
    textTheme: texto,
    primaryTextTheme: texto,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      titleTextStyle: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w900,
        color: Colors.white,
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.black, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.black, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(68),
        textStyle: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(66),
        side: const BorderSide(color: Colors.black, width: 2),
        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Colors.black, width: 2),
      ),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: TextStyle(
        fontSize: 18 * escalaTipograficaAltoContraste,
        fontWeight: FontWeight.w700,
        color: Colors.black,
      ),
      subtitleTextStyle: Typography.material2021().englishLike.bodyMedium!
          .copyWith(
            inherit: false,
            fontSize: 15 * escalaTipograficaAltoContraste,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
    ),
  );
}

/// Escala un [TextStyle] del tema normal: 1.2x el tamaño (si lo tiene), color
/// negro puro y, en cuerpo/títulos, negrita.
///
/// Se hace estilo por estilo —en vez de `TextTheme.apply`— porque algunos
/// estilos del tema base no declaran `fontSize` y `apply` lo exige.
TextStyle? _estiloAltoContraste(TextStyle? estilo, {bool negrita = false}) {
  if (estilo == null) return null;
  final tamano = estilo.fontSize;
  return estilo.copyWith(
    fontSize: tamano == null ? null : tamano * escalaTipograficaAltoContraste,
    fontWeight: negrita ? FontWeight.w700 : estilo.fontWeight,
    color: Colors.black,
  );
}

/// Escala tipográfica 1.2x del modo de alto contraste (body y title en w700).
///
/// La referencia de tamaños es la escala Material 3 (`englishLike`), porque el
/// tema normal de la app no declara `fontSize` y lo hereda; así el 1.2x es
/// explícito y verificable desde las pruebas.
TextTheme _textoAltoContraste(TextTheme base) =>
    base.merge(_escalado(Typography.material2021().englishLike));

TextTheme _escalado(TextTheme base) => base.copyWith(
  displayLarge: _estiloAltoContraste(base.displayLarge),
  displayMedium: _estiloAltoContraste(base.displayMedium),
  displaySmall: _estiloAltoContraste(base.displaySmall),
  headlineLarge: _estiloAltoContraste(base.headlineLarge, negrita: true),
  headlineMedium: _estiloAltoContraste(base.headlineMedium, negrita: true),
  headlineSmall: _estiloAltoContraste(base.headlineSmall, negrita: true),
  titleLarge: _estiloAltoContraste(base.titleLarge, negrita: true),
  titleMedium: _estiloAltoContraste(base.titleMedium, negrita: true),
  titleSmall: _estiloAltoContraste(base.titleSmall, negrita: true),
  bodyLarge: _estiloAltoContraste(base.bodyLarge, negrita: true),
  bodyMedium: _estiloAltoContraste(base.bodyMedium, negrita: true),
  bodySmall: _estiloAltoContraste(base.bodySmall, negrita: true),
  labelLarge: _estiloAltoContraste(base.labelLarge, negrita: true),
  labelMedium: _estiloAltoContraste(base.labelMedium, negrita: true),
  labelSmall: _estiloAltoContraste(base.labelSmall, negrita: true),
);
