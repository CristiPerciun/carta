import 'package:flutter_test/flutter_test.dart';

import 'banco.dart';

void main() {
  prova('C1: una spesa salvata parte subito ed entra nel mese una volta sola', (async, server) {
    final t = Telefono(server)..guarda();
    async.subito();
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);

    aspetta(async, t.coda.salva(spesa('a', 4250)));
    final vista = t.c.read(vistaMeseProvider(gennaio)).requireValue;
    expect(vista.totale, 4250);
    async.subito();
    expect(server.spese.keys, ['a']);
    expect(server.cambiamenti, 1);
    expect(t.inCoda, isEmpty);
    expect(t.scritte, isEmpty);
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 4250);
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.inPartenza, isEmpty);
  });

  prova('salva torna appena è scritta sul telefono, senza aspettare il server', (async, server) {
    server.guasto = Guasto.muto;
    final t = Telefono(server)..guarda();
    async.subito();
    var salvata = false;
    t.coda.salva(spesa('a', 4250)).then((_) => salvata = true);
    async.flushMicrotasks();
    expect(salvata, isTrue);
    expect(t.scritte.single.id, 'a');
    expect(t.inCoda.single.id, 'a');
  });

  prova('C2: senza rete resta sul telefono e parte da sola quando la rete torna', (async, server) {
    server.guasto = Guasto.spento;
    final t = Telefono(server)..guarda();
    async.subito();
    aspetta(async, t.coda.salva(spesa('a', 4250)));
    async.secondi(3);
    expect(t.inCoda.single.id, 'a');
    expect(server.spese, isEmpty);

    server.guasto = null;
    t.risveglio.add(null);
    async.subito();
    expect(server.spese.keys, ['a']);
    expect(server.cambiamenti, 1);
    expect(t.inCoda, isEmpty);
  });

  prova('riprova da sola con attese che crescono, da 10 secondi a 5 minuti', (async, server) {
    server.guasto = Guasto.spento;
    final t = Telefono(server);
    async.subito();
    aspetta(async, t.coda.salva(spesa('a', 4250)));
    server.richieste.clear();
    server.momenti.clear();
    aspetta(async, t.coda.invia());
    final da = server.momenti.single;
    async.elapse(const Duration(minutes: 30));
    expect([for (final m in server.momenti) m - da], [0, 10, 30, 70, 150, 310, 610, 910, 1210, 1510]);
    expect(server.richieste.toSet(), {'PUT /spese/a'}, reason: 'se non risponde nessuno non si chiede altro');

    // una spesa nuova è un motivo per riprovare subito, e per ricominciare dalle attese brevi
    server.momenti.clear();
    final adesso = async.elapsed.inSeconds;
    aspetta(async, t.coda.salva(spesa('b', 100)));
    async.secondi(35);
    expect([for (final m in server.momenti) m - adesso], [0, 10, 30]);
  });

  prova('un server che non risponde mai si lascia perdere dopo 12 secondi', (async, server) {
    final t = Telefono(server)..guarda();
    async.subito();
    server.guasto = Guasto.muto;
    aspetta(async, t.coda.salva(spesa('a', 4250)));
    async.secondi(11);
    expect(server.richieste.where((r) => r.startsWith('PUT')).length, 1);
    server.guasto = null;
    async.secondi(12); // 12 di attesa e 10 prima di riprovare: è appena ripartita
    expect(server.richieste.where((r) => r.startsWith('PUT')).length, 2);
    expect(server.spese.keys, ['a']);
  });

  prova('partono nell\'ordine in cui sono nate, una alla volta', (async, server) {
    server.guasto = Guasto.spento;
    final t = Telefono(server);
    async.subito();
    for (final id in ['c', 'a', 'b']) {
      aspetta(async, t.coda.salva(spesa(id, 100)));
    }
    aspetta(async, t.coda.salva(spesa('c', 200))); // corretta, ma resta la prima
    expect([for (final o in t.inCoda) o.id], ['c', 'a', 'b']);
    server
      ..guasto = null
      ..viaggio = const Duration(milliseconds: 300)
      ..richieste.clear()
      ..momenti.clear();
    t.risveglio.add(null);
    async.elapse(const Duration(milliseconds: 500));
    expect(server.richieste, ['PUT /spese/c']);
    async.secondi(5);
    expect(server.richieste.where((r) => r.startsWith('PUT')), ['PUT /spese/c', 'PUT /spese/a', 'PUT /spese/b']);
    expect(server.spese['c']!['importo'], 200);
  });

  group('la risposta si perde', () {
    for (final guasto in [Guasto.risposta, Guasto.mutoMaArrivata]) {
      prova('$guasto: si rimanda uguale e sul server ce n\'è una sola', (async, server) {
        server.mettiProgetto('p', 'Bagno', budget: 100000);
        final t = Telefono(server)..guarda();
        async.subito();
        expect(t.speso('p'), 0);

        server.prossimi.add(guasto);
        aspetta(async, t.coda.salva(spesa('a', 4250, progetto: 'p', categoria: 'casa')));
        async.secondi(guasto == Guasto.risposta ? 1 : 13);
        expect(server.spese.keys, ['a'], reason: 'era arrivata');
        expect(t.inCoda.single.id, 'a', reason: 'ma da qui non si sa');
        expect(t.speso('p'), 4250);

        // intanto il mese si rilegge: la spesa c'è già, e nel telefono pure
        t.risveglio.add(null);
        async.subito();
        expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 4250);
        expect(t.speso('p'), 4250);
        async.secondi(30);
        expect(t.inCoda, isEmpty);
        expect(server.cambiamenti, 1);
        expect(t.speso('p'), 4250);
      });
    }

    prova('con il server che risponde solo alle letture lo speso dei progetti non raddoppia', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      final t = Telefono(server)..guarda();
      async.subito();
      server.guastoScritture = Guasto.risposta;
      aspetta(async, t.coda.salva(spesa('a', 4250, progetto: 'p')));
      async.subito();
      server.guastoScritture = Guasto.rotto;
      for (var i = 0; i < 6; i++) {
        t.risveglio.add(null);
        async.subito();
        expect(t.inCoda.length, 1);
        expect(t.speso('p'), 4250, reason: 'giro $i');
        expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 4250);
      }
      server.guastoScritture = null;
      async.elapse(const Duration(minutes: 1));
      expect(t.inCoda, isEmpty);
      expect(t.speso('p'), 4250);
      expect(server.cambiamenti, 1);
    });
  });

  prova('una richiesta data per persa che arriva più tardi non rifà una spesa già tolta', (async, server) {
    final t = Telefono(server)..guarda();
    async.subito();
    server.prossimi.add(Guasto.tardi);
    aspetta(async, t.coda.salva(spesa('a', 100)));
    async.secondi(13); // l'app ha smesso di aspettarla
    aspetta(async, t.coda.togli(spesa('a', 100)));
    async.secondi(2);
    expect(t.inCoda, isEmpty);
    async.secondi(20); // e adesso arriva
    expect(server.richieste.where((r) => !r.startsWith('GET')), ['PUT /spese/a', 'DELETE /spese/a']);
    expect(server.spese, isEmpty);
  });

  group('rifiutata', () {
    prova('si segna con la frase del server e le altre vanno avanti', (async, server) {
      server.rifiuta['a'] = "Il progetto non c'è più: sceglilo di nuovo";
      final t = Telefono(server)..guarda();
      server.guasto = Guasto.spento;
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 100)));
      aspetta(async, t.coda.salva(spesa('b', 200)));
      server.guasto = null;
      t.risveglio.add(null);
      async.subito();
      expect(server.spese.keys, ['b']);
      expect(t.inCoda.single.id, 'a');
      expect(t.inCoda.single.errore, "Il progetto non c'è più: sceglilo di nuovo");
      expect(t.scritte.single.errore, isNotNull, reason: 'anche dopo aver chiuso l\'app');
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 300, reason: 'l\'ha scritta: si vede e conta');

      server.richieste.clear();
      async.elapse(const Duration(hours: 1));
      expect(server.richieste.where((r) => r.startsWith('PUT')), isEmpty, reason: 'da sola non parte più');

      // corretta, riparte
      server.rifiuta.clear();
      aspetta(async, t.coda.salva(spesa('a', 150)));
      async.subito();
      expect(server.spese['a']!['importo'], 150);
      expect(t.inCoda, isEmpty);
    });

    prova('scartarla lascia quello che c\'è sul server', (async, server) {
      server.mettiSpesa(spesa('a', 100, modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      server.rifiuta['a'] = 'No';
      aspetta(async, t.coda.salva(spesa('a', 999), prima: spesa('a', 100, modificata: 5)));
      async.subito();
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 999);
      aspetta(async, t.coda.scarta('a'));
      expect(t.inCoda, isEmpty);
      expect(t.scritte, isEmpty);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 100);
    });

    prova('scarta non tocca una spesa che deve ancora partire', (async, server) {
      server.guasto = Guasto.spento;
      final t = Telefono(server);
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 100)));
      aspetta(async, t.coda.scarta('a'));
      expect(t.inCoda.single.id, 'a');
      expect(t.scritte.single.id, 'a');
    });

    prova('se il server non vuole toglierla la spesa torna a vedersi', (async, server) {
      server.mettiSpesa(spesa('a', 100, modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      server.rifiuta['a'] = 'Questa spesa ha uno scontrino: si toglie da lì';
      server.viaggio = const Duration(seconds: 1);
      aspetta(async, t.coda.togli(spesa('a', 100, modificata: 5)));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
      async.secondi(2);
      expect(t.inCoda.single.errore, contains('scontrino'));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 100);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.inPartenza, isEmpty);

      // e se poi la si corregge è ancora lei, anche dopo aver chiuso l'app: sul server non è mai andata via
      server.rifiuta.clear();
      t.chiudi();
      final dopo = Telefono(server, deposito: t.deposito)..guarda();
      async.secondi(5);
      expect(server.spese['a']!['importo'], 100, reason: 'da sola non riprova a toglierla');
      aspetta(async, dopo.coda.salva(spesa('a', 150, modificata: 900), prima: spesa('a', 100, modificata: 5)));
      async.secondi(5);
      expect({for (final s in server.spese.values) s['id']: s['importo']}, {'a': 150});
      expect(dopo.inCoda, isEmpty);
    });
  });

  group('più modifiche alla stessa spesa', () {
    prova('sono una sola, con il primo «prima» e al posto della prima', (async, server) {
      server.mettiSpesa(spesa('a', 100, modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      server.guasto = Guasto.spento;
      aspetta(async, t.coda.salva(spesa('a', 200), prima: spesa('a', 100, modificata: 5)));
      aspetta(async, t.coda.salva(spesa('b', 7)));
      aspetta(async, t.coda.salva(spesa('a', 300), prima: spesa('a', 200)));
      expect([for (final o in t.inCoda) (o.id, o.prima?.importo, o.dopo?.importo)], [('a', 100, 300), ('b', null, 7)]);
      expect(t.scritte.length, 2);
      server.guasto = null;
      server.richieste.clear();
      t.risveglio.add(null);
      async.subito();
      expect(server.richieste.where((r) => r.startsWith('PUT')), ['PUT /spese/a', 'PUT /spese/b']);
      expect(server.spese['a']!['importo'], 300);
    });

    prova('toglierla prende il posto del salvataggio, e si manda lo stesso', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      final t = Telefono(server)..guarda();
      async.subito();
      server.prossimi.add(Guasto.risposta); // arriva, ma non lo sappiamo
      aspetta(async, t.coda.salva(spesa('a', 100, progetto: 'p')));
      async.subito();
      server.guasto = Guasto.spento;
      aspetta(async, t.coda.togli(spesa('a', 100, progetto: 'p')));
      expect(t.inCoda.single.dopo, isNull);
      expect(t.inCoda.single.nuova, isTrue);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
      expect(t.speso('p'), 0, reason: 'nei conti del telefono non c\'era mai entrata');
      server.guasto = null;
      server.richieste.clear();
      t.risveglio.add(null);
      async.subito();
      expect(server.richieste.first, 'DELETE /spese/a');
      expect(server.spese, isEmpty);
      expect(t.inCoda, isEmpty);
      expect(t.speso('p'), 0);
    });

    prova('anche con l\'orologio del telefono indietro vince l\'ultima', (async, server) {
      server.mettiSpesa(spesa('a', 100, modificata: 9000));
      final t = Telefono(server)..guarda();
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 200, modificata: 10), prima: spesa('a', 100, modificata: 9000)));
      async.subito();
      expect(server.spese['a']!['importo'], 200);
      expect(server.spese['a']!['modificata'], 9001);
    });

    prova('se chi corregge dimentica «prima», i conti dei progetti tornano lo stesso', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      server.mettiSpesa(spesa('a', 100, progetto: 'p', modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      expect(t.speso('p'), 100);
      server.guasto = Guasto.spento;
      aspetta(async, t.coda.salva(spesa('a', 250, progetto: 'p')));
      expect(t.speso('p'), 250);
    });
  });

  group('C5: mentre sta partendo', () {
    void parte(ServerFinto server) => server.viaggio = const Duration(seconds: 1);

    prova('una correzione parte dopo e non si perde', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      final t = Telefono(server)..guarda();
      async.subito();
      parte(server);
      aspetta(async, t.coda.salva(spesa('a', 100, progetto: 'p')));
      async.secondi(1); // sul server, la risposta sta tornando
      expect(server.spese['a']!['importo'], 100);
      aspetta(async, t.coda.salva(spesa('a', 300, progetto: 'p', modificata: 2000), prima: spesa('a', 100)));
      expect(t.speso('p'), 300);
      async.secondi(1);
      expect(t.inCoda.single.prima!.importo, 100, reason: 'adesso il server ha la prima');
      expect(t.speso('p'), 300);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 300);
      async.secondi(10);
      expect(server.spese['a']!['importo'], 300);
      expect(t.inCoda, isEmpty);
      expect(t.speso('p'), 300);
    });

    prova('toglierla la toglie anche dal server', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      parte(server);
      aspetta(async, t.coda.salva(spesa('a', 100)));
      aspetta(async, t.coda.togli(spesa('a', 100)));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
      async.secondi(10);
      expect(server.spese, isEmpty);
      expect(t.inCoda, isEmpty);
      expect(server.richieste.where((r) => !r.startsWith('GET')), ['PUT /spese/a', 'DELETE /spese/a']);
    });

    prova('ripensarci mentre si sta togliendo la rimette, con un id nuovo', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      server.mettiSpesa(spesa('a', 100, progetto: 'p', modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      parte(server);
      aspetta(async, t.coda.togli(spesa('a', 100, progetto: 'p', modificata: 5)));
      expect(t.speso('p'), 0);
      aspetta(async, t.coda.salva(spesa('a', 100, progetto: 'p', modificata: 5)));
      expect(t.speso('p'), 100);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 100);
      async.secondi(20);
      expect(t.inCoda, isEmpty);
      expect(server.spese.values.single['importo'], 100);
      expect(server.spese.keys.single, isNot('a'), reason: 'il server non vuole più quell\'id');
      expect(t.speso('p'), 100);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 100);
    });

    prova('un rifiuto di quella vecchia non ferma la correzione', (async, server) {
      server.rifiuta['a'] = 'Così no';
      final t = Telefono(server)..guarda();
      async.subito();
      parte(server);
      aspetta(async, t.coda.salva(spesa('a', 100)));
      aspetta(async, t.coda.salva(spesa('a', 300, modificata: 2000)));
      async.secondi(1); // il rifiuto della prima torna adesso
      server.rifiuta.clear();
      async.secondi(10);
      expect(server.spese['a']!['importo'], 300);
      expect(t.inCoda, isEmpty);
    });
  });

  group('ripensarci dopo averla tolta', () {
    prova('se non era ancora partito niente resta la stessa', (async, server) {
      server.mettiSpesa(spesa('a', 100, modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      server.guasto = Guasto.spento;
      t.deposito.lentezza = const Duration(milliseconds: 100); // il «togli» non fa in tempo a partire
      t.coda.togli(spesa('a', 100, modificata: 5));
      final rimessa = t.coda.salva(spesa('a', 100, modificata: 5));
      aspetta(async, rimessa);
      expect(t.inCoda.single.id, 'a');
      expect(t.inCoda.single.dopo!.importo, 100);
      t.deposito.lentezza = Duration.zero;
      server.guasto = null;
      async.elapse(const Duration(minutes: 1));
      expect(server.spese.keys, ['a']);
    });

    prova('se il server l\'ha già tolta torna con un id nuovo', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 100)));
      async.subito();
      aspetta(async, t.coda.togli(spesa('a', 100)));
      async.subito();
      expect(server.tolte, {'a'});
      aspetta(async, t.coda.salva(spesa('a', 100), prima: spesa('a', 100)));
      async.subito();
      expect(t.inCoda, isEmpty);
      expect(server.spese.values.single['importo'], 100);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 100);
    });

    prova('se non si sa se il «togli» è arrivato, si mandano tutti e due', (async, server) {
      server.mettiSpesa(spesa('a', 100, modificata: 5));
      final t = Telefono(server)..guarda();
      async.subito();
      server.prossimi.add(Guasto.risposta);
      aspetta(async, t.coda.togli(spesa('a', 100, modificata: 5)));
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 100, modificata: 5)));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 100);
      async.elapse(const Duration(minutes: 1));
      expect(t.inCoda, isEmpty);
      expect(server.spese.values.single['importo'], 100);
    });
  });

  group('i rimborsi seguono la loro spesa, come sul server', () {
    void prepara(ServerFinto server) => server
      ..mettiProgetto('p', 'Bagno')
      ..mettiProgetto('q', 'Garage')
      ..mettiSpesa(spesa('a', 5000, progetto: 'p', data: DateTime(2026, 12, 20), modificata: 5))
      ..mettiSpesa(spesa('r', -2000, progetto: 'p', rimborsoDi: 'a', modificata: 6));

    prova('tolta la spesa vanno via dal mese e dal progetto', (async, server) {
      prepara(server);
      final t = Telefono(server)
        ..guarda()
        ..guarda(dicembre);
      async.subito();
      expect(t.speso('p'), 3000);
      server.guasto = Guasto.spento;
      aspetta(async, t.coda.togli(spesa('a', 5000, progetto: 'p', data: DateTime(2026, 12, 20), modificata: 5)));
      void via() {
        expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
        expect(t.c.read(vistaMeseProvider(dicembre)).requireValue.totale, 0);
        expect(t.speso('p'), 0);
        expect(t.avvio!.progetto('p')!.spese, 0);
      }

      via();
      server
        ..guasto = null
        ..viaggio = const Duration(seconds: 1);
      final viste = <int>{};
      t.c.listen(avvioProvider, (_, a) => viste.add(a.requireValue.progetto('p')!.speso));
      t.risveglio.add(null);
      async.secondi(20);
      via();
      expect(viste.difference({0}), isEmpty);
      expect(server.spese, isEmpty);
    });

    prova('se cambia progetto se li porta dietro', (async, server) {
      prepara(server);
      final t = Telefono(server)
        ..guarda()
        ..guarda(dicembre);
      async.subito();
      server.guasto = Guasto.spento;
      final prima = spesa('a', 5000, progetto: 'p', data: DateTime(2026, 12, 20), modificata: 5);
      aspetta(async, t.coda.salva(prima.con(progetto: () => 'q'), prima: prima));
      expect((t.speso('p'), t.speso('q')), (0, 3000));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.spese.single.progetto, 'q');
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.inPartenza, isEmpty, reason: 'è partita solo la spesa');
      server.guasto = null;
      t.risveglio.add(null);
      async.subito();
      expect((t.speso('p'), t.speso('q')), (0, 3000));
      expect(server.spese['r']!['progetto'], 'q');
      expect(t.c.read(ricordoProvider).mesi[gennaio]!.spese.single.progetto, 'q');
    });

    prova('un rimborso ancora in coda non parte se la sua spesa si toglie', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      server.guasto = Guasto.spento;
      aspetta(async, t.coda.salva(spesa('a', 5000)));
      aspetta(async, t.coda.salva(spesa('r', -2000, rimborsoDi: 'a')));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 3000);
      aspetta(async, t.coda.togli(spesa('a', 5000)));
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
      server.guasto = null;
      server.richieste.clear();
      t.risveglio.add(null);
      async.subito();
      expect(server.richieste.where((r) => !r.startsWith('GET')), ['DELETE /spese/a']);
      expect(t.inCoda, isEmpty);
      expect(server.spese, isEmpty);
    });

    prova('prende il progetto della sua spesa anche se qui se ne è scritto un altro', (async, server) {
      prepara(server);
      final t = Telefono(server)..guarda();
      async.subito();
      aspetta(async, t.coda.salva(spesa('r2', -500, progetto: 'q', rimborsoDi: 'a')));
      async.subito();
      expect((t.speso('p'), t.speso('q')), (2500, 0), reason: 'fa fede la risposta');
    });
  });

  prova('dopo un rifiuto si rileggono i progetti: forse quello scelto non c\'è più', (async, server) {
    server.mettiProgetto('p', 'Bagno');
    final t = Telefono(server)..guarda();
    async.subito();
    server.progetti.clear();
    aspetta(async, t.coda.salva(spesa('a', 100, progetto: 'p')));
    async.subito();
    expect(t.inCoda.single.errore, "Questo progetto non c'è più");
    expect(t.avvio!.progetti, isEmpty);
  });

  group('l\'app si chiude a metà', () {
    prova('prima che parta', (async, server) {
      server.guasto = Guasto.spento;
      final t = Telefono(server)..guarda();
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 4250)));
      t.chiudi();
      server.guasto = null;
      async.elapse(const Duration(hours: 5));
      expect(server.spese, isEmpty);

      final dopo = Telefono(server, deposito: t.deposito)..guarda();
      async.subito();
      expect(server.spese.keys, ['a']);
      expect(dopo.inCoda, isEmpty);
    });

    prova('quando il server l\'ha già ricevuta', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      final t = Telefono(server)..guarda();
      async.subito();
      server.viaggio = const Duration(seconds: 1);
      aspetta(async, t.coda.salva(spesa('a', 4250, progetto: 'p')));
      async.elapse(const Duration(milliseconds: 1500));
      expect(server.spese.keys, ['a']);
      t.chiudi();
      async.secondi(5);
      expect(t.scritte.single.id, 'a', reason: 'la risposta non l\'ha sentita nessuno');

      server.viaggio = Duration.zero;
      final dopo = Telefono(server, deposito: t.deposito)..guarda();
      async.flushMicrotasks();
      final viste = <int>[];
      dopo.c.listen(
        ricordoProvider,
        (_, r) => viste.add(VistaMese.di(r.mesi[gennaio]!, coda: r.coda, oggi: inizio).totale),
      );
      async.subito();
      expect(viste.toSet().difference({4250}), isEmpty);
      expect(dopo.speso('p'), 4250);
      expect(server.cambiamenti, 1);
    });

    prova('il mese ricordato la contiene già anche se si riapre senza rete', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 4250)));
      async.subito();
      t.chiudi();
      server.guasto = Guasto.spento;
      final dopo = Telefono(server, deposito: t.deposito)..guarda();
      async.subito();
      final vista = dopo.c.read(vistaMeseProvider(gennaio)).requireValue;
      expect(vista.totale, 4250);
      expect(vista.vecchia, isTrue);
      expect(vista.inPartenza, isEmpty);
    });
  });

  group('la sessione si chiude', () {
    prova('401: la coda si ferma, non perde niente, e riparte rientrando', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      server.token.clear();
      aspetta(async, t.coda.salva(spesa('a', 4250)));
      async.subito();
      expect(t.c.read(sessioneProvider).value, isNull);
      expect(t.scritte.single.errore, isNull);
      server.richieste.clear();
      async.elapse(const Duration(hours: 1));
      expect(server.richieste, isEmpty, reason: 'nessuno insiste con un accesso chiuso');

      aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
      async.subito();
      expect(server.spese.keys, ['a']);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 4250);
    });

    prova('salvare senza più una sessione lo dice', (async, server) {
      final t = Telefono(server, entrato: false);
      async.subito();
      expect(
        () => aspetta(async, t.coda.salva(spesa('a', 1))),
        throwsA(isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.sessione)),
      );
    });
  });

  group('il deposito', () {
    prova('se non può scrivere lo dice, e la spesa non sembra salvata', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      t.deposito.pieno = true;
      expect(() => aspetta(async, t.coda.salva(spesa('a', 4250))), throwsA(isA<ErroreDeposito>()));
      async.subito();
      expect(t.inCoda, isEmpty);
      expect(server.spese, isEmpty);
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
      t.deposito.pieno = false;
      aspetta(async, t.coda.salva(spesa('a', 4250)));
      async.subito();
      expect(server.spese.keys, ['a']);
    });

    prova('se si riempie mentre una spesa è in viaggio, resta in coda e si conta una volta', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      final t = Telefono(server)..guarda();
      async.subito();
      server.viaggio = const Duration(seconds: 1);
      aspetta(async, t.coda.salva(spesa('a', 4250, progetto: 'p')));
      t.deposito.pieno = true;
      async.secondi(5);
      expect(server.spese.keys, ['a']);
      expect(t.inCoda.single.id, 'a');
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 4250);
      expect(t.speso('p'), 4250);
      t.deposito.pieno = false;
      async.elapse(const Duration(minutes: 1));
      expect(t.inCoda, isEmpty);
      expect(server.cambiamenti, 1);
      expect(t.speso('p'), 4250);
    });

    prova('se non si apre proprio, l\'app mostra lo stesso i dati del server', (async, server) {
      server.mettiSpesa(spesa('x', 700));
      final deposito = DepositoCapriccioso();
      final t = Telefono(server, deposito: deposito, entrato: false);
      deposito.rotto = true;
      async.subito();
      expect(t.c.read(sessioneProvider).value, isNull);
      aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
      t.guarda();
      async.subito();
      expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 700);
      expect(t.avvio!.categorie, isNotEmpty);
      expect(() => aspetta(async, t.coda.salva(spesa('a', 1))), throwsA(isA<ErroreDeposito>()));
    });

    prova('se si apre in ritardo, quello che c\'era ricompare e parte', (async, server) {
      server.guasto = Guasto.spento;
      final prima = Telefono(server)..guarda();
      async.subito();
      aspetta(async, prima.coda.salva(spesa('a', 100)));
      prima.chiudi();
      final t = Telefono(server, deposito: prima.deposito)..guarda();
      async.flushMicrotasks();
      t.deposito.rotto = true;
      t.c.invalidate(archivioProvider); // riparte mentre il deposito non risponde
      async.subito();
      expect(t.inCoda, isEmpty);
      t.deposito.rotto = false;
      t.risveglio.add(null);
      async.subito();
      expect(t.inCoda.single.id, 'a');
      server.guasto = null;
      async.elapse(const Duration(minutes: 1));
      expect(server.spese.keys, ['a']);
    });

    prova('chiede al browser di non buttare i dati, dopo la prima spesa e una volta sola', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      expect(t.deposito.protezioni, 0);
      aspetta(async, t.coda.salva(spesa('a', 1)));
      aspetta(async, t.coda.salva(spesa('b', 1)));
      expect(t.deposito.protezioni, 1);
    });

    prova('quello che si salva prima di aver letto la coda non la copre', (async, server) {
      server.guasto = Guasto.spento;
      final prima = Telefono(server);
      async.subito();
      aspetta(async, prima.coda.salva(spesa('a', 100)));
      aspetta(async, prima.coda.salva(spesa('b', 200)));
      prima.chiudi();

      final lento = prima.deposito..lentezza = const Duration(seconds: 2);
      final dopo = Telefono(server, deposito: lento)..guarda();
      async.secondi(2); // la sessione è letta, la coda non ancora
      expect(dopo.c.read(vistaMeseProvider(gennaio)), isA<AsyncLoading<VistaMese>>());
      var fatto = 0;
      dopo.coda.salva(spesa('c', 300)).then((_) => fatto++);
      dopo.coda.salva(spesa('a', 150)).then((_) => fatto++);
      async.secondi(10);
      expect(fatto, 2);
      expect([for (final o in dopo.inCoda) (o.id, o.dopo!.importo)], [('a', 150), ('b', 200), ('c', 300)]);
      expect([for (final o in dopo.scritte) o.id], ['a', 'b', 'c']);
      server.guasto = null;
      lento.lentezza = Duration.zero;
      dopo.risveglio.add(null);
      async.secondi(10);
      expect(server.richieste.where((r) => r.startsWith('PUT')).toList().reversed.take(3).toList().reversed, [
        'PUT /spese/a',
        'PUT /spese/b',
        'PUT /spese/c',
      ]);
      expect(server.spese['a']!['importo'], 150);
    });
  });

  group('due schede aperte', () {
    prova('non si coprono la coda e non mandano niente due volte per sbaglio', (async, server) {
      server.guasto = Guasto.spento;
      final a = Telefono(server)..guarda();
      final b = Telefono(server, deposito: a.deposito)..guarda();
      async.subito();
      aspetta(async, a.coda.salva(spesa('a', 100)));
      aspetta(async, b.coda.salva(spesa('b', 200)));
      expect([for (final o in a.scritte) o.id], ['a', 'b']);
      server.guasto = null;
      a.risveglio.add(null);
      b.risveglio.add(null);
      async.secondi(1);
      expect(server.spese.keys, unorderedEquals(['a', 'b']));
      expect(server.cambiamenti, 2);
      for (final t in [a, b]) {
        expect(t.inCoda, isEmpty);
        expect(t.scritte, isEmpty);
        expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 300);
      }
    });

    prova('una spesa mandata e poi tolta da una non rinasce per colpa dell\'altra', (async, server) {
      server.guasto = Guasto.spento;
      final a = Telefono(server)..guarda();
      async.subito();
      aspetta(async, a.coda.salva(spesa('x', 100)));
      final b = Telefono(server, deposito: a.deposito)..guarda();
      async.subito();
      expect(b.inCoda.single.id, 'x');
      server.guasto = null;
      a.risveglio.add(null);
      async.subito();
      aspetta(async, a.coda.togli(spesa('x', 100)));
      async.subito();
      expect(server.spese, isEmpty);
      b.risveglio.add(null);
      async.elapse(const Duration(minutes: 10));
      expect(server.spese, isEmpty);
      expect(b.inCoda, isEmpty);
      expect(b.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
    });

    prova('corretta in una mentre l\'altra la manda, arriva la correzione', (async, server) {
      server.viaggio = const Duration(seconds: 1);
      server.guasto = Guasto.spento;
      final a = Telefono(server)..guarda();
      final b = Telefono(server, deposito: a.deposito)..guarda();
      async.subito();
      aspetta(async, a.coda.salva(spesa('x', 100)));
      server.guasto = null;
      a.risveglio.add(null);
      async.elapse(const Duration(milliseconds: 500));
      aspetta(async, b.coda.salva(spesa('x', 900, modificata: 5000)));
      async.elapse(const Duration(minutes: 1));
      expect(server.spese['x']!['importo'], 900);
      expect(a.scritte, isEmpty);
      a.risveglio.add(null);
      async.secondi(10);
      expect(a.inCoda, isEmpty);
      expect(a.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 900);
    });
  });
}
