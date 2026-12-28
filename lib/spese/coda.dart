import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/rete.dart';
import 'archivio.dart';
import 'spesa.dart';

/// Una spesa scritta, corretta o tolta qui e non ancora arrivata al server.
@immutable
class Operazione {
  const Operazione({required this.n, this.prima, this.dopo, this.errore, bool? nuova}) : nuova = nuova ?? prima == null;

  factory Operazione.daJson(Map<String, dynamic> j) => Operazione(
    n: j['n'] as int,
    prima: j['prima'] == null ? null : Spesa.daJson(j['prima'] as Map<String, dynamic>),
    dopo: j['dopo'] == null ? null : Spesa.daJson(j['dopo'] as Map<String, dynamic>),
    errore: j['errore'] as String?,
    nuova: j['nuova'] as bool?,
  );

  /// L'ordine in cui sono nate: partono così.
  final int n;

  /// Com'è sul server, o null se è nuova.
  final Spesa? prima;

  /// Come deve diventare, o null se va tolta.
  final Spesa? dopo;

  /// La frase con cui il server l'ha rifiutata: va corretta o scartata, da sola non parte più.
  final String? errore;

  /// Vero se il server non l'ha mai confermata. Togliendo una spesa così, [prima] è quella scritta qui: dice quale
  /// togliere, ma nei totali del server non c'è.
  final bool nuova;

  String get id => (dopo ?? prima)!.id;

  /// Falso se il server non ha voluto togliere la spesa: allora c'è ancora, e conta.
  bool get vale => dopo != null || errore == null;

  /// La stessa operazione dopo un'altra modifica: resta al suo posto, e da correggere riparte.
  Operazione salvata(Spesa spesa) => Operazione(n: n, prima: nuova ? null : prima, dopo: spesa);

  /// La stessa operazione, ma la spesa va tolta. Si manda anche se è nuova: il server può averla ricevuta.
  Operazione tolta() => Operazione(n: n, prima: nuova ? dopo ?? prima : prima, nuova: nuova);

  Operazione rifiutata(String frase) => Operazione(n: n, prima: prima, dopo: dopo, errore: frase, nuova: nuova);

  /// Quello che resta da fare quando il server ha ricevuto una versione precedente e adesso ha [spesa], o più niente.
  Operazione? resto(Spesa? spesa) => dopo == null && spesa == null ? null : Operazione(n: n, prima: spesa, dopo: dopo);

  Map<String, dynamic> toJson() => {'n': n, 'prima': prima, 'dopo': dopo, 'errore': errore, 'nuova': nuova};
}

/// Queste [spese], dalla più recente, dopo [o]: la spesa al suo posto, spostata se ha cambiato giorno, o via se è stata tolta o non
/// è più [sua]. Applicarla due volte è come una.
List<Spesa> conOperazione(List<Spesa> spese, Operazione o, bool Function(Spesa s) sua) {
  final dopo = o.dopo, qui = spese.indexWhere((s) => s.id == o.id);
  // Corretta altrove dopo di qui: il server terrà quella
  if (dopo != null && qui >= 0 && spese[qui].modificata > dopo.modificata) return spese;
  final nuove = [
    for (final s in spese)
      if (s.id != o.id) s,
  ];
  if (dopo != null && sua(dopo)) {
    final posto = qui >= 0 && spese[qui].data == dopo.data ? qui : nuove.indexWhere((s) => !s.data.isAfter(dopo.data));
    nuove.insert(posto < 0 ? nuove.length : posto, dopo);
  }
  return nuove;
}

/// Quello che la coda cambierà davvero sul server, che ai rimborsi pensa da solo: una spesa tolta si porta via i suoi, e
/// una che cambia progetto se li porta dietro. [note] sono le spese ricordate, senza la coda.
List<Operazione> effetti(List<Operazione> coda, Iterable<Spesa> note) {
  final tutti = <Operazione>[], adesso = <String, Spesa?>{}; // come la coda lascia le spese che tocca, null se tolte
  void aggiungi(Operazione o) {
    tutti.add(o);
    adesso[o.id] = o.dopo;
  }

  for (final o in coda.where((o) => o.vale)) {
    final dopo = o.dopo, origine = dopo?.rimborsoDi;
    if (origine == null || !adesso.containsKey(origine)) {
      aggiungi(o);
    } else if (adesso[origine] case final spesa?) {
      final suo = dopo!.con(progetto: () => spesa.progetto);
      aggiungi(Operazione(n: o.n, prima: o.prima, dopo: suo, errore: o.errore, nuova: o.nuova));
    } else {
      continue; // il rimborso di una spesa che si sta togliendo non arriverà mai
    }
    final rimborsi = {
      for (final s in note)
        if (s.rimborsoDi == o.id) s.id: s,
      ...adesso,
    }.values.nonNulls.where((s) => s.rimborsoDi == o.id);
    for (final r in rimborsi.toList()) {
      if (dopo == null) {
        aggiungi(Operazione(n: o.n, prima: r));
      } else if (r.progetto != dopo.progetto) {
        aggiungi(
          Operazione(
            n: o.n,
            prima: r,
            dopo: r.con(progetto: () => dopo.progetto),
          ),
        );
      }
    }
  }
  return tutti;
}

/// Quello che aspetta di partire. Resta sul telefono anche chiudendo l'app; parte da solo appena si può, una
/// volta sola, e rimandarlo non crea doppioni.
class CodaNotifier extends Notifier<List<Operazione>> {
  @override
  List<Operazione> build() => ref.watch(ricordoProvider.select((r) => r.coda));

  /// Salva una spesa nuova, oppure la correzione di [prima]. Torna quando è al sicuro sul telefono, senza
  /// aspettare il server. Rimettere una spesa già tolta ne scrive un'altra uguale, con un id nuovo.
  Future<void> salva(Spesa spesa, {Spesa? prima}) async => (await _archivio).salva(spesa, prima: prima);

  Future<void> togli(Spesa spesa) async => (await _archivio).togli(spesa);

  /// Butta via un'operazione rifiutata: resta quello che c'è sul server.
  Future<void> scarta(String id) async => (await _archivio).scarta(id);

  /// Prova adesso. Lo fa già da sola quando torna la rete, quando si torna sull'app e ogni tanto.
  Future<void> invia() async {
    await ref.read(sessioneProvider.future);
    await ref.read(archivioProvider)?.lavora();
  }

  Future<Archivio> get _archivio async {
    await ref.read(sessioneProvider.future); // appena aperta l'app non si sa ancora chi è entrato
    // In una variabile: letto nel return, Dart ne dedurrebbe un FutureOr e Riverpod 3.5 si romperebbe
    final archivio = ref.read(archivioProvider);
    if (archivio == null) {
      throw const ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");
    }
    return archivio;
  }
}

final codaProvider = NotifierProvider<CodaNotifier, List<Operazione>>(CodaNotifier.new);
