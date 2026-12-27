import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notifiche_altrove.dart' if (dart.library.js_interop) 'notifiche_web.dart' as qui;

/// Se questo dispositivo può mostrare avvisi.
enum Permesso {
  /// Si può chiedere.
  daChiedere,
  dato,

  /// Chi usa il dispositivo ha detto di no: si cambia solo dalle sue impostazioni.
  negato,

  /// iPhone e iPad li danno solo all'app aggiunta alla schermata Home, e questa è una pagina di Safari.
  soloDallaHome,

  /// Questo browser non li sa mostrare.
  impossibile,
}

/// Gli avvisi come li vede il dispositivo. Nei test si sostituisce.
abstract interface class Notifiche {
  /// Come si chiama questo dispositivo nell'elenco del server: «iPhone», «Computer».
  String get nome;

  Permesso get permesso;

  /// Chiede il permesso. Va chiamata subito, dentro il tocco e senza aspettare niente: se no iPhone non chiede.
  Future<Permesso> chiedi();

  /// L'indirizzo a cui il servizio di consegna del browser fa arrivare gli avvisi mandati da chi ha la [chiave] del
  /// server: `{"endpoint": …, "keys": {"p256dh": …, "auth": …}}`. Se ce n'è già uno buono è quello. Se non riesce lancia
  /// ErroreRete con la frase da mostrare.
  Future<Map<String, dynamic>> iscrivi(String chiave);

  /// Da qui in poi a quell'indirizzo non arriva più niente. Non lancia.
  Future<void> disiscrivi();
}

final notificheProvider = Provider<Notifiche>((ref) => qui.notifiche());
