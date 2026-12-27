import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deposito_altrove.dart' if (dart.library.js_interop) 'deposito_web.dart' as qui;
import 'giorno.dart';
import 'rete.dart';

/// Dove il telefono tiene la coda e gli ultimi dati visti. Nei test si sostituisce.
final depositoProvider = Provider<Deposito>((ref) => qui.apriDeposito());

/// Testi conservati sul telefono, ognuno con la sua chiave. Se qualcosa non va lancia [ErroreDeposito].
abstract interface class Deposito {
  /// Le voci con la chiave che comincia per [prefisso].
  Future<Map<String, String>> leggi(String prefisso);

  /// Legge le voci [chiavi], le passa a [come] (mancano quelle che non ci sono) e scrive quello che torna, null per
  /// togliere. Tutto o niente, e nessun'altra scheda aperta può mettersi in mezzo. Finisce quando è scritto davvero.
  Future<void> cambia(Iterable<String> chiavi, Map<String, String?> Function(Map<String, String> voci) come);

  /// Chiede al browser di non buttare questi dati quando gli serve spazio.
  Future<void> proteggi();
}

extension ScriviDeposito on Deposito {
  Future<void> scrivi(Map<String, String?> voci) => cambia(const [], (_) => voci);
}

/// Il telefono non riesce a conservare i dati. È un [ErroreRete] perché le schermate ne mostrano la frase.
class ErroreDeposito extends ErroreRete {
  const ErroreDeposito()
    : super(
        TipoErrore.guasto,
        'Non riesco a salvare su questo dispositivo: forse manca spazio. Non è cambiato niente.',
      );
}

/// Le chiavi di un account. Cominciano tutte con la sua email: i dati di due persone non si mescolano mai.
class Chiavi {
  Chiavi(String email) : tutte = '${Uri.encodeComponent(email)}/';

  /// L'accesso di chi è entrato: uno solo, quindi senza email.
  static const sessione = 'sessione';

  final String tutte;

  /// Una voce per spesa, e non un elenco solo: due schede aperte se lo coprirebbero a vicenda.
  String get coda => '${tutte}coda/';
  String inCoda(String id) => '$coda$id';
  String get avvio => '${tutte}avvio';
  String get mesi => '${tutte}mese/';
  String mese(AnnoMese m) => '$mesi$m';
}
