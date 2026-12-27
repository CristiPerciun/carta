// Le voci ricorrenti: subito quelle viste l'ultima volta, poi quelle del server. Tutto quello che si cambia passa dal
// server e basta: se non risponde lo si dice, e quello che è scritto resta sulla pagina.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/eventi.dart';
import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';
import 'ricorrente.dart';

@immutable
class VistaRicorrenti {
  const VistaRicorrenti(this.dati, {this.lette, this.vecchia = false});

  final Ricorrenti dati;

  /// Quando le ha date il server, e vero se adesso non risponde e queste sono le ultime viste.
  final DateTime? lette;
  final bool vecchia;
}

/// Errore (ErroreRete) solo se il server non risponde e sul telefono non c'è niente da mostrare.
class RicorrentiNotifier extends Notifier<AsyncValue<VistaRicorrenti>> {
  /// Quante volte si è cambiato qualcosa: una lettura partita prima non sa del cambiamento, e non deve coprirlo.
  int _cambi = 0;
  Future<void>? _lettura;

  @override
  AsyncValue<VistaRicorrenti> build() {
    final ref = this.ref;
    _lettura = null;
    if (ref.watch(apiProvider) == null) return const AsyncLoading();
    final ascolto = ref.watch(risveglioProvider).listen((_) => aggiorna());
    ref.onDispose(ascolto.cancel);
    // Con il giorno cambiano le scadenze che si avvicinano
    ref.listen(oggiProvider, (_, _) => aggiorna());
    Future.microtask(() {
      if (!ref.mounted) return;
      _ritrova();
      aggiorna();
    });
    return const AsyncLoading();
  }

  /// Rilegge dal server. Non lancia: se non va, quelle che si vedono diventano [VistaRicorrenti.vecchia].
  Future<void> aggiorna() {
    // Senza niente da mostrare, chi preme «Riprova» deve vedere che si sta provando
    if (state.hasError) state = const AsyncLoading();
    return _lettura ??= _leggi().whenComplete(() => _lettura = null);
  }

  Future<void> salva(Ricorrente voce) => _cambia('PUT', '/ricorrenti/${voce.id}', voce.corpo());

  /// Scrive l'importo di una scadenza: nasce una spesa con quella data. [spesa] è il suo id, sempre lo stesso anche se
  /// si riprova, così non diventa doppia.
  Future<void> scriviImporto(DaScrivere scadenza, int importo, {required String spesa}) =>
      _cambia('PUT', _dove(scadenza), {'importo': importo, 'spesa': spesa, 'modificata': _adesso});

  /// Quella data non torna più.
  Future<void> salta(DaScrivere scadenza) => _cambia('PUT', _dove(scadenza), {'salta': true});

  /// Se ha già registrato delle spese finisce ieri, altrimenti sparisce. Vero se è solo finita.
  Future<bool> togli(Ricorrente voce) async => (await _cambia('DELETE', '/ricorrenti/${voce.id}'))['chiusa'] == true;

  static String _dove(DaScrivere s) => '/ricorrenti/${s.ricorrente}/scadenze/${iso(s.data)}';

  int get _adesso => ref.read(oraProvider)().millisecondsSinceEpoch;

  Future<Map<String, dynamic>> _cambia(String metodo, String percorso, [Map<String, dynamic>? corpo]) async {
    final ref = this.ref, api = ref.read(apiProvider);
    if (api == null) throw const ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");
    final risposta = await api.chiama(metodo, percorso, corpo);
    if (!ref.mounted) return risposta;
    _cambi++;
    // Con le scadenze cambiano anche le spese del mese e «Ti aspettano»
    unawaited(ref.read(rileggiProvider)());
    if (metodo == 'DELETE') {
      await aggiorna(); // l'unica che non risponde con l'elenco
    } else {
      _metti(ref, api.email, Rete.capisci(() => Ricorrenti.daJson(risposta)));
    }
    return risposta;
  }

  Future<void> _leggi() async {
    final ref = this.ref, api = ref.read(apiProvider);
    if (api == null) return;
    while (true) {
      final cambi = _cambi;
      try {
        final risposta = await api.chiama('GET', '/ricorrenti');
        final dati = Rete.capisci(() => Ricorrenti.daJson(risposta));
        if (!ref.mounted) return;
        if (cambi == _cambi) return _metti(ref, api.email, dati);
      } on ErroreRete catch (e) {
        if (!ref.mounted) return;
        final viste = state.value;
        state = viste == null
            ? AsyncError(e, StackTrace.empty)
            : AsyncData(VistaRicorrenti(viste.dati, lette: viste.lette, vecchia: true));
        return;
      }
    }
  }

  void _metti(Ref ref, String email, Ricorrenti dati) {
    final adesso = ref.read(oraProvider)();
    state = AsyncData(VistaRicorrenti(dati, lette: adesso));
    final voce = jsonEncode({'lette': adesso.millisecondsSinceEpoch, 'dati': dati});
    // Per ritrovarle la prossima volta. Se il telefono non ci riesce pazienza: sul server ci sono
    ref.read(depositoProvider).scrivi({_chiave(email): voce}).catchError((_) {});
  }

  /// Quelle viste l'ultima volta, finché il server non risponde.
  Future<void> _ritrova() async {
    final ref = this.ref, chiave = _chiave(ref.read(apiProvider)!.email);
    try {
      final voce = (await ref.read(depositoProvider).leggi(chiave))[chiave];
      if (voce == null || !ref.mounted || state.hasValue) return;
      final j = jsonDecode(voce) as Map<String, dynamic>;
      state = AsyncData(
        VistaRicorrenti(
          Ricorrenti.daJson(j['dati'] as Map<String, dynamic>),
          lette: DateTime.fromMillisecondsSinceEpoch(j['lette'] as int),
          // il server ha già risposto che non c'è
          vecchia: state.hasError,
        ),
      );
    } catch (_) {
      // il deposito non si apre, o la voce è rovinata o di un'altra versione: arrivano dal server
    }
  }

  /// Comincia con l'email come le altre chiavi dell'account: uscendo se ne va con loro.
  static String _chiave(String email) => '${Chiavi(email).tutte}ricorrenti';
}

final ricorrentiProvider = NotifierProvider<RicorrentiNotifier, AsyncValue<VistaRicorrenti>>(RicorrentiNotifier.new);

/// Gli importi scritti e non ancora salvati, con la [DaScrivere.chiave] della loro scadenza. Stanno qui e non nella
/// pagina: così si ritrovano anche se l'accesso scade a metà.
class ImportiScritti extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  void scrivi(String chiave, String testo) {
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (key != chiave) key: value,
      if (testo.trim().isNotEmpty) chiave: testo,
    };
    _segna();
  }

  /// Uscendo dall'account: quello che è scritto a metà non è di chi entrerà dopo.
  void svuota() {
    state = const {};
    _segna();
  }

  void _segna() => segnaOccupato('importi', state.isNotEmpty);
}

final importiScrittiProvider = NotifierProvider<ImportiScritti, Map<String, String>>(ImportiScritti.new);
