// R18 dal vero, con la coda e i mesi dell'app: la spesa scritta a mano prima di fotografare lo scontrino diventa la sua, e
// non si conta due volte nemmeno quando la rete fa i capricci.
import 'package:carta/scontrini/bozza_scontrino.dart';
import 'package:carta/scontrini/scontrino_aperto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'foto_attrezzi.dart';

/// Il telefono con «Controlla» aperta sullo scontrino «a».
extension on Telefono {
  void apre() => c
    ..listen(daControllareProvider('a'), (_, _) {})
    ..listen(scontrinoProvider('a'), (_, _) {});

  BozzaScontrino get bozza => c.read(daControllareProvider('a'))!;
  void scrivi(BozzaScontrino Function(BozzaScontrino b) come) =>
      c.read(bozzaScontrinoProvider('a').notifier).scrivi(come(bozza));

  /// Quello che fa la pagina con «Conferma».
  Future<void> conferma() {
    final b = bozza;
    c.read(bozzaScontrinoProvider('a').notifier).scrivi(b);
    final momento = c.read(oraProvider)().millisecondsSinceEpoch;
    return c.read(scontrinoProvider('a').notifier).conferma(b.corpo(avvio!, momento: momento), sua: b.sua);
  }

  List<(String, int)> spese([AnnoMese mese = gennaio]) => [
    for (final s in c.read(vistaMeseProvider(mese)).requireValue.spese) (s.descrizione, s.importo),
  ];
}

Spesa piastrelle({DateTime? data}) => spesa(
  'mano',
  8430,
  descrizione: 'Piastrelle',
  data: data ?? DateTime(2027, 1, 14),
  categoria: 'casa',
  ambito: Ambito.casa,
  progetto: 'bagno',
  nota: 'per il muro',
  modificata: inizio.millisecondsSinceEpoch,
);

ServerScontrini conUno(ServerFinto server, [Json campi = const {}]) {
  server.mettiProgetto('bagno', 'Bagno');
  return conScontrini(server)
    ..scontrini['a'] = tecnomat('a', {'modificato': 1000, 'progetto': null, 'foto': <Json>[], ...campi})
    ..pezzi['a'] = {};
}

void main() {
  prova('R18: scritta a mano, e poi confermato lo scontrino: resta una spesa sola, con il suo nome', (async, server) {
    conUno(server);
    server.mettiSpesa(piastrelle());
    final t = Telefono(server)..guarda();
    async.subito();
    t.apre();
    async.subito();
    expect(t.bozza.giaScritta!.id, 'mano');
    expect(t.bozza.manca(t.avvio!), 'Manca la risposta: è la stessa spesa?');
    t.scrivi((b) => b.rispondi(true));
    expect(t.bozza.manca(t.avvio!), isNull);
    aspetta(async, t.conferma());
    async.subito();
    expect(t.spese(), [('Piastrelle', 8430)]);
    expect((server.spese['mano']!['scontrino'], server.spese['mano']!['nota']), ('a', 'per il muro'));
    expect(t.speso('bagno'), 8430);
  });

  prova('R18: scritta di fretta, senza categoria: vale quello che dice lo scontrino', (async, server) {
    conUno(server, {'categoria': 'alimentari', 'ambito': 'casa', 'pagamento': 'contanti'});
    server.mettiSpesa(
      spesa(
        'mano',
        8430,
        descrizione: 'Super risparmio',
        data: DateTime(2027, 1, 14),
        categoria: 'altro',
        ambito: Ambito.personale,
        modificata: inizio.millisecondsSinceEpoch,
      ),
    );
    final t = Telefono(server)..guarda();
    async.subito();
    t.apre();
    async.subito();
    t.scrivi((b) => b.rispondi(true));
    final corpo = t.bozza.corpo(t.avvio!, momento: 1);
    expect((corpo['categoria'], corpo['ambito'], corpo['pagamento']), ('alimentari', 'casa', 'contanti'));
    expect(((corpo['parti'] as List<dynamic>).single as Json)['spesa'], 'mano');
  });

  prova('R18: è ancora in coda, perché il server non la prende: prima parte lei, poi la conferma', (async, server) {
    conUno(server);
    final t = Telefono(server)..guarda();
    async.subito();
    server.prossimi.addAll([Guasto.rotto]);
    aspetta(async, t.coda.salva(piastrelle()));
    async.subito();
    expect(t.inCoda, hasLength(1));
    t.apre();
    async.subito();
    expect(t.bozza.giaScritta!.id, 'mano', reason: 'si cerca anche tra quelle non ancora partite');
    t.scrivi((b) => b.rispondi(true));
    server.richieste.clear();
    aspetta(async, t.conferma());
    expect(server.richieste.where((r) => r.startsWith('PUT')), ['PUT /spese/mano', 'PUT /scontrini/a/conferma']);
    async.subito();
    expect(t.inCoda, isEmpty);
    expect(t.spese(), [('Piastrelle', 8430)]);
    expect(server.spese.keys, ['mano']);
  });

  prova('R18: il server l\'aveva rifiutata: confermando non resta niente da sistemare', (async, server) {
    conUno(server);
    server.rifiuta['mano'] = 'Così non va';
    final t = Telefono(server)..guarda();
    async.subito();
    aspetta(async, t.coda.salva(piastrelle()));
    async.subito();
    expect(t.inCoda.single.errore, 'Così non va');
    t.apre();
    async.subito();
    t.scrivi((b) => b.rispondi(true));
    aspetta(async, t.conferma());
    async.subito();
    expect(t.inCoda, isEmpty);
    expect(t.spese().map((s) => s.$2), [8430]);
  });

  prova('R18: la risposta alla conferma si perde: riprovando è ancora la stessa spesa', (async, server) {
    conUno(server);
    server.mettiSpesa(piastrelle());
    final t = Telefono(server)..guarda();
    async.subito();
    t.apre();
    async.subito();
    t.scrivi((b) => b.rispondi(true));
    server.prossimi.add(Guasto.risposta);
    expect(() => aspetta(async, t.conferma()), throwsA(isA<ErroreRete>()));
    // torna la rete: il mese si rilegge, e adesso quella spesa ha già questo scontrino
    t.risveglio.add(null);
    async.subito();
    expect(server.spese['mano']!['scontrino'], 'a');
    expect((t.bozza.sua?.id, t.bozza.adesso.nota, t.bozza.parti.single.progetto), ('mano', 'per il muro', 'bagno'));
    aspetta(async, t.conferma());
    async.subito();
    expect(server.spese.keys, ['mano']);
    expect(t.spese(), [('Piastrelle', 8430)]);
  });

  prova('R18: a cavallo di due mesi si legge anche quello prima, senza rileggere un mese che non c\'entra', (
    async,
    server,
  ) {
    conUno(server, {'data': '2027-01-02'});
    server.mettiSpesa(piastrelle(data: DateTime(2026, 12, 30)));
    final t = Telefono(server)..guarda();
    async.subito();
    expect(server.richieste, isNot(contains('GET /mese/2026-12')));
    server.viaggio = const Duration(milliseconds: 200);
    t.apre();
    async.elapse(const Duration(milliseconds: 500));
    expect(server.richieste, contains('GET /mese/2026-12'));
    expect(t.bozza.cercando, isTrue);
    expect(t.bozza.manca(t.avvio!), "Guardo se l'avevi già scritta…");
    async.secondi(2);
    expect((t.bozza.cercando, t.bozza.giaScritta!.id), (false, 'mano'));
    expect(server.richieste, isNot(contains('GET /mese/2027-02')));
  });

  prova('R18: la toglie intanto un altro telefono: la domanda sparisce, e la conferma va', (async, server) {
    conUno(server);
    server.mettiSpesa(piastrelle());
    final t = Telefono(server)..guarda();
    async.subito();
    t.apre();
    async.subito();
    t.scrivi((b) => b.rispondi(true));
    server.spese.remove('mano');
    t.risveglio.add(null);
    async.subito();
    expect((t.bozza.giaScritta, t.bozza.stessa, t.bozza.manca(t.avvio!)), (null, null, null));
    aspetta(async, t.conferma());
    async.subito();
    expect(t.spese(), [('Tecnomat', 8430)]);
  });
}
