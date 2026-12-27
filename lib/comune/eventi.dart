import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'eventi_altrove.dart' if (dart.library.js_interop) 'eventi_web.dart' as pagina;

/// Dice alla pagina che c'è qualcosa di scritto e non ancora salvato: finché è vero, una versione nuova
/// dell'app non la ricarica (web/index.html guarda `window.quadernoOccupato`). Fuori dal web non fa niente.
void segnaOccupato(bool occupato) => pagina.segnaOccupato(occupato);

/// Un segnale ogni volta che conviene riprovare e rileggere: è tornata la rete, o si è tornati sull'app.
/// Nei test si sostituisce.
final risveglioProvider = Provider<Stream<void>>((ref) => pagina.risvegli());
