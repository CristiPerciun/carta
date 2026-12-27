import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'eventi_altrove.dart' if (dart.library.js_interop) 'eventi_web.dart' as pagina;

/// Chi ha qualcosa di scritto e non ancora salvato.
final _aMeta = <String>{};

/// [chi] dice se ha qualcosa di scritto e non ancora salvato. Finché ce l'ha anche uno solo, una versione nuova dell'app non
/// ricarica la pagina (web/index.html guarda `window.cartaOccupata`). Fuori dal web non fa niente.
void segnaOccupato(String chi, bool occupato) {
  occupato ? _aMeta.add(chi) : _aMeta.remove(chi);
  pagina.segnaOccupato(_aMeta.isNotEmpty);
}

/// Un segnale ogni volta che conviene riprovare e rileggere: è tornata la rete, o si è tornati sull'app.
/// Nei test si sostituisce.
final risveglioProvider = Provider<Stream<void>>((ref) => pagina.risvegli());
