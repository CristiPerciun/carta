import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Su iPhone, nell'app aggiunta alla schermata Home, scaricare non funziona: il file si dà al foglio «Condividi», che
/// sa anche salvarlo. Sul computer si scarica; e così sul telefono, se il browser non sa condividere quel file.
///
/// Safari apre il foglio solo subito dopo un tocco: chi chiama deve avere il file già pronto. Se è passato troppo tempo
/// lancia, e basta toccare di nuovo.
Future<void> condividi(Uint8List byte, String nome, String tipo) async {
  final file = web.File([byte.toJS].toJS, nome, web.FilePropertyBag(type: tipo));
  final dati = web.ShareData(files: [file].toJS);
  if (!_sulTelefono || !_siPuo(dati)) return _scarica(file);
  try {
    await web.window.navigator.share(dati).toDart;
  } catch (e) {
    if (!_annullata(e)) rethrow;
  }
}

/// Anche i computer sanno condividere, ma chi è lì vuole trovare il file tra i download.
bool get _sulTelefono => switch (defaultTargetPlatform) {
  TargetPlatform.iOS || TargetPlatform.android => true,
  _ => false,
};

bool _siPuo(web.ShareData dati) {
  try {
    return web.window.navigator.canShare(dati);
  } catch (_) {
    return false; // un browser che non lo conosce
  }
}

/// Ha chiuso il foglio senza scegliere niente: non è un errore.
bool _annullata(Object e) {
  try {
    return (e as web.DOMException).name == 'AbortError';
  } catch (_) {
    return false;
  }
}

void _scarica(web.File file) {
  final indirizzo = web.URL.createObjectURL(file);
  web.HTMLAnchorElement()
    ..href = indirizzo
    ..download = file.name
    ..click();
  // Non subito: il browser comincia a leggerlo dopo il tocco
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(indirizzo));
}
