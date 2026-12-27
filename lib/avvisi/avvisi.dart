// Gli avvisi su questo dispositivo: accenderli, spegnerli, e tenere aggiornato il server su dove mandarli.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/eventi.dart';
import '../comune/rete.dart';
import '../spese/spesa.dart';
import 'notifiche.dart';

enum StatoAvvisi {
  /// Non si è ancora guardato.
  nonSiSa,
  impossibili,
  soloDallaHome,
  negati,
  spenti,

  /// Il dispositivo sta chiedendo il permesso.
  chiede,

  /// Il permesso c'è, il server lo sta sapendo.
  accende,
  accesi,
}

@immutable
class Avvisi {
  const Avvisi(this.stato, {this.errore});

  final StatoAvvisi stato;

  /// Perché accenderli non è riuscito.
  final String? errore;
}

/// Quello che resta scritto sul telefono, qualunque account ci sia: il codice del dispositivo, chi ha acceso gli avvisi e
/// l'ultimo indirizzo che il server ha ricevuto.
typedef _Scritto = ({String id, String? email, String? iscrizione});

/// L'app lo tiene vivo (app.dart): a ogni avvio e a ogni accesso si controlla che il server abbia ancora l'indirizzo
/// giusto, perché il browser può cambiarlo quando vuole.
class AvvisiNotifier extends Notifier<Avvisi> {
  /// Non comincia con un'email: uscendo resta.
  static const _chiave = 'dispositivo';

  @override
  Avvisi build() {
    final ref = this.ref, api = ref.watch(apiProvider);
    // Il permesso si cambia dalle impostazioni del telefono: tornando sull'app si riguarda
    final ascolto = ref.watch(risveglioProvider).listen((_) => _riguarda());
    ref.onDispose(ascolto.cancel);
    if (api != null) Future.microtask(() => ref.mounted ? _controlla(api) : null);
    return const Avvisi(StatoAvvisi.nonSiSa);
  }

  Notifiche get _notifiche => ref.read(notificheProvider);

  /// Null se il permesso c'è, o si può ancora chiedere.
  StatoAvvisi? get _senzaPermesso => switch (_notifiche.permesso) {
    Permesso.soloDallaHome => StatoAvvisi.soloDallaHome,
    Permesso.impossibile => StatoAvvisi.impossibili,
    Permesso.negato => StatoAvvisi.negati,
    Permesso.dato || Permesso.daChiedere => null,
  };

  /// Il permesso l'ultima volta che si è guardato.
  Permesso? _visto;

  /// Mentre si accendono il permesso cambia proprio adesso: a quello pensa già [accendi].
  static const _inCorso = {StatoAvvisi.nonSiSa, StatoAvvisi.chiede, StatoAvvisi.accende};

  void _riguarda() {
    final api = ref.read(apiProvider);
    if (api != null && !_inCorso.contains(state.stato) && _notifiche.permesso != _visto) _controlla(api);
  }

  Future<void> _controlla(ApiCarta api) async {
    final ref = this.ref, scritto = await _leggi();
    if (!ref.mounted) return;
    _visto = _notifiche.permesso;
    if (scritto.email != null && scritto.email != api.email) {
      // Li aveva accesi un altro account: a chi è entrato adesso non devono comparire
      await _notifiche.disiscrivi();
      await _scrivi((id: scritto.id, email: null, iscrizione: null));
      if (!ref.mounted) return;
    }
    final accesi = scritto.email == api.email && _visto == Permesso.dato;
    state = Avvisi(_senzaPermesso ?? (accesi ? StatoAvvisi.accesi : StatoAvvisi.spenti));
    if (!accesi) return;
    try {
      await _iscrivi(api, scritto);
    } on ErroreRete {
      // manca la rete: si riprova la prossima volta che si apre l'app
    }
  }

  /// Da chiamare subito dentro il tocco: il permesso si chiede prima di ogni altra cosa.
  Future<void> accendi() async {
    final domanda = _notifiche.chiedi();
    final ref = this.ref, api = ref.read(apiProvider);
    if (api == null) return;
    state = const Avvisi(StatoAvvisi.chiede);
    _visto = await domanda;
    if (!ref.mounted) return;
    if (_visto != Permesso.dato) {
      state = Avvisi(_senzaPermesso ?? StatoAvvisi.spenti); // ha chiuso la domanda senza rispondere
      return;
    }
    state = const Avvisi(StatoAvvisi.accende);
    try {
      await _iscrivi(api, await _leggi());
      if (ref.mounted) state = const Avvisi(StatoAvvisi.accesi);
    } on ErroreRete catch (e) {
      if (ref.mounted) state = Avvisi(StatoAvvisi.spenti, errore: e.messaggio);
    }
  }

  /// Vale subito, anche se il server non risponde: all'indirizzo di prima non arriva più niente, e il server lo toglie
  /// dal suo elenco quando se ne accorge. Va bene anche uscendo dall'account.
  Future<void> spegni() async {
    final ref = this.ref, api = ref.read(apiProvider), scritto = await _leggi();
    if (scritto.email == null) return;
    if (ref.mounted) state = Avvisi(_senzaPermesso ?? StatoAvvisi.spenti);
    await _notifiche.disiscrivi();
    await _scrivi((id: scritto.id, email: null, iscrizione: null));
    // Un attimo si aspetta: chi esce dall'account chiude l'accesso subito dopo, e il server non ascolterebbe più
    final tolto = api?.chiama('DELETE', '/dispositivi/${scritto.id}').timeout(const Duration(seconds: 2));
    await tolto?.then((_) {}, onError: (_) {});
  }

  /// Manda un avviso di prova. Vero se è partito; se no si rifà l'iscrizione da capo e si riprova, una volta sola.
  Future<bool> prova() async {
    final ref = this.ref, api = ref.read(apiProvider);
    if (api == null) return false;
    for (var ancora = true; ; ancora = false) {
      final scritto = await _leggi();
      try {
        final risposta = await api.chiama('POST', '/dispositivi/${scritto.id}/prova');
        if (risposta['arrivato'] == true) return true;
      } on ErroreRete catch (e) {
        if (e.tipo != TipoErrore.rifiutata) rethrow; // il server non conosce più questo dispositivo
      }
      if (!ancora || !ref.mounted) return false;
      await _notifiche.disiscrivi();
      await _iscrivi(api, (id: scritto.id, email: null, iscrizione: null));
    }
  }

  /// Fa sapere al server dove mandare gli avvisi, se è cambiato qualcosa dall'ultima volta.
  Future<void> _iscrivi(ApiCarta api, _Scritto scritto) async {
    final ref = this.ref, risposta = await api.chiama('GET', '/avvisi');
    final chiave = Rete.capisci(() => risposta['chiave'] as String);
    // Per questo telefono sono accesi ma il server non ne ha nessuno: l'ha tolto perché a quell'indirizzo non si consegnava
    // più, o è tornato a una copia di sicurezza. Se ne fa uno nuovo, se no resterebbero accesi senza arrivare mai
    if (scritto.email == api.email && risposta['dispositivi'] == 0) await _notifiche.disiscrivi();
    final iscrizione = await _notifiche.iscrivi(chiave), testo = jsonEncode(iscrizione);
    if (!ref.mounted || scritto.email == api.email && scritto.iscrizione == testo) return;
    await api.chiama('PUT', '/dispositivi/${scritto.id}', {'nome': _notifiche.nome, 'iscrizione': iscrizione});
    await _scrivi((id: scritto.id, email: api.email, iscrizione: testo));
  }

  // ------------------------------------------------------------------ il telefono

  Future<_Scritto> _leggi() async {
    try {
      final voce = (await ref.read(depositoProvider).leggi(_chiave))[_chiave];
      if (voce != null) {
        final j = jsonDecode(voce) as Map<String, dynamic>;
        return (id: j['id'] as String, email: j['email'] as String?, iscrizione: j['iscrizione'] as String?);
      }
    } catch (_) {
      // il deposito non si apre, o la voce è rovinata: come se non ci fosse
    }
    return (id: _nuovo, email: null, iscrizione: null);
  }

  /// Il codice di questo dispositivo, finché non è scritto.
  late final _nuovo = nuovoId();

  Future<void> _scrivi(_Scritto s) async {
    try {
      await ref.read(depositoProvider).scrivi({
        _chiave: jsonEncode({'id': s.id, 'email': s.email, 'iscrizione': s.iscrizione}),
      });
    } on ErroreDeposito {
      // alla prossima apertura sembreranno spenti, e si riaccendono
    }
  }
}

final avvisiProvider = NotifierProvider<AvvisiNotifier, Avvisi>(AvvisiNotifier.new);
