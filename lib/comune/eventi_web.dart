import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('quadernoOccupato')
external set _occupato(bool valore);

void segnaOccupato(bool occupato) => _occupato = occupato;

/// Resta in ascolto finché vive la pagina: chi ascolta lo stream va e viene.
Stream<void> risvegli() {
  final uscita = StreamController<void>.broadcast();
  web.window.addEventListener('online', ((web.Event _) => uscita.add(null)).toJS);
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) {
      if (web.document.visibilityState == 'visible') uscita.add(null);
    }).toJS,
  );
  return uscita.stream;
}
