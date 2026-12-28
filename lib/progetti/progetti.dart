// I progetti: la lista con il costo di ogni anno, la pagina di uno, e le modifiche.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/file.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';
import '../spese/avvio.dart';
import '../spese/coda.dart';
import '../spese/ricordato.dart';
import 'dettaglio.dart';
import 'progetto.dart';

// ---------------------------------------------------------------------- quello che si legge

class _Anni extends Ricordato<SpesoPerAnno> {
  @override
  String get percorso => '/progetti';

  @override
  SpesoPerAnno capisci(Map<String, dynamic> risposta) => SpesoPerAnno.daJson(risposta);
}

final _anniProvider = AsyncNotifierProvider.autoDispose<_Anni, Letto<SpesoPerAnno>>(_Anni.new, retry: (_, _) => null);

class _Dettaglio extends RicordatoConCoda<DettaglioProgetto> {
  _Dettaglio(this.id);

  final String id;

  @override
  String get percorso => '/progetti/$id';

  @override
  DettaglioProgetto capisci(Map<String, dynamic> risposta) => DettaglioProgetto.daJson(risposta);

  @override
  DettaglioProgetto conSpese(DettaglioProgetto dati, List<Operazione> arrivate) => dati.con(arrivate);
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
    await che(_ref.read(apiProvider) ?? (throw accessoScaduto));
    await rileggi(progetto);
  }
}
