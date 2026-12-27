// Sistem, il design system dei disegni approvati, nel solo tema scuro: i neutri caldi «Nordic Roots», i colori
// dei grafici e i tre caratteri che l'app si porta dietro (pubspec.yaml).
import 'package:flutter/material.dart';

abstract final class Sistem {
  static const n000 = Color(0xFFFBFAF8), n050 = Color(0xFFF1EEE9), n100 = Color(0xFFE7E2D9), n150 = Color(0xFFD9D2C6);
  static const n300 = Color(0xFFB3ADA2), n400 = Color(0xFF948E83), n500 = Color(0xFF7A756D), n600 = Color(0xFF5F5A52);
  static const n700 = Color(0xFF463F38), n800 = Color(0xFF2B2A28), n850 = Color(0xFF1F1D1B), n900 = Color(0xFF141311);

  /// Il fondo della pagina, le schede bordate, i riquadri pieni e i fogli.
  static const fondo = n900, scheda = n850, riquadro = n800;

  /// I numeri e i nomi, il testo, la seconda riga. Sui riquadri la seconda riga è [medio]: lì [tenue] non
  /// arriva al contrasto che serve per leggere una scritta piccola.
  static const forte = n050, testo = n100, medio = n300, tenue = n400;

  static const bordo = n800, bordoForte = n600;

  /// L'azione principale: quasi bianca, con la scritta scura.
  static const azione = n050, azioneSopra = n000, azionePremuta = n150, suAzione = n900;

  /// Il velo sul fondo di quello che si tocca, sotto il puntatore e alla pressione, e il contorno di chi ci
  /// arriva da tastiera.
  static const sopra = Color(0x12F1EEE9), premuto = Color(0x1FF1EEE9), anello = Color(0x59F1EEE9);

  static const muschio = Color(0xFF8CA183), ruggine = Color(0xFFC06B54);

  static const raggio = 10.0, raggioFoglio = 14.0;

  static const curva = Cubic(.2, .6, .2, 1);
  static const rapida = Duration(milliseconds: 120), normale = Duration(milliseconds: 180);
}

/// Il colore di una categoria: `colore` da 1 a 8, 0 il neutro. I primi quattro sono quelli dei grafici di Sistem.
/// Gli altri sono scelti a misura: più chiari dei primi, così ogni coppia nuova resta distinta anche per chi
/// confonde il rosso e il verde. Per lo stesso motivo il neutro è un grado più scuro che nel disegno, dove si
/// confondeva con il muschio.
Color coloreCategoria(int colore) => switch (colore) {
  1 => Sistem.muschio,
  2 => const Color(0xFF7E99A8),
  3 => const Color(0xFFC79A5C),
  4 => Sistem.ruggine,
  5 => const Color(0xFFA0AAE1),
  6 => const Color(0xFFDACB8F),
  7 => const Color(0xFFD5ABAF),
  8 => const Color(0xFFA9D2E5),
  _ => Sistem.n500,
};

/// Le scritte: misura in punti, interlinea come rapporto.
abstract final class Stile {
  static TextStyle testo(
    double misura, {
    Color colore = Sistem.testo,
    FontWeight peso = FontWeight.w400,
    double alto = 1.5,
  }) => _di('IBM Plex Sans', misura, colore, peso, alto);

  /// I nomi delle righe e dei riquadri.
  static TextStyle nome(double misura, {Color colore = Sistem.forte}) =>
      testo(misura, colore: colore, peso: FontWeight.w600);

  /// I titoli, con le lettere un po' più vicine.
  static TextStyle titolo(double misura) =>
      _di('Schibsted Grotesk', misura, Sistem.forte, FontWeight.w700, 1.1).copyWith(letterSpacing: -.02 * misura);

  /// I numeri: ogni cifra è larga uguale, così gli importi stanno in colonna.
  static TextStyle numeri(double misura, {Color colore = Sistem.forte, double alto = 1.5}) =>
      _di('IBM Plex Mono', misura, colore, FontWeight.w400, alto);

  static TextStyle _di(String famiglia, double misura, Color colore, FontWeight peso, double alto) => TextStyle(
    fontFamily: famiglia,
    fontSize: misura,
    fontWeight: peso,
    height: alto,
    // da dire: altrimenti Material allarga un po' le lettere
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
    color: colore,
  );
}

/// Zero per chi ha chiesto al telefono meno movimento.
Duration durata(BuildContext context, Duration d) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

ThemeData temaScuro() {
  OutlineInputBorder bordo(Color colore) => OutlineInputBorder(
    // lo spazio per un'etichetta nel bordo, che qui non c'è mai
    gapPadding: 0,
    borderRadius: BorderRadius.circular(Sistem.raggio),
    borderSide: BorderSide(color: colore),
  );
  return ThemeData(
    brightness: Brightness.dark,
    fontFamily: 'IBM Plex Sans',
    colorScheme: const ColorScheme.dark(
      primary: Sistem.azione,
      onPrimary: Sistem.suAzione,
      secondary: Sistem.azione,
      onSecondary: Sistem.suAzione,
      surface: Sistem.fondo,
      onSurface: Sistem.testo,
      onSurfaceVariant: Sistem.medio,
      outline: Sistem.bordoForte,
      outlineVariant: Sistem.bordo,
      error: Sistem.forte,
      onError: Sistem.suAzione,
    ),
    scaffoldBackgroundColor: Sistem.fondo,
    canvasColor: Sistem.fondo,
    dividerColor: Sistem.bordo,
    // Niente onde: quello che si tocca cambia fondo, e basta
    splashFactory: NoSplash.splashFactory,
    highlightColor: Sistem.premuto,
    hoverColor: Sistem.sopra,
    // Le stesse misure sul telefono e sul computer
    visualDensity: VisualDensity.standard,
    iconTheme: const IconThemeData(color: Sistem.testo),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Sistem.forte,
      selectionColor: Sistem.n700,
      selectionHandleColor: Sistem.n300,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: Sistem.scheda,
      hoverColor: Colors.transparent,
      contentPadding: const EdgeInsets.all(12),
      hintStyle: Stile.testo(16, colore: Sistem.n500),
      border: bordo(Sistem.bordoForte),
      enabledBorder: bordo(Sistem.bordoForte),
      focusedBorder: bordo(Sistem.forte),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Sistem.n050,
      actionTextColor: Sistem.n900,
      contentTextStyle: Stile.testo(14, colore: Sistem.n900),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sistem.raggio)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Sistem.n050, borderRadius: BorderRadius.circular(4)),
      textStyle: Stile.testo(12, colore: Sistem.n900),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      waitDuration: const Duration(milliseconds: 500),
      // il nome lo dice già il pulsante
      excludeFromSemantics: true,
    ),
    datePickerTheme: DatePickerThemeData(
      dayStyle: Stile.numeri(14),
      weekdayStyle: Stile.testo(13, colore: Sistem.medio),
      yearStyle: Stile.numeri(14),
      todayBorder: const BorderSide(color: Sistem.bordoForte),
      todayForegroundColor: const WidgetStateProperty.fromMap({
        WidgetState.selected: Sistem.suAzione,
        WidgetState.any: Sistem.forte,
      }),
    ),
  );
}
