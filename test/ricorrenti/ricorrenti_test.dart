// Il provider delle voci ricorrenti contro un server finto: che cosa si vede subito, che cosa resta senza rete, e che
// cosa succede quando le risposte si perdono o arrivano in ritardo.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/ricorrenti/ricorrente.dart';
import 'package:carta/ricorrenti/ricorrenti.dart';

import '../stato/banco.dart';
import 'attrezzi_ricorrenti.dart' show voce;
import 'server_ricorrenti.dart';

extension on Telefono {
  void guardaRicorrenti() => c.listen(ricorrentiProvider, (_, _) {});
  RicorrentiNotifier get ricorrenti => c.read(ricorrentiProvider.notifier);
  AsyncValue<VistaRicorrenti> get stato => c.read(ricorrentiProvider);
  VistaRicorrenti get vista => stato.requireValue;
  List<String> get nomi => [for (final v in vista.dati.voci) v.nome];
}

/// Quante volte è arrivata una richiesta.
int quante(ServerFinto server, String quale) => server.richieste.where((r) => r == quale).length;

void provaR(String nome, void Function(FakeAsync async, ServerFinto server, ServerRicorrenti ricorrenti) corpo) =>
    prova(nome, (async, server) => corpo(async, server, ServerRicorrenti(server)));

void main() {
  group('che cosa si vede:', () {
    provaR('le voci arrivano, e quello che ha dato il server si legge tutto', (async, server, r) {
      r
        ..metti('film', 'Film', importo: 1399, inizio: '2025-03-22', preavviso: 5)
        ..metti('luce', 'Luce', importo: null, ogni: 2, inizio: '2026-11-20');
      final t = Telefono(server)..guardaRicorrenti();
      expect(t.stato, isA<AsyncLoading<VistaRicorrenti>>());
      async.subito();
      expect(t.nomi, ['Luce', 'Film']);
      final film = t.vista.dati.voce('film')!;
      expect((film.importo, film.prossima, film.disdireEntro), (1399, DateTime(2027, 1, 22), DateTime(2027, 1, 17)));
      expect(t.vista.dati.daScrivere.single.data, DateTime(2027, 1, 20));
      expect((t.vista.vecchia, t.vista.dati.mese, t.vista.dati.anno), (false, 1000, 12000));
      expect(quante(server, 'GET /ricorrenti'), 1);
    });

    provaR('riaprendo l\'app si vedono subito le ultime, anche senza rete', (async, server, r) {
      r.metti('film', 'Film');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      t.chiudi();
      server.guasto = Guasto.spento;
      final dopo = Telefono(server, deposito: t.deposito)..guardaRicorrenti();
      async.subito();
      expect(dopo.nomi, ['Film']);
      expect(dopo.vista.vecchia, isTrue);
      expect(dopo.vista.lette, inizio);

      // torna la rete: quelle nuove
      r.metti('gas', 'Gas', inizio: '2027-01-30');
      server.guasto = null;
      dopo.risveglio.add(null);
      async.subito();
      expect(dopo.nomi, ['Gas', 'Film']);
      expect(dopo.vista.vecchia, isFalse);
    });

    provaR('senza rete e senza niente sul telefono lo dice, e riprovando si vede che prova', (async, server, r) {
      r.metti('film', 'Film');
      server.guasto = Guasto.spento;
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      expect(t.stato.error, isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.assente));
      server.guasto = Guasto.muto;
      t.ricorrenti.aggiorna();
      expect(t.stato, isA<AsyncLoading<VistaRicorrenti>>());
      async.secondi(13);
      expect(t.stato.hasError, isTrue);
      server.guasto = null;
      t.ricorrenti.aggiorna();
      async.subito();
      expect(t.nomi, ['Film']);
    });

    provaR('una voce rovinata sul telefono, o di un\'altra versione, non impedisce di leggere', (async, server, r) {
      r.metti('film', 'Film');
      for (final rovinata in ['{', '{}', '{"lette": 1, "dati": {"voci": [{}]}}']) {
        final deposito = DepositoCapriccioso()..voci['${Chiavi(email).tutte}ricorrenti'] = rovinata;
        final t = Telefono(server, deposito: deposito)..guardaRicorrenti();
        async.subito();
        expect(t.nomi, ['Film'], reason: rovinata);
        t.chiudi();
      }
    });

    provaR('se il telefono non riesce a conservarle si vedono lo stesso', (async, server, r) {
      r.metti('film', 'Film');
      final t = Telefono(server)..guardaRicorrenti();
      t.deposito.pieno = true;
      async.subito();
      expect(t.nomi, ['Film']);
    });

    provaR('uscendo se ne vanno dal telefono, anche se una lettura è ancora in viaggio', (async, server, r) {
      r.metti('film', 'Film');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      server.viaggio = const Duration(seconds: 1);
      t.ricorrenti.aggiorna();
      aspetta(async, t.c.read(sessioneProvider.notifier).esci());
      async.secondi(10);
      expect(t.deposito.voci, isEmpty);
      expect(t.stato, isA<AsyncLoading<VistaRicorrenti>>());
    });

    provaR('un 401 chiude la sessione, come da ogni altra parte', (async, server, r) {
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      server.token.clear();
      t.ricorrenti.aggiorna();
      async.subito();
      expect(t.c.read(sessioneProvider).value, isNull);
    });
  });

  group('le scadenze:', () {
    provaR('V2 e V5 · quelle fisse si registrano da sole, anche dopo giorni spenti, e l\'app le ritrova', (
      async,
      server,
      r,
    ) {
      r.metti('palestra', 'Palestra', importo: 4500, unita: 'settimana', inizio: '2027-01-18');
      final t = Telefono(server)
        ..guarda()
        ..guardaRicorrenti();
      async.subito();
      expect(server.spese, isEmpty);
      // il telefono resta aperto due settimane, e nessuno tocca niente: a mezzanotte rilegge
      async.elapse(const Duration(days: 14));
      expect(server.spese.keys, ['r-palestra-2027-01-18', 'r-palestra-2027-01-25']);
      expect(t.vista.dati.voce('palestra')!.prossima, DateTime(2027, 2, 1));
      expect(t.vista.dati.voce('palestra')!.spese, 2);
    });

    provaR('V3 · a una settimana dalla data la voce che cambia chiede l\'importo', (async, server, r) {
      r.metti('luce', 'Luce', importo: null, inizio: '2027-01-25');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      expect(t.vista.dati.daScrivere, isEmpty, reason: 'mancano nove giorni');
      async.elapse(const Duration(days: 2));
      expect(t.vista.dati.daScrivere.single.chiave, 'luce 2027-01-25');
    });

    provaR('V4 · scritto l\'importo nasce la spesa, e il mese la mostra', (async, server, r) {
      r.metti('luce', 'Luce', importo: null, inizio: '2027-01-20');
      final t = Telefono(server)
        ..guarda()
        ..guardaRicorrenti();
      async.subito();
      aspetta(async, t.ricorrenti.scriviImporto(t.vista.dati.daScrivere.single, 7340, spesa: 'mia'));
      async.subito();
      expect(r.corpi.last, {'importo': 7340, 'spesa': 'mia', 'modificata': isA<int>()});
      expect((server.spese['mia']!['importo'], server.spese['mia']!['data']), (7340, '2027-01-20'));
      expect(t.vista.dati.daScrivere, isEmpty);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.spese.single.id, 'mia');
    });

    provaR('V4 · se la risposta si perde lo si riscrive, e la spesa resta una', (async, server, r) {
      r.metti('luce', 'Luce', importo: null, inizio: '2027-01-20');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      final luce = t.vista.dati.daScrivere.single;
      server.prossimi.add(Guasto.risposta);
      expect(
        () => aspetta(async, t.ricorrenti.scriviImporto(luce, 7340, spesa: 'mia')),
        throwsA(isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.assente)),
      );
      expect(t.vista.dati.daScrivere, [luce], reason: 'finché non si sa, resta da scrivere');
      aspetta(async, t.ricorrenti.scriviImporto(luce, 7340, spesa: 'mia'));
      expect(server.spese.keys, ['mia']);
      expect(t.vista.dati.daScrivere, isEmpty);
    });

    provaR('V9 · saltata una volta non torna, e la prossima è quella dopo', (async, server, r) {
      r.metti('luce', 'Luce', importo: null, inizio: '2027-01-20');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      aspetta(async, t.ricorrenti.salta(t.vista.dati.daScrivere.single));
      expect(r.corpi.last, {'salta': true});
      async.elapse(const Duration(days: 6));
      expect(t.vista.dati.daScrivere, isEmpty);
      expect(t.vista.dati.voce('luce')!.prossima, DateTime(2027, 2, 20));
      expect(server.spese, isEmpty);
    });
  });

  group('cambiare una voce:', () {
    provaR('V1 · la voce nuova arriva com\'è stata scritta', (async, server, r) {
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      aspetta(
        async,
        t.ricorrenti.salva(
          voce(
            'nuova',
            'Assicurazione',
            importo: 21400,
            cadenza: const Cadenza(1, Unita.anno),
            inizio: DateTime(2027, 3, 3),
            abbonamento: true,
            preavviso: 30,
          ),
        ),
      );
      expect(r.corpi.single, {
        'nome': 'Assicurazione',
        'categoria': 'abbonamenti',
        'ambito': 'casa',
        'pagamento': 'carta',
        'progetto': null,
        'variabile': false,
        'importo': 21400,
        'ogni': 1,
        'unita': 'anno',
        'inizio': '2027-03-03',
        'fine': null,
        'abbonamento': true,
        'preavviso': 30,
        'modificata': 1800000000000,
      });
      expect(t.nomi, ['Assicurazione']);
    });

    provaR('V1 · se il server non la vuole dice perché, e non cambia niente', (async, server, r) {
      r.rifiuta['nuova'] = "Questa categoria non c'è più: scegline un'altra";
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      expect(
        () => aspetta(async, t.ricorrenti.salva(voce('nuova', 'Affitto'))),
        throwsA(isA<ErroreRete>().having((e) => e.messaggio, 'frase', startsWith('Questa categoria'))),
      );
      expect(t.nomi, isEmpty);
    });

    provaR('V7 · il prezzo nuovo vale dalla prossima scadenza, e si sa quello di prima', (async, server, r) {
      r.metti('film', 'Film', importo: 1199, inizio: '2027-01-10');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      aspetta(async, t.ricorrenti.salva(voce('film', 'Film', importo: 1399, inizio: DateTime(2027, 1, 10))));
      expect(t.vista.dati.voce('film')!.variazione, (dal: DateTime(2027, 2, 10), prima: 1199, dopo: 1399));
    });

    provaR('V10 · con delle spese si chiude, senza sparisce: lo dice il server', (async, server, r) {
      r
        ..metti('palestra', 'Palestra', inizio: '2027-01-16')
        ..metti('corso', 'Corso', inizio: '2027-03-01');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      expect(aspetta(async, t.ricorrenti.togli(t.vista.dati.voce('palestra')!)), isTrue);
      expect(t.vista.dati.voce('palestra')!.finita, isTrue);
      expect(aspetta(async, t.ricorrenti.togli(t.vista.dati.voce('corso')!)), isFalse);
      expect(t.nomi, ['Palestra']);
      expect(server.spese, hasLength(1), reason: 'quelle già registrate restano');
    });

    provaR('senza rete non cambia niente, e lo dice', (async, server, r) {
      r.metti('film', 'Film');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      server.guasto = Guasto.spento;
      for (final prova in <Future<void> Function()>[
        () => t.ricorrenti.salva(voce('film', 'Cinema')),
        () => t.ricorrenti.togli(t.vista.dati.voce('film')!),
      ]) {
        expect(
          () => aspetta(async, prova()),
          throwsA(isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.assente)),
        );
      }
      expect(t.nomi, ['Film']);
      expect(t.vista.vecchia, isFalse);
    });

    provaR('una lettura partita prima non copre quello che si è appena cambiato', (async, server, r) {
      r.metti('film', 'Film');
      final t = Telefono(server)..guardaRicorrenti();
      async.subito();
      // la lettura vede il server di adesso, ma la sua risposta arriva dopo quella della modifica
      server.prossimi.add(null);
      server.viaggio = const Duration(milliseconds: 500);
      t.ricorrenti.aggiorna();
      async.elapse(const Duration(milliseconds: 600));
      server.viaggio = Duration.zero;
      aspetta(async, t.ricorrenti.salva(voce('film', 'Cinema', inizio: DateTime(2027, 2, 5))));
      expect(t.nomi, ['Cinema']);
      async.secondi(2);
      expect(t.nomi, ['Cinema']);
      expect(quante(server, 'GET /ricorrenti'), 3, reason: 'quella superata si rifà');
    });

    provaR('dopo ogni modifica si rileggono il mese e «Ti aspettano»', (async, server, r) {
      r.metti('luce', 'Luce', importo: null, inizio: '2027-01-20');
      final t = Telefono(server)
        ..guarda()
        ..guardaRicorrenti();
      async.subito();
      final prima = quante(server, 'GET /mese/2027-01');
      aspetta(async, t.ricorrenti.salta(t.vista.dati.daScrivere.single));
      async.subito();
      expect(quante(server, 'GET /mese/2027-01'), prima + 1);
    });
  });

  test('tutto quello che arriva si ricorda uguale', () {
    final v = voce(
      'x',
      'Palestra',
      progetto: 'bagno',
      cadenza: const Cadenza(2, Unita.settimana),
      fine: DateTime(2028, 2, 29),
      abbonamento: true,
      preavviso: 15,
      prossima: DateTime(2027, 2, 5),
      disdireEntro: DateTime(2027, 1, 21),
      variazione: (dal: DateTime(2026, 12, 5), prima: 900, dopo: 1000),
    );
    final ricorrenti = Ricorrenti(
      voci: [v],
      daScrivere: [DaScrivere(ricorrente: 'x', nome: 'Palestra', data: DateTime(2027, 2, 5), ultima: 900)],
      mese: 1,
      anno: 2,
    );
    expect(jsonGiro(Ricorrenti.daJson(jsonGiro(ricorrenti))), jsonGiro(ricorrenti));
  });
}
