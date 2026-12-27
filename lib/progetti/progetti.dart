// I progetti: la lista con il costo di ogni anno, la pagina di uno, e le modifiche.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/file.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';
import '../spese/avvio.dart';
import '../spese/coda.dart';
import 'dettaglio.dart';
import 'progetto.dart';

const _scaduto = ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");

// ---------------------------------------------------------------------- quello che si legge

/// Una risposta del server, e quando è arrivata.
typedef Letto<T> = ({T dati, DateTime quando});

/// Quello che il server risponde a [percorso]. Il telefono lo ricorda com'è arrivato: la volta dopo si vede subito, anche
/// senza rete.
abstract class _Ricordato<T> extends AsyncNotifier<Letto<T>> {
  String get percorso;
  T capisci(Map<String, dynamic> risposta);

  @override
  Future<Letto<T>> build() async {
    // Se mentre si aspetta ne comincia un'altra, questo ref non si può più usare: la lettura superata si ferma lì, e
    // quello che lancia non lo sente nessuno
    final ref = this.ref;
    final api = ref.watch(apiProvider), deposito = ref.watch(depositoProvider), ora = ref.watch(oraProvider);
    if (api == null) throw _scaduto;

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

class _Anni extends _Ricordato<SpesoPerAnno> {
  @override
  String get percorso => '/progetti';

  @override
  SpesoPerAnno capisci(Map<String, dynamic> risposta) => SpesoPerAnno.daJson(risposta);
}

final _anniProvider = AsyncNotifierProvider.autoDispose<_Anni, Letto<SpesoPerAnno>>(_Anni.new, retry: (_, _) => null);

class _Dettaglio extends _Ricordato<DettaglioProgetto> {
  _Dettaglio(this.id);

  final String id;

  @override
  String get percorso => '/progetti/$id';

  @override
  DettaglioProgetto capisci(Map<String, dynamic> risposta) => DettaglioProgetto.daJson(risposta);

  /// La coda com'era l'ultima volta che la si è guardata.
  List<Operazione> _coda = const [];

  @override
  Future<Letto<DettaglioProgetto>> build() {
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
    state = AsyncData((dati: letto.dati.con(arrivate), quando: letto.quando));
  }
}

final _dettaglioProvider = AsyncNotifierProvider.autoDispose.family<_Dettaglio, Letto<DettaglioProgetto>, String>(
  _Dettaglio.new,
  retry: (_, _) => null,
);

// ---------------------------------------------------------------------- quello che si mostra

/// Tutti i progetti, pronti da mostrare. Contano anche le spese non ancora partite.
@immutable
class VistaProgetti {
  const VistaProgetti({required this.progetti, this.anni, this.vecchia = false});

  /// Prima quelli in corso, poi quelli da fare, poi i finiti.
  final List<Progetto> progetti;

  /// Quanto si è speso ogni anno; null finché non si sa, o se non va d'accordo con [totale].
  final Map<int, int>? anni;

  /// Vero se adesso il server non risponde e questi sono gli ultimi dati visti.
  final bool vecchia;

  /// Il costo di tutti i lavori, in centesimi.
  int get totale => progetti.fold(0, (somma, p) => somma + p.speso);
}

/// I progetti sono quelli dell'avvio, che il telefono ricorda già; dal server si chiedono solo gli anni.
final vistaProgettiProvider = Provider.autoDispose<AsyncValue<VistaProgetti>>((ref) {
  final ricordo = ref.watch(ricordoProvider), anni = ref.watch(_anniProvider).value;
  return ref
      .watch(avvioProvider)
      .whenData(
        (avvio) => VistaProgetti(
          progetti: inOrdine(avvio.progetti),
          anni: anni?.dati.con(ricordo),
          vecchia: ricordo.erroreAvvio != null,
        ),
      );
});

/// Prima i lavori in corso, poi quelli da fare, poi i finiti; tra uguali prima quello toccato dalla spesa più recente, e
/// tra i finiti quello finito per ultimo.
List<Progetto> inOrdine(List<Progetto> progetti) {
  const posto = {StatoProgetto.inCorso: 0, StatoProgetto.daFare: 1, StatoProgetto.finito: 2};
  int recente(DateTime? a, DateTime? b) =>
      a == null || b == null ? (a == b ? 0 : (a == null ? 1 : -1)) : b.compareTo(a);
  int confronta(Progetto a, Progetto b) {
    if (a.stato != b.stato) return posto[a.stato]! - posto[b.stato]!;
    final fine = recente(a.fine, b.fine), ultima = recente(a.ultima, b.ultima);
    return fine != 0 ? fine : (ultima != 0 ? ultima : b.modificato.compareTo(a.modificato));
  }

  return [...progetti]..sort(confronta);
}

/// La pagina di un progetto, pronta da mostrare.
typedef VistaProgetto = ({DettaglioProgetto dati, DateTime quando, bool vecchia});

/// Il server ha risposto che il progetto non ce l'ha, o non ce l'ha più.
bool sparito(Object? errore) => errore is ErroreRete && errore.tipo == TipoErrore.rifiutata;

/// Subito quello ricordato sul telefono, poi quello del server, con le spese non ancora partite. Errore (ErroreRete) solo
/// se non c'è niente da mostrare, o se il server il progetto non ce l'ha più.
final vistaProgettoProvider = Provider.autoDispose.family<AsyncValue<VistaProgetto>, String>((ref, id) {
  final letto = ref.watch(_dettaglioProvider(id)), ricordo = ref.watch(ricordoProvider);
  // Senza sapere che cosa c'è in coda la pagina direbbe meno di quello che si è scritto
  if (!ricordo.letto) return const AsyncLoading();
  final errore = letto.error;
  if (letto.value case final l? when !sparito(errore)) {
    // Una spesa scritta dopo quest'ultima lettura e già arrivata non è né qui né nella coda, ma nei mesi che il telefono
    // ricorda: senza rete la pagina deve contarla, come la conta la lista
    final dopo = [
      for (final s in ricordo.note)
        if (s.modificata > l.quando.millisecondsSinceEpoch) Operazione(n: 0, dopo: s),
    ];
    return AsyncData((
      dati: l.dati.con([...dopo, ...ricordo.coda], ricordo.note),
      quando: l.quando,
      vecchia: errore != null || ricordo.erroreAvvio != null,
    ));
  }
  return errore == null || letto.isLoading ? const AsyncLoading() : AsyncError(errore, StackTrace.empty);
});

// ---------------------------------------------------------------------- quello che si cambia

/// Le modifiche ai progetti e ai loro documenti. Vogliono il server: finiscono quando ha risposto e le pagine sono state
/// rilette, e se non va lanciano [ErroreRete] con la frase da mostrare.
final progettiProvider = Provider<Progetti>(Progetti.new);

class Progetti {
  const Progetti(this._ref);

  final Ref _ref;

  /// Un progetto corretto, o [nuovo]: allora la sua pagina non la guarda ancora nessuno, e non la si aspetta.
  Future<void> salva(Progetto p, {bool nuovo = false}) =>
      _cambia(nuovo ? null : p.id, (api) => api.chiama('PUT', '/progetti/${p.id}', p.corpo()));

  Future<void> elimina(String id) => _cambia(null, (api) => api.chiama('DELETE', '/progetti/$id'));

  /// [id] lo fa chi chiama, e resta lo stesso se si riprova: il documento non entra due volte.
  Future<void> aggiungi(
    FileScelto file, {
    required String id,
    required String genere,
    required String spesa,
    required String progetto,
  }) => _cambia(
    progetto,
    (api) => api.mandaFile(
      Uri(path: '/file/$id', queryParameters: {'genere': genere, 'nome': file.nome, 'spesa': spesa}).toString(),
      file.byte,
    ),
  );

  Future<void> togli(Documento d, {required String progetto}) =>
      _cambia(progetto, (api) => api.chiama('DELETE', '/file/${d.id}'));

  /// Rilegge tutto, e la pagina del progetto [id]. Non lancia: se non va, la vista lo dice.
  Future<void> rileggi([String? id]) async {
    await _ref.read(rileggiProvider)();
    if (id != null) await _ref.read(_dettaglioProvider(id).future).then((_) {}, onError: (_) {});
  }

  Future<void> _cambia(String? progetto, Future<Object?> Function(ApiCarta api) che) async {
    await che(_ref.read(apiProvider) ?? (throw _scaduto));
    await rileggi(progetto);
  }
}
