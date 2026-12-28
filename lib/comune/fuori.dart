import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fuori_altrove.dart' if (dart.library.js_interop) 'fuori_web.dart' as qui;

/// Apre un indirizzo fuori da Carta: una pagina (https) in un'altra scheda, un numero (tel) o un'email (mailto) con l'app
/// che ci pensa. Va chiamata dentro un tocco. Nei test si sostituisce.
final apriFuoriProvider = Provider<void Function(Uri indirizzo)>((ref) => qui.apriFuori);

/// Che cosa apre quello che si è scritto a mano per l'assistenza: un numero, un'email o un sito. Null se è solo un appunto.
Uri? indirizzoDi(String scritto) {
  final t = scritto.trim(), numero = t.replaceAll(RegExp(r'[\s./()-]'), '');
  if (RegExp(r'^\+?\d{5,15}$').hasMatch(numero)) return Uri(scheme: 'tel', path: numero);
  if (t.contains(RegExp(r'\s'))) return null;
  if (RegExp(r'^[^@:/]+@[^@:/]+\.[a-zA-Z]{2,}$').hasMatch(t)) return Uri(scheme: 'mailto', path: t);
  final sito = Uri.tryParse(t.startsWith(RegExp('https?://', caseSensitive: false)) ? t : 'https://$t');
  return sito != null && RegExp(r'^[^.]+(\.[^.]+)*\.[a-zA-Z]{2,}$').hasMatch(sito.host) ? sito : null;
}
