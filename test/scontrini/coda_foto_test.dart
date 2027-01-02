// La coda delle foto: le stesse promesse delle spese scritte (C1–C6), e in più i pezzi uno alla volta (C7).
import 'dart:convert';

import 'package:carta/scontrini/coda_foto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'foto_attrezzi.dart';

Iterable<String> scritture(ServerFinto server) => server.richieste.where((r) => !r.startsWith('GET'));

void main() {
  prova('C7: prima si presenta lo scontrino, poi i pezzi, uno alla volta e in ordine', (async, server) {
    final s = conScontrini(server), t = Telefono(server)..guardaTutto();
    async.subito();
    server.viaggio = const Duration(milliseconds: 300);
    aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due'), foto('tre')], progetto: null));
    expect(t.fotoInCoda.single.pezzi, 3);
    async.elapse(const Duration(milliseconds: 1000));
    expect(scritture(server), ['PUT /scontrini/a', 'PUT /scontrini/a/pezzi/1'], reason: 'il secondo aspetta il primo');
    expect(t.fotoInCoda.single.inViaggio, isTrue);
    async.secondi(5);
    expect(scritture(server), [
      'PUT /scontrini/a',
      for (final n in [1, 2, 3]) 'PUT /scontrini/a/pezzi/$n',
    ]);
    expect([for (final b in s.pezzi['a']!.values) contenuto(b)], ['uno', 'due', 'tre']);
    expect(s.arrivi.values, everyElement(1));
    expect(t.fotoInCoda, isEmpty);
    expect(t.chiaviDelleFoto, isEmpty, reason: 'sul telefono non resta niente');
  });

  prova('arrivata, «Ti aspettano» si rilegge da solo', (async, server) {
    conScontrini(server);
    final t = Telefono(server)..guardaTutto();
    async.subito();
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.attese, isEmpty);
    aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
    async.subito();
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.attese.single.id, 'a');
  });

  prova('aggiungere torna appena è al sicuro sul telefono, senza aspettare il server', (async, server) {
    conScontrini(server);
    final t = Telefono(server)..guardaTutto();
    async.subito();
    server.guasto = Guasto.muto;
    var salvata = false;
    t.codaFoto.aggiungi('a', [foto('uno'), foto('due')], progetto: 'p').then((_) => salvata = true);
    async.flushMicrotasks();
    expect(salvata, isTrue);
    expect(t.chiaviDelleFoto, hasLength(3), reason: 'una voce per lo scontrino e una per pezzo');
    expect(t.fotoInCoda.single.progetto, 'p');
  });

  prova('C2: senza rete aspetta, e riprova da sola da 10 secondi a 5 minuti', (async, server) {
    final s = conScontrini(server);
    server.guasto = Guasto.spento;
    final t = Telefono(server);
    t.c.listen(codaFotoProvider, (_, _) {});
    async.subito();
    server.momenti.clear();
    aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
    async.elapse(const Duration(minutes: 20));
    final da = server.momenti.first;
    expect([for (final m in server.momenti) m - da], [0, 10, 30, 70, 150, 310, 610, 910]);
    expect(t.fotoInCoda.single.errore, isNull);
    expect(t.fotoInCoda.single.inViaggio, isFalse);

    server.guasto = null;
    t.risveglio.add(null);
    async.subito();
    expect(contenuto(s.pezzi['a']![1]), 'uno');
    expect(t.fotoInCoda, isEmpty);
  });

  prova('C7: se la rete cade a metà si riprende dal pezzo che manca', (async, server) {
    final s = conScontrini(server), t = Telefono(server)..guardaTutto();
    async.subito();
    server.prossimi.addAll([null, null, Guasto.spento]); // presentato, primo pezzo, e poi più niente
    server.guastoScritture = null;
    aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due'), foto('tre')]));
    async.subito();
    expect(t.fotoInCoda.single.arrivati, {1});
    async.secondi(15);
    expect(scritture(server), [
      'PUT /scontrini/a',
      'PUT /scontrini/a/pezzi/1',
      'PUT /scontrini/a/pezzi/2',
      'PUT /scontrini/a/pezzi/2',
      'PUT /scontrini/a/pezzi/3',
    ]);
    expect([for (final b in s.pezzi['a']!.values) contenuto(b)], ['uno', 'due', 'tre']);
    expect(t.fotoInCoda, isEmpty);
  });

  group('C3: la risposta si perde', () {
    for (final guasto in [Guasto.risposta, Guasto.mutoMaArrivata, Guasto.tardi]) {
      for (final quale in [0, 1, 2]) {
        final che = ['presentandolo', 'al primo pezzo', "all'ultimo pezzo"][quale];
        prova('$guasto $che: si rimanda uguale, e sul server ce n\'è uno solo', (async, server) {
          final s = conScontrini(server), t = Telefono(server)..guardaTutto();
          async.subito();
          server.prossimi.addAll([for (var i = 0; i < quale; i++) null, guasto]);
          aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due')]));
          async.elapse(const Duration(minutes: 5));
          expect(t.fotoInCoda, isEmpty);
          expect(s.scontrini.keys, ['a']);
          expect([for (final b in s.pezzi['a']!.values) contenuto(b)], ['uno', 'due']);
          expect(t.chiaviDelleFoto, isEmpty);
        });
      }
    }
  });

  group('C4: il server la rifiuta', () {
    prova('resta con la sua frase, le altre vanno avanti, e da sola non riparte', (async, server) {
      final s = conScontrini(server)..rifiuta['a/1'] = 'Questa foto non si apre';
      final t = Telefono(server)..guardaTutto();
      async.subito();
      server.guasto = Guasto.spento;
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
      aspetta(async, t.codaFoto.aggiungi('b', [foto('altra')]));
      server.guasto = null;
      t.risveglio.add(null);
      async.subito();
      expect(contenuto(s.pezzi['b']![1]), 'altra');
      expect(t.fotoInCoda.single.id, 'a');
      expect(t.fotoInCoda.single.errore, 'Questa foto non si apre');
      server.richieste.clear();
      async.elapse(const Duration(hours: 1));
      expect(scritture(server), isEmpty);
      expect(t.chiaviDelleFoto, hasLength(2), reason: 'la foto è ancora qui');

      // riaperta l'app è ancora lì, e «Riprova» la fa ripartire
      t.chiudi();
      final dopo = Telefono(server, deposito: t.deposito)..guardaTutto();
      async.subito();
      expect(dopo.fotoInCoda.single.errore, 'Questa foto non si apre');
      s.rifiuta.clear();
      aspetta(async, dopo.codaFoto.riprova('a'));
      async.subito();
      expect(dopo.fotoInCoda, isEmpty);
      expect(contenuto(s.pezzi['a']![1]), 'uno');
    });

    prova('un progetto eliminato mentre aspettava non la ferma', (async, server) {
      server.mettiProgetto('p', 'Bagno');
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.progetti.clear();
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')], progetto: 'p'));
      async.subito();
      expect(t.fotoInCoda, isEmpty);
      expect(s.scontrini['a']!['progetto'], isNull);
    });

    prova('una che manda in tilt il server non ferma le altre', (async, server) {
      final s = conScontrini(server);
      final veri = server.parti.single;
      server.parti[0] = (r, dove) => dove == '/scontrini/a/pezzi/1' ? http.Response('<html>', 500) : veri(r, dove);
      final t = Telefono(server)..guardaTutto();
      async.subito();
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
      aspetta(async, t.codaFoto.aggiungi('b', [foto('altra')]));
      async.secondi(1);
      expect(contenuto(s.pezzi['b']![1]), 'altra');
      expect(t.fotoInCoda.single.id, 'a');
      expect(t.fotoInCoda.single.errore, isNull, reason: 'un guasto passa: ci riprova da sola');
    });
  });

  group('C6: l\'app si chiude, o ce ne sono due', () {
    prova('chiusa a metà riparte dal pezzo che manca', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.viaggio = const Duration(seconds: 1);
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due'), foto('tre')], progetto: null));
      async.elapse(const Duration(milliseconds: 5500)); // due pezzi arrivati, il secondo senza che qui si sappia
      expect(s.pezzi['a'], hasLength(2));
      t.chiudi();
      async.secondi(5);
      server
        ..viaggio = Duration.zero
        ..richieste.clear();
      final dopo = Telefono(server, deposito: t.deposito)..guardaTutto();
      async.subito();
      expect(scritture(server), ['PUT /scontrini/a', 'PUT /scontrini/a/pezzi/2', 'PUT /scontrini/a/pezzi/3']);
      expect([for (final b in s.pezzi['a']!.values) contenuto(b)], ['uno', 'due', 'tre']);
      expect(dopo.fotoInCoda, isEmpty);
    });

    prova('se mancava solo di saperlo non si rimanda nessun pezzo', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.prossimi.addAll([null, Guasto.risposta]);
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
      async.subito();
      t.chiudi();
      expect(t.chiaviDelleFoto, isNotEmpty);
      server.richieste.clear();
      final dopo = Telefono(server, deposito: t.deposito)..guardaTutto();
      async.subito();
      expect(scritture(server), ['PUT /scontrini/a']);
      expect(dopo.fotoInCoda, isEmpty);
      expect(s.arrivi['a/1'], 1);
    });

    prova('due schede non se ne perdono e non ne raddoppiano', (async, server) {
      final s = conScontrini(server);
      server.guasto = Guasto.spento;
      final a = Telefono(server)..guardaTutto();
      final b = Telefono(server, deposito: a.deposito)..guardaTutto();
      async.subito();
      aspetta(async, a.codaFoto.aggiungi('x', [foto('x1'), foto('x2')]));
      aspetta(async, b.codaFoto.aggiungi('y', [foto('y1')]));
      server
        ..guasto = null
        ..viaggio = const Duration(milliseconds: 200);
      a.risveglio.add(null);
      b.risveglio.add(null);
      async.elapse(const Duration(minutes: 1));
      expect(s.scontrini.keys, unorderedEquals(['x', 'y']));
      expect(s.pezzi['x'], hasLength(2));
      for (final t in [a, b]) {
        expect(t.fotoInCoda, isEmpty);
        expect(t.chiaviDelleFoto, isEmpty);
      }
    });
  });

  group('A5 e A6: la sessione', () {
    prova('si chiude: la coda si ferma, non perde niente, e riparte rientrando', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.token.clear();
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
      async.subito();
      expect(t.c.read(sessioneProvider).value, isNull);
      server.richieste.clear();
      async.elapse(const Duration(hours: 1));
      expect(server.richieste, isEmpty);
      aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
      async.subito();
      expect(contenuto(s.pezzi['a']![1]), 'uno');
      expect(t.fotoInCoda, isEmpty);
    });

    prova('uscendo resta sul telefono, un altro account non la vede, e parte quando rientra il suo', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      server.ammessi = {email, altraEmail};
      async.subito();
      server.guastoScritture = Guasto.spento;
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due')]));
      async.subito();
      aspetta(async, t.c.read(sessioneProvider.notifier).esci());
      async.subito();
      expect(t.chiaviDelleFoto, hasLength(3));
      expect(t.fotoInCoda, isEmpty);

      server.guastoScritture = null;
      aspetta(async, t.c.read(sessioneProvider.notifier).entra(altraEmail, 'giusta'));
      async.secondi(30);
      expect(t.fotoInCoda, isEmpty);
      expect(s.scontrini, isEmpty);

      aspetta(async, t.c.read(sessioneProvider.notifier).esci());
      aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
      async.secondi(30);
      expect(s.pezzi['a'], hasLength(2));
      expect(t.chiaviDelleFoto, isEmpty);
    });

    prova('senza più una sessione lo dice', (async, server) {
      final t = Telefono(server, entrato: false);
      async.subito();
      expect(
        () => aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')])),
        throwsA(isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.sessione)),
      );
    });
  });

  group('il telefono', () {
    prova('se non può scrivere lo dice, e non resta scritto niente a metà', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      t.deposito.pieno = true;
      expect(() => aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')])), throwsA(isA<ErroreDeposito>()));
      async.subito();
      expect(t.fotoInCoda, isEmpty);
      expect(t.chiaviDelleFoto, isEmpty);
      expect(s.scontrini, isEmpty);
      t.deposito.pieno = false;
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')])); // con lo stesso id: è sempre quello
      async.subito();
      expect(s.scontrini.keys, ['a']);
    });

    prova('se si riempie mentre un pezzo è in viaggio non si perde e non raddoppia', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.viaggio = const Duration(seconds: 1);
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due')]));
      async.secondi(3);
      t.deposito.pieno = true;
      async.elapse(const Duration(minutes: 1));
      expect(t.fotoInCoda.single.id, 'a');
      t.deposito.pieno = false;
      async.elapse(const Duration(minutes: 2));
      expect(t.fotoInCoda, isEmpty);
      expect([for (final b in s.pezzi['a']!.values) contenuto(b)], ['uno', 'due']);
    });

    for (final (che, rovina) in [
      ('sparita', (Map<String, String> voci, String chiave) => voci.remove(chiave)),
      ('rovinata', (Map<String, String> voci, String chiave) => voci[chiave] = 'non è una foto'),
    ]) {
      prova('se una foto è $che lo dice, e le altre vanno avanti', (async, server) {
        final s = conScontrini(server);
        server.guasto = Guasto.spento;
        final t = Telefono(server)..guardaTutto();
        async.subito();
        aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
        aspetta(async, t.codaFoto.aggiungi('b', [foto('due')]));
        rovina(t.deposito.voci, t.chiaviDelleFoto.firstWhere((k) => k.contains('/pezzo/a/')));
        server.guasto = null;
        t.risveglio.add(null);
        async.subito();
        expect(t.fotoInCoda.single.id, 'a');
        expect(t.fotoInCoda.single.errore, contains('non è più su questo telefono'));
        expect(contenuto(s.pezzi['b']![1]), 'due');
      });
    }

    prova('chiede al browser di non buttare i dati, una volta sola', (async, server) {
      conScontrini(server);
      final t = Telefono(server)..guardaTutto();
      async.subito();
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
      aspetta(async, t.codaFoto.aggiungi('b', [foto('due')]));
      expect(t.deposito.protezioni, 1);
    });

    test('le foto stanno fuori da quello che le spese leggono a ogni apertura, e che si toglie uscendo', () {
      for (final chi in ['a@b.it', 'foto@casa.it', 'prova@esempio.it/foto']) {
        final sue = Chiavi(chi), foto = ChiaviFoto(chi);
        expect(foto.testa('x').startsWith(sue.tutte), isFalse);
        expect(foto.pezzo('x', 1).startsWith(sue.tutte), isFalse);
        expect(foto.testa('x').startsWith(foto.teste), isTrue);
        expect(foto.pezzo('x', 1).startsWith(foto.teste), isFalse, reason: 'le teste si leggono senza i pezzi');
        expect(foto.pezzo('x', 1), isNot(startsWith(ChiaviFoto('$chi.x').teste)));
      }
    });
  });

  group('buttarla via', () {
    prova('mai partita: sparisce e il server non ne sa niente', (async, server) {
      conScontrini(server);
      final t = Telefono(server)..guardaTutto();
      async.subito();
      t.deposito.lentezza = const Duration(milliseconds: 50);
      final messa = t.codaFoto.aggiungi('a', [foto('uno')]);
      final tolta = messa.then((_) => t.codaFoto.scarta('a'));
      aspetta(async, tolta);
      t.deposito.lentezza = Duration.zero;
      async.secondi(30);
      expect(t.fotoInCoda, isEmpty);
      expect(t.chiaviDelleFoto, isEmpty);
      expect(server.richieste.where((r) => r.contains('pezzi')), isEmpty);
    });

    prova('partita a metà: si dice anche al server, appena risponde', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.prossimi.addAll([null, null, Guasto.spento]);
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due')]));
      async.subito();
      server.guasto = Guasto.spento;
      aspetta(async, t.codaFoto.scarta('a'));
      expect(t.chiaviDelleFoto, hasLength(1), reason: 'le foto non servono più, resta da dirlo');
      expect(t.fotoInCoda.single.tolto, isTrue);
      server.guasto = null;
      async.elapse(const Duration(minutes: 1));
      expect(t.fotoInCoda, isEmpty);
      expect(s.scontrini['a']!['stato'], 'scartato');
    });

    prova('buttata mentre un pezzo è in viaggio', (async, server) {
      final s = conScontrini(server), t = Telefono(server)..guardaTutto();
      async.subito();
      server.viaggio = const Duration(seconds: 1);
      aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due')]));
      async.elapse(const Duration(milliseconds: 3500));
      aspetta(async, t.codaFoto.scarta('a'));
      async.secondi(20);
      expect(server.richieste.where((r) => r == 'PUT /scontrini/a/pezzi/2'), isEmpty);
      expect(s.scontrini['a']!['stato'], 'scartato');
      expect(t.fotoInCoda, isEmpty);
      expect(t.chiaviDelleFoto, isEmpty);
    });
  });

  prova('se il server non vuole scartarla lo dice, e si può riprovare o lasciar perdere', (async, server) {
    final s = conScontrini(server), t = Telefono(server)..guardaTutto();
    async.subito();
    server.prossimi.addAll([null, null, Guasto.spento]);
    aspetta(async, t.codaFoto.aggiungi('a', [foto('uno'), foto('due')]));
    async.subito();
    s.rifiuta['a'] = 'Questo no';
    aspetta(async, t.codaFoto.scarta('a'));
    async.subito();
    expect((t.fotoInCoda.single.tolto, t.fotoInCoda.single.errore), (true, 'Questo no'));
    aspetta(async, t.codaFoto.riprova('a'));
    async.subito();
    expect(t.fotoInCoda.single.errore, 'Questo no');
    aspetta(async, t.codaFoto.scarta('a'));
    async.subito();
    expect(t.fotoInCoda, isEmpty);
    expect(t.chiaviDelleFoto, isEmpty);
  });

  prova('R9: la foto rifatta scarta quella illeggibile solo quando è al sicuro', (async, server) {
    final s = conScontrini(server);
    s.scontrini['vecchio'] = tecnomat('vecchio', {'stato': 'illeggibile'});
    final t = Telefono(server)..guardaTutto();
    async.subito();
    server.prossimi.addAll([null, Guasto.rotto]);
    aspetta(async, t.codaFoto.aggiungi('nuovo', [foto('uno')], alPostoDi: 'vecchio'));
    async.subito();
    expect(s.scontrini['vecchio']!['stato'], 'illeggibile', reason: 'la nuova non è ancora arrivata');
    async.secondi(15);
    expect(contenuto(s.pezzi['nuovo']![1]), 'uno');
    expect(s.scontrini['vecchio']!['stato'], 'scartato');
    expect(t.fotoInCoda, isEmpty);
  });

  prova('una foto lenta non fa aspettare le spese scritte', (async, server) {
    final s = conScontrini(server), t = Telefono(server)..guardaTutto();
    async.subito();
    final veri = server.parti.single;
    server.parti[0] = (r, dove) => dove.contains('/pezzi/') ? null : veri(r, dove);
    server.guastoScritture = null;
    server.prossimi.addAll([null, Guasto.muto]); // il pezzo resta in viaggio novanta secondi
    aspetta(async, t.codaFoto.aggiungi('a', [foto('uno')]));
    async.subito();
    expect(t.fotoInCoda.single.inViaggio, isTrue);
    aspetta(async, t.coda.salva(spesa('bar', 320)));
    async.subito();
    expect(server.spese.keys, ['bar'], reason: 'la spesa è già arrivata, la foto no');
    expect(t.inCoda, isEmpty);
    expect(t.fotoInCoda.single.id, 'a');
    server.parti[0] = veri;
    async.elapse(const Duration(minutes: 3));
    expect(contenuto(s.pezzi['a']![1]), 'uno');
    expect(t.fotoInCoda, isEmpty);
  });

  test('quello che si scrive sul telefono torna uguale', () {
    const f = FotoInCoda(
      n: 7,
      id: 'a',
      tipi: ['image/jpeg', 'application/pdf'],
      progetto: 'p',
      modificato: 1800000000000,
      alPostoDi: 'x',
      originale: 'y',
      arrivati: {2, 1},
      partito: true,
      errore: 'No',
      inViaggio: true,
    );
    final letta = FotoInCoda.daJson(jsonDecode(jsonEncode(f)) as Map<String, dynamic>);
    expect(jsonEncode(letta), jsonEncode(f));
    expect((letta.manca, letta.inViaggio, letta.con(arrivati: {2}).originale), (null, false, 'y'));
    expect(f.con(arrivati: {2}).manca, 1);
  });
}
