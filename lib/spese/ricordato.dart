// Quello che il server calcola su anni di spese (i progetti, gli anni) e che il telefono ricorda com'è arrivato.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import 'archivio.dart';
import 'coda.dart';

const accessoScaduto = ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");

/// Una risposta del server, e quando è arrivata.
typedef Letto<T> = ({T dati, DateTime quando});

/// Quello che il server risponde a [percorso]. Il telefono lo ricorda com'è arrivato: la volta dopo si vede subito, anche
/// senza rete.
abstract class Ricordato<T> extends AsyncNotifier<Letto<T>> {
  String get percorso;
  T capisci(Map<String, dynamic> risposta);

  @override
  Future<Letto<T>> build() async {
    // Se mentre si aspetta ne comincia un'altra, questo ref non si può più usare: la lettura superata si ferma lì, e
    // quello che lancia non lo sente nessuno
    final ref = this.ref;
    final api = ref.watch(apiProvider), deposito = ref.watch(depositoProvider), ora = ref.watch(oraProvider);
    if (api == null) throw accessoScaduto;

    // Il punto in fondo: «/progetti» non deve trovare anche «/progetti/bagno»
    final chiave = '${Chiavi(api.email).tutte}visto$percorso.';
    if (!state.hasValue) {
      final ricordato = await _ricordato(deposito, chiave);
      if (ricordato != null && ref.mounted) state = AsyncData(ricordato);
    }
    // Prima finisce l'archivio: con una spesa ancora in viaggio non si saprebbe se la risposta la conta già
    await ref.read(archivioProvider)?.lavora();
    // Da qui in poi, ogni volta che lui rifà i conti si rilegge anche qui: quando arriva una spesa, quando si torna
    // sull'app, e dopo ogni modifica che chiama rileggiProvider
    ref.watch(ricordoProvider.select((r) => r.avvio));
    // Se non risponde nessuno non serve chiedere ancora: si aspetterebbero altri dodici secondi per saperlo
    final muto = ref.read(ricordoProvider).erroreAvvio;
    if (muto?.tipo == TipoErrore.assente) throw muto!;
    try {
      final risposta = await api.chiama('GET', percorso);
      final Letto<T> letto = (dati: Rete.capisci(() => capisci(risposta)), quando: ora());
      if (ref.mounted) _scrivi(deposito, chiave, {'quando': letto.quando.millisecondsSinceEpoch, 'risposta': risposta});
      return letto;
    } on ErroreRete catch (e) {
      // Il server non ce l'ha più: non deve ricomparire la prossima volta che manca la rete
      if (e.tipo == TipoErrore.rifiutata) _scrivi(deposito, chiave, null);
      rethrow;
    }
  }

  /// Se il telefono non ci riesce si va avanti: sul server c'è.
  static void _scrivi(Deposito deposito, String chiave, Object? voce) =>
      deposito.scrivi({chiave: voce == null ? null : jsonEncode(voce)}).ignore();

  Future<Letto<T>?> _ricordato(Deposito deposito, String chiave) async {
    try {
      final j = jsonDecode((await deposito.leggi(chiave))[chiave]!) as Map<String, dynamic>;
      return (
        dati: capisci(j['risposta'] as Map<String, dynamic>),
        quando: DateTime.fromMillisecondsSinceEpoch(j['quando'] as int),
      );
    } catch (_) {
      return null; // non c'è, o l'ha scritto una versione diversa: si aspetta il server
    }
  }
}

/// Come [Ricordato], per i dati fatti di spese: quelle che arrivano al server mentre li si guarda ci entrano subito.
abstract class RicordatoConCoda<T> extends Ricordato<T> {
  /// [dati] con le spese [arrivate].
  T conSpese(T dati, List<Operazione> arrivate);

  /// La coda com'era l'ultima volta che la si è guardata.
  List<Operazione> _coda = const [];

  @override
  Future<Letto<T>> build() {
    ref.listen(ricordoProvider.select((r) => r.coda), (_, coda) => _guarda(coda), fireImmediately: true);
    return super.build();
  }

  /// Una spesa arrivata al server esce dalla coda: finché la pagina non è riletta la si aggiunge qui, se no sparirebbe. Si
  /// confronta con l'ultima coda vista e non con quella di prima: mentre un provider si rifà, Riverpod non lo avvisa.
  void _guarda(List<Operazione> coda) {
    final restano = {for (final o in coda) o.id};
    final arrivate = [
      for (final o in _coda)
        if (o.errore == null && !restano.contains(o.id)) o,
    ];
    _coda = coda;
    final letto = state.value;
    if (letto == null || arrivate.isEmpty) return;
    state = AsyncData((dati: conSpese(letto.dati, arrivate), quando: letto.quando));
  }
}
