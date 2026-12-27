// Gli importi: sempre centesimi interi, scritti all'italiana solo quando si mostrano.

/// 92285 → «922,85», con [simbolo] «€ 922,85»; i negativi con il segno meno vero: «−22,00».
String euro(int centesimi, {bool simbolo = false}) {
  final n = centesimi.abs();
  final testo = '${_migliaia(n ~/ 100)},${(n % 100).toString().padLeft(2, '0')}';
  // spazio che non va a capo tra il simbolo e il numero
  return '${centesimi < 0 ? '−' : ''}${simbolo ? '€\u00A0' : ''}$testo';
}

/// Senza centesimi, arrotondato: 66900 → «669».
String euroTondi(int centesimi) {
  final n = (centesimi.abs() + 50) ~/ 100;
  return '${centesimi < 0 && n > 0 ? '−' : ''}${_migliaia(n)}';
}

String _migliaia(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

/// Un importo scritto a mano: «42,50», «42.5», «1.234,56», «€ 38», «38 euro». Null se non lo è.
/// Il punto separa le migliaia quando lo seguono tre cifre, altrimenti i decimali.
int? centesimi(String testo) {
  final t = testo.toLowerCase().replaceAll('\u00A0', ' ').replaceAll(RegExp('€|euro'), ' ').trim();
  final m = RegExp(r'^(\d{1,3}(?:\.\d{3})+|\d{1,7})(?:[.,](\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  return int.parse(m[1]!.replaceAll('.', '')) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}
