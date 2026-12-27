// Le voci dei disegni, e un provider finto che risponde come il server senza chiamarlo.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/ricorrenti/ricorrente.dart';
import 'package:carta/ricorrenti/ricorrenti.dart';
import 'package:carta/spese/spesa.dart';

import '../schermate/attrezzi.dart' as app;

export '../schermate/attrezzi.dart' hide apri;

const assente = ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');

Ricorrente voce(
  String id,
  String nome, {
  int? importo = 1000,
  bool variabile = false,
  String categoria = 'abbonamenti',
  Ambito ambito = Ambito.casa,
  Pagamento pagamento = Pagamento.carta,
  String? progetto,
  Cadenza cadenza = Cadenza.mensile,
  DateTime? inizio,
  DateTime? fine,
  bool abbonamento = false,
  int? preavviso,
  DateTime? prossima,
  DateTime? disdireEntro,
  Variazione? variazione,
  int spese = 3,
}) => Ricorrente(
  id: id,
  nome: nome,
  categoria: categoria,
  ambito: ambito,
  pagamento: pagamento,
  progetto: progetto,
  variabile: variabile,
  importo: variabile ? null : importo,
  cadenza: cadenza,
  inizio: inizio ?? DateTime(2026, 1, 5),
  fine: fine,
  abbonamento: abbonamento,
  preavviso: preavviso,
  modificata: 1800000000000,
  prossima: prossima,
  disdireEntro: disdireEntro,
  variazione: variazione,
  spese: spese,
);

final film = voce(
  'film',
  'Film in streaming',
  importo: 1399,
  ambito: Ambito.personale,
  inizio: DateTime(2025, 3, 22),
  abbonamento: true,
  prossima: DateTime(2027, 1, 22),
  variazione: (dal: DateTime(2026, 11, 22), prima: 1199, dopo: 1399),
  spese: 14,
);
final palestra = voce(
  'palestra',
  'Palestra',
  importo: 4500,
  categoria: 'persona',
  ambito: Ambito.personale,
  prossima: DateTime(2027, 2, 5),
  spese: 13,
);
final internet = voce(
  'internet',
  'Internet',
  importo: 2790,
  categoria: 'bollette',
  inizio: DateTime(2024, 6, 12),
  prossima: DateTime(2027, 2, 12),
  spese: 1,
);
final assicurazione = voce(
  'assicurazione',
  'Assicurazione casa',
  importo: 21400,
  cadenza: const Cadenza(1, Unita.anno),
  inizio: DateTime(2024, 3, 3),
  abbonamento: true,
  preavviso: 30,
  prossima: DateTime(2027, 3, 3),
  disdireEntro: DateTime(2027, 2, 1),
  spese: 0,
);
final luce = voce(
  'luce',
  'Bolletta della luce',
  variabile: true,
  categoria: 'bollette',
  pagamento: Pagamento.addebito,
  cadenza: const Cadenza(2, Unita.mese),
  inizio: DateTime(2025, 1, 20),
  prossima: DateTime(2027, 1, 20),
  spese: 12,
);
final corso = voce(
  'corso',
  'Corso di ceramica',
  importo: 6000,
  inizio: DateTime(2026, 1, 10),
  fine: DateTime(2026, 6, 10),
  spese: 6,
);

final daLuce = DaScrivere(ricorrente: 'luce', nome: 'Bolletta della luce', data: DateTime(2027, 1, 20), ultima: 7120);

/// La pagina dei disegni.
final disegno = Ricorrenti(
  voci: [luce, film, palestra, internet, assicurazione],
  daScrivere: [daLuce],
  mese: 10472,
  anno: 125668,
);

class FinteRicorrenti extends RicorrentiNotifier {
  FinteRicorrenti([this.iniziale = const AsyncLoading()]);

  FinteRicorrenti.con(Ricorrenti dati, {DateTime? lette, bool vecchia = false})
    : iniziale = AsyncData(VistaRicorrenti(dati, lette: lette, vecchia: vecchia));

  final AsyncValue<VistaRicorrenti> iniziale;

  /// Se c'è, le modifiche non riescono.
  Object? guasto;

  /// Quanto ci mette il server a rispondere a una modifica, e a una lettura.
  Duration attesa = Duration.zero, attesaLettura = Duration.zero;
  final chiamate = <String>[];
  Ricorrente? salvata;

  @override
  AsyncValue<VistaRicorrenti> build() => iniziale;

  Ricorrenti get dati => state.requireValue.dati;

  void metti(Ricorrenti dati) => state = AsyncData(VistaRicorrenti(dati));

  Future<void> _risponde(String che) async {
    chiamate.add(che);
    if (attesa > Duration.zero) await Future<void>.delayed(attesa);
    if (guasto != null) throw guasto!;
  }

  @override
  Future<void> aggiorna() async {
    chiamate.add('aggiorna');
    if (attesaLettura > Duration.zero) await Future<void>.delayed(attesaLettura);
  }

  @override
  Future<void> salva(Ricorrente voce) async {
    await _risponde('salva ${voce.id}');
    salvata = voce;
  }

  @override
  Future<void> scriviImporto(DaScrivere scadenza, int importo, {required String spesa}) async {
    await _risponde('scrivi ${scadenza.chiave} $importo $spesa');
    _senza(scadenza);
  }

  @override
  Future<void> salta(DaScrivere scadenza) async {
    await _risponde('salta ${scadenza.chiave}');
    _senza(scadenza);
  }

  @override
  Future<bool> togli(Ricorrente voce) async {
    await _risponde('togli ${voce.id}');
    metti(
      Ricorrenti(
        voci: [
          for (final v in dati.voci)
            if (v.id != voce.id) v,
        ],
        daScrivere: dati.daScrivere,
        mese: dati.mese,
        anno: dati.anno,
      ),
    );
    return voce.spese > 0;
  }

  void _senza(DaScrivere scadenza) => metti(
    Ricorrenti(
      voci: dati.voci,
      daScrivere: [
        for (final d in dati.daScrivere)
          if (d.chiave != scadenza.chiave) d,
      ],
      mese: dati.mese,
      anno: dati.anno,
    ),
  );
}

/// L'app aperta con queste voci.
Future<ProviderContainer> apri(
  WidgetTester tester, {
  String indirizzo = '/ricorrenti',
  FinteRicorrenti? ricorrenti,
  DateTime? giornoDiOggi,
  app.FintaSessione? sessione,
  List<Override> inoltre = const [],
}) => app.apri(
  tester,
  indirizzo: indirizzo,
  giornoDiOggi: giornoDiOggi,
  sessione: sessione,
  inoltre: [ricorrentiProvider.overrideWith(() => ricorrenti ?? FinteRicorrenti.con(disegno)), ...inoltre],
);

/// La riga con [nome] a sinistra: quello che c'è scritto a destra.
String valore(WidgetTester tester, String nome) {
  final riga = find.ancestor(of: find.text(nome), matching: find.byType(Row)).first;
  return tester.widgetList<Text>(find.descendant(of: riga, matching: find.byType(Text))).last.data!;
}
