import 'package:flutter_test/flutter_test.dart';
import 'package:carta/mese/attesa.dart';
import 'package:carta/scontrini/scontrino.dart';

import 'banco.dart';

final tutte = [for (final c in categorie) Categoria.daJson(c)];

MeseLetto mese(List<Spesa> spese, {List<SpesaPrima> prima = const [], AnnoMese quale = gennaio}) =>
    MeseLetto(mese: quale, spese: spese, prima: prima, letto: inizio);

SpesaPrima prima(int giorno, int importo) =>
    (id: 'p$giorno', data: DateTime(2026, 12, giorno), importo: importo, ambito: Ambito.casa);

VistaMese vista(MeseLetto letto, {List<Operazione> coda = const [], DateTime? oggi}) =>
    VistaMese.di(letto, coda: coda, categorie: tutte, oggi: oggi ?? DateTime(2027, 1, 16));

List<(String, int, int)> fette(Map<String, int> importi) => [
  for (final f in fetteDi([
    for (final MapEntry(:key, :value) in importi.entries) spesa(key, value, categoria: key.split(' ').first),
  ], tutte))
    (f.nome, f.importo, f.colore),
];

void main() {
  group('T7, un mese da guardare per categoria', () {
    const categorie = [
      Categoria(id: 'casa', nome: 'Casa e lavori', colore: 1),
      Categoria(id: 'alimentari', nome: 'Alimentari', colore: 2),
      Categoria(id: 'trasporti', nome: 'Trasporti', colore: 5),
      Categoria(id: 'salute', nome: 'Salute', colore: 7),
      Categoria(id: 'fuori', nome: 'Fuori casa', colore: 6),
      Categoria(id: 'altro', nome: 'Altro'),
    ];
    Spesa una(String categoria, int importo, {Ambito ambito = Ambito.casa, int giorno = 10}) => Spesa(
      id: '$categoria $importo',
      importo: importo,
      data: DateTime(2027, 1, giorno),
      descrizione: 'x',
      categoria: categoria,
      ambito: ambito,
      modificata: 1,
    );

    test('tutte, le tre più grandi a colori, «Altro» in fondo anche se è la più grande', () {
      final tutte = fetteDi(
        [
          una('altro', 9000),
          una('casa', 500),
          una('alimentari', 400),
          una('salute', 30),
          una('trasporti', 200),
          una('fuori', 20),
          una('tolta', 1), // una categoria che non c'è più
        ],
        categorie,
        tutte: true,
      );
      expect(
        [for (final f in tutte) (f.categoria, f.importo, f.colore)],
        [
          ('casa', 500, 1),
          ('alimentari', 400, 2),
          ('trasporti', 200, 5),
          ('salute', 30, 0),
          ('fuori', 20, 0),
          ('altro', 9001, 0),
        ],
      );
      expect(categoriaNota(una('tolta', 1), categorie), 'altro');
      expect(fetteDi([una('altro', 9)], categorie, tutte: true).single.categoria, 'altro');
    });

    test('di casa, o personali: totale e confronto sono i loro', () {
      final v = VistaMese.di(
        MeseLetto(
          mese: const AnnoMese(2027, 1),
          spese: [
            una('casa', 1000),
            una('fuori', 300, ambito: Ambito.personale),
            una('fuori', 50, ambito: Ambito.personale, giorno: 20),
          ],
          prima: [
            (id: 'a', data: DateTime(2026, 12, 5), importo: 700, ambito: Ambito.casa),
            (id: 'b', data: DateTime(2026, 12, 9), importo: 100, ambito: Ambito.personale),
            (id: 'c', data: DateTime(2026, 12, 30), importo: 9999, ambito: Ambito.personale),
          ],
        ),
        categorie: categorie,
        oggi: DateTime(2027, 1, 16),
      );
      final oggi = DateTime(2027, 1, 16),
          casa = v.soloDi(Ambito.casa, oggi: oggi),
          mie = v.soloDi(Ambito.personale, oggi: oggi);
      expect((casa.totale, casa.confronto, casa.spese.length), (1000, 300, 1));
      expect((mie.totale, mie.confronto, mie.spese.length), (350, 200, 2)); // fino al 16: 300 contro 100
      expect(v.soloDi(null, oggi: oggi), same(v));
      expect((v.totale, v.confronto), (1350, 500));
    });
  });

  group('le fette', () {
    test('le tre più grandi, e il resto in «Altro»', () {
      expect(fette({'alimentari': 100, 'casa': 500, 'fuori': 30, 'salute': 40, 'trasporti': 200}), [
        ('Casa e lavori', 500, 1),
        ('Trasporti', 200, 5),
        ('Alimentari', 100, 2),
        ('Altro', 70, 0),
      ]);
    });

    test('un resto di una sola categoria tiene il suo nome e il suo colore', () {
      expect(fette({'alimentari': 100, 'casa': 500, 'trasporti': 200, 'salute': 40}).last, ('Salute', 40, 7));
    });

    test('la categoria «altro» sta sempre in «Altro», anche quando è la più grande', () {
      expect(fette({'altro': 900, 'casa': 500, 'fuori': 30}), [
        ('Casa e lavori', 500, 1),
        ('Fuori casa', 30, 6),
        ('Altro', 900, 0),
      ]);
      expect(fette({'altro': 9, 'alimentari': 100, 'casa': 500, 'trasporti': 200, 'salute': 40}).last, (
        'Altro',
        49,
        0,
      ));
      expect(fette({'altro': 9}), [('Altro', 9, 0)]);
    });

    test('una categoria che i rimborsi hanno azzerato non è una fetta, e una sconosciuta va in «Altro»', () {
      expect(fette({'casa a': 100, 'casa b': -100, 'fuori': 5, 'inventata': 7}), [
        ('Fuori casa', 5, 6),
        ('Altro', 7, 0),
      ]);
      expect(fette({'casa a': 100, 'casa b': -300}), isEmpty);
      expect(fette({}), isEmpty);
    });

    test('a pari importo restano nell\'ordine delle categorie', () {
      expect(
        [
          for (final (nome, _, _) in fette({'salute': 5, 'casa': 5, 'alimentari': 5})) nome,
        ],
        ['Alimentari', 'Casa e lavori', 'Salute'],
      );
    });
  });

  group('il confronto con il mese prima', () {
    final questo = [spesa('a', 1000, data: DateTime(2027, 1, 10)), spesa('b', 500, data: DateTime(2027, 1, 16))];

    test('nel mese in corso si ferma allo stesso giorno', () {
      final v = vista(mese(questo, prima: [prima(3, 700), prima(16, 100), prima(17, 5000)]));
      expect((v.totale, v.confronto, v.stessoGiorno), (1500, 700, true));
    });

    test('un mese passato si confronta tutto', () {
      final v = vista(mese(questo, prima: [prima(3, 700), prima(17, 5000)]), oggi: DateTime(2027, 2, 3));
      expect((v.confronto, v.stessoGiorno), (1500 - 5700, false));
    });

    test('se il mese prima è più corto vale tutto', () {
      final marzo = MeseLetto(
        mese: const AnnoMese(2027, 3),
        spese: [spesa('a', 1000, data: DateTime(2027, 3, 1))],
        prima: [(id: 'x', data: DateTime(2027, 2, 28), importo: 400, ambito: Ambito.casa)],
      );
      expect(vista(marzo, oggi: DateTime(2027, 3, 31)).confronto, 600);
    });

    test('senza spese il mese prima non c\'è confronto; con spese solo più avanti sì', () {
      expect(vista(mese(questo)).confronto, isNull);
      expect(vista(mese(questo, prima: [prima(20, 700)])).confronto, 1500);
      expect(vista(mese([], prima: [prima(3, 700)])).confronto, -700);
    });

    test('una spesa segnata per domani è nel totale, ma non in un confronto fermo a oggi', () {
      final v = vista(mese([...questo, spesa('c', 9000, data: DateTime(2027, 1, 30))], prima: [prima(3, 700)]));
      expect((v.totale, v.confronto), (10500, 800));
    });
  });

  group('la coda sopra il mese', () {
    final a = spesa('a', 100, data: DateTime(2027, 1, 10), modificata: 5);
    final b = spesa('b', 200, data: DateTime(2027, 1, 10), modificata: 6);
    final c = spesa('c', 300, data: DateTime(2027, 1, 8), modificata: 7);
    final letto = mese([a, b, c], prima: [prima(5, 50)]);
    List<String> ordine(MeseLetto m) => [for (final s in m.spese) s.id];

    test('una nuova va in cima al suo giorno', () {
      final nuova = spesa('n', 7, data: DateTime(2027, 1, 10));
      expect(ordine(letto.con(Operazione(n: 1, dopo: nuova))), ['n', 'a', 'b', 'c']);
      expect(ordine(letto.con(Operazione(n: 1, dopo: nuova.con(data: DateTime(2027, 1, 9))))), ['a', 'b', 'n', 'c']);
      expect(ordine(letto.con(Operazione(n: 1, dopo: nuova.con(data: DateTime(2027, 1, 2))))).last, 'n');
    });

    test('una corretta resta dov\'è, e si sposta solo se cambia giorno', () {
      final corretta = b.con(importo: 999, modificata: 9);
      final dopo = letto.con(Operazione(n: 1, prima: b, dopo: corretta));
      expect((ordine(dopo).join(), dopo.spese[1].importo), ('abc', 999));
      final spostata = letto.con(
        Operazione(
          n: 1,
          prima: b,
          dopo: corretta.con(data: DateTime(2027, 1, 8)),
        ),
      );
      expect(ordine(spostata), ['a', 'b', 'c']);
      final altrove = Operazione(
        n: 1,
        prima: b,
        dopo: corretta.con(data: DateTime(2026, 12, 8)),
      );
      expect(ordine(letto.con(altrove)), ['a', 'c']);
      expect(letto.con(altrove).prima.map((p) => p.importo), [50, 999], reason: 'adesso è del mese prima');
    });

    test('applicarla due volte è come una', () {
      for (final o in [
        Operazione(n: 1, dopo: spesa('n', 7)),
        Operazione(n: 1, prima: a),
        Operazione(
          n: 1,
          prima: a,
          dopo: a.con(data: DateTime(2026, 12, 8), modificata: 9),
        ),
      ]) {
        final una = letto.con(o), due = una.con(o);
        expect(ordine(due), ordine(una));
        expect(due.prima, una.prima);
      }
    });

    test('se altrove è stata corretta dopo, resta quella', () {
      final vecchia = Operazione(n: 1, prima: a, dopo: a.con(importo: 1, modificata: 4));
      expect(letto.con(vecchia).spese.first.importo, 100);
    });

    test('dice quali sono ancora solo sul telefono', () {
      final v = vista(
        letto,
        coda: [
          Operazione(n: 1, dopo: spesa('n', 7)),
          Operazione(n: 2, prima: a),
          Operazione(n: 3, dopo: spesa('febbraio', 7, data: DateTime(2027, 2, 1))),
          Operazione(n: 4, prima: b, dopo: b.con(importo: 201, modificata: 9), errore: 'No'),
        ],
      );
      expect(v.inPartenza, {'n', 'b'});
      expect(v.totale, 7 + 201 + 300);
    });
  });

  test('quello che si ricorda sul telefono torna uguale', () {
    final letto = MeseLetto(
      mese: gennaio,
      spese: [spesa('a', -100, rimborsoDi: 'x', nota: 'è «così»')],
      prima: [prima(5, 50)],
      attese: const [Attesa(tipo: TipoAttesa.scadenza, id: 'l', titolo: 'Luce')],
      letto: inizio,
    );
    final riletto = MeseLetto.daJson(jsonGiro(letto));
    expect(jsonGiro(riletto), jsonGiro(letto));
    expect((riletto.letto, riletto.prima.single), (inizio, prima(5, 50)));
  });

  test('di «Ti aspettano» si legge a che punto è uno scontrino, e quello che non si conosce si salta', () {
    final letto = MeseLetto.daJson({
      'mese': '2027-01',
      'spese': <Object>[],
      'prima': <Object>[],
      'attese': [
        {'tipo': 'scontrino', 'id': 's', 'titolo': 'Tecnomat', 'importo': null, 'data': null, 'stato': 'illeggibile'},
        {'tipo': 'garanzia', 'id': 'g', 'titolo': 'Frigorifero', 'scade': '2029-01-16'},
        {
          'tipo': 'scontrino',
          'id': 't',
          'titolo': 'Conad',
          'importo': 10,
          'data': '2027-01-16',
          'stato': 'nuovo di zecca',
        },
      ],
    });
    expect([for (final a in letto.attese) (a.id, a.stato)], [('s', StatoScontrino.illeggibile), ('t', null)]);
    expect(MeseLetto.daJson(jsonGiro(letto)).attese.first.stato, StatoScontrino.illeggibile);
  });

  group('la vista', () {
    AsyncValue<VistaMese> v(Telefono t, [AnnoMese m = gennaio]) => t.c.read(vistaMeseProvider(m));

    prova('subito il mese ricordato, poi quello del server', (async, server) {
      server.mettiSpesa(spesa('a', 100));
      final t = Telefono(server)..guarda();
      expect(v(t), isA<AsyncLoading<VistaMese>>());
      async.subito();
      expect((v(t).requireValue.totale, v(t).requireValue.aggiornata), (100, inizio));
      t.chiudi();

      async.elapse(const Duration(hours: 3));
      server.mettiSpesa(spesa('b', 50)); // scritta da un altro posto
      server.viaggio = const Duration(seconds: 2);
      final dopo = Telefono(server, deposito: t.deposito)..guarda();
      async.subito();
      expect((v(dopo).requireValue.totale, v(dopo).requireValue.vecchia), (100, false));
      expect(v(dopo).requireValue.aggiornata, inizio);
      async.secondi(5);
      expect(v(dopo).requireValue.totale, 150);
      expect(v(dopo).requireValue.aggiornata!.isAfter(inizio), isTrue);
    });

    prova('senza rete mostra gli ultimi visti e lo dice; un mese mai visto è un errore, e da solo si riprende', (
      async,
      server,
    ) {
      server.mettiSpesa(spesa('a', 100));
      final t = Telefono(server)..guarda();
      async.subito();
      server.guasto = Guasto.spento;
      aspetta(async, t.c.read(aggiornaProvider)(gennaio));
      expect((v(t).requireValue.totale, v(t).requireValue.vecchia), (100, true));

      t.guarda(dicembre);
      async.subito();
      expect(v(t, dicembre).error, isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.assente));

      server.guasto = null;
      async.elapse(const Duration(minutes: 6)); // nessuno tocca niente
      expect(v(t).requireValue.vecchia, isFalse);
      expect(v(t, dicembre).requireValue.totale, 0);
    });

    prova('«Riprova» fa vedere che sta provando', (async, server) {
      server.guasto = Guasto.spento;
      final t = Telefono(server)..guarda();
      async.subito();
      expect(v(t).hasError, isTrue);
      server.guasto = Guasto.muto;
      t.c.read(aggiornaProvider)(gennaio);
      async.subito();
      expect(v(t), isA<AsyncLoading<VistaMese>>());
      async.secondi(13);
      expect(v(t).hasError, isTrue);
    });

    prova('il primo del mese, senza rete: quello che si è scritto si vede, e non sparisce quando parte', (
      async,
      server,
    ) {
      server.guasto = Guasto.spento;
      final t = Telefono(server)..guarda(febbraio);
      async.subito();
      expect(v(t, febbraio).hasError, isTrue);
      aspetta(async, t.coda.salva(spesa('a', 320, data: DateTime(2027, 2, 1))));
      expect((v(t, febbraio).requireValue.totale, v(t, febbraio).requireValue.vecchia), (320, true));

      final viste = <int?>{};
      t.c.listen(vistaMeseProvider(febbraio), (_, v) => viste.add(v.value?.totale));
      server
        ..guasto = null
        ..viaggio = const Duration(seconds: 1);
      t.risveglio.add(null);
      async.secondi(2); // la spesa è arrivata, il mese non ancora
      expect(t.inCoda, isEmpty);
      expect(v(t, febbraio).requireValue.aggiornata, isNull);
      async.secondi(10);
      expect(viste, {320});
      expect(v(t, febbraio).requireValue.vecchia, isFalse);
      expect(v(t, febbraio).requireValue.aggiornata, isNotNull);
    });

    prova('chi guarda un mese lo legge una volta, e di nuovo quando torna sull\'app', (async, server) {
      final t = Telefono(server)..guarda();
      async.subito();
      List<String> mesi() => server.richieste.where((r) => r.contains('/mese/')).toList();
      expect(mesi(), ['GET /mese/2027-01']);
      aspetta(async, t.coda.salva(spesa('a', 1)));
      async.secondi(60);
      expect(mesi().length, 1);
      expect(server.richieste.where((r) => r == 'GET /avvio').length, 1);
      t.risveglio.add(null);
      async.subito();
      expect(mesi().length, 2);
      expect(server.richieste.where((r) => r == 'GET /avvio').length, 2);
    });

    prova('un mese nascosto si rilegge solo quando ricompare', (async, server) {
      final t = Telefono(server);
      final occhio = t.c.listen(vistaMeseProvider(gennaio), (_, _) {});
      async.subito();
      server.richieste.clear();
      occhio.pause(); // un'altra pagina lo copre
      t.risveglio.add(null);
      async.secondi(5);
      expect(server.richieste, ['GET /avvio']);
      occhio.resume();
      async.secondi(5);
      expect(server.richieste, ['GET /avvio', 'GET /mese/2027-01']);
      occhio.pause();
      occhio.resume();
      async.secondi(5);
      expect(server.richieste.length, 2, reason: 'riguardarlo e basta non lo fa rileggere');
    });

    prova('la coda va avanti anche se nessuna schermata la guarda', (async, server) {
      server.guasto = Guasto.spento;
      final t = Telefono(server);
      async.subito();
      aspetta(async, t.coda.salva(spesa('a', 1)));
      async.secondi(5);
      server.guasto = null;
      async.secondi(30);
      expect(server.spese.keys, ['a']);
    });

    prova('un errore di chi non ha un profilo si vede con la sua frase', (async, server) {
      server.ammessi = {};
      final t = Telefono(server)..guarda();
      async.subito();
      expect(v(t).error, isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.nonAmmesso));
      expect('${v(t).error}', 'Qui non hai un profilo');
    });
  });
}
