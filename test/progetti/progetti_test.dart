// La logica dei progetti: che cosa si mostra mentre le spese viaggiano, senza rete, e dopo le modifiche.
import 'package:carta/progetti/dettaglio.dart';
import 'package:carta/progetti/pezzi.dart';
import 'package:carta/progetti/progetti.dart';
import 'package:carta/progetti/progetto.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../stato/caso_test.dart' show Prova;
import 'server_progetti.dart';

typedef Vista = AsyncValue<VistaProgetto>;

extension on Telefono {
  /// Una pagina aperta sul progetto: tiene nota di tutto quello che ha mostrato, anche per un attimo.
  List<Vista> guardaProgetto(String id) {
    final viste = <Vista>[];
    c.listen(vistaProgettoProvider(id), (_, v) => viste.add(v), fireImmediately: true);
    return viste;
  }

  List<AsyncValue<VistaProgetti>> guardaProgetti() {
    final viste = <AsyncValue<VistaProgetti>>[];
    c.listen(vistaProgettiProvider, (_, v) => viste.add(v), fireImmediately: true);
    return viste;
  }
}

List<int> spesi(List<Vista> viste) => [for (final v in viste) ?v.value?.dati.progetto.speso];

List<String> nomi(VistaProgetto v) => [for (final s in v.dati.spese) s.descrizione];

Spesa colla({String id = 'colla', String? progetto = 'bagno', int importo = 1000}) => spesa(
  id,
  importo,
  descrizione: 'Colla',
  progetto: progetto,
  categoria: 'casa',
  modificata: inizio.millisecondsSinceEpoch + 5000,
);

void main() {
  group('la lista:', () {
    prova('P2: il costo di tutti i lavori, anno per anno; prima quelli in corso, poi da fare, poi finiti', (async, _) {
      final t = Telefono(serverDeiDisegni(async).server);
      final viste = t.guardaProgetti();
      async.secondi(1);
      final v = viste.last.requireValue;
      expect([for (final p in v.progetti) p.nome], ['Bagno', 'Garage', 'Terrazzo', 'Cucina']);
      expect((v.totale, v.vecchia), (795170, false));
      expect(v.anni, {2026: 728270, 2027: 66900});
    });

    prova('P2: una spesa scritta conta subito, e mentre parte gli anni fanno sempre il totale', (async, _) {
      final server = serverDeiDisegni(async).server..viaggio = const Duration(milliseconds: 200);
      final t = Telefono(server), viste = t.guardaProgetti();
      async.secondi(3);
      final prima = viste.length;
      aspetta(async, t.coda.salva(colla()));
      async.secondi(3);
      expect(t.inCoda, isEmpty);
      final dopo = [for (final v in viste.skip(prima)) v.requireValue];
      expect(dopo, isNotEmpty);
      expect({for (final v in dopo) v.totale}, {796170}, reason: 'mai di meno e mai due volte');
      // null vuol dire che si stanno rileggendo: la pagina tiene gli ultimi
      expect({for (final v in dopo) ?v.anni?.values.reduce((a, b) => a + b)}, {796170});
      expect(dopo.last.anni, {2026: 728270, 2027: 67900});
    });

    prova('P2: senza rete si vede quello di prima, con le spese scritte dopo', (async, _) {
      final server = serverDeiDisegni(async).server;
      final t = Telefono(server)..guardaProgetti();
      async.secondi(1);
      t.chiudi();

      server.guasto = Guasto.spento;
      final dopo = Telefono(server, deposito: t.deposito), viste = dopo.guardaProgetti();
      async.secondi(1);
      expect((viste.last.requireValue.totale, viste.last.requireValue.vecchia), (795170, true));
      expect(viste.last.requireValue.anni, {2026: 728270, 2027: 66900});
      aspetta(async, dopo.coda.salva(colla()));
      async.subito();
      expect(viste.last.requireValue.totale, 796170);
      expect(viste.last.requireValue.anni, {2026: 728270, 2027: 67900});
    });

    prova('mai letti e senza rete è un errore', (async, _) {
      final server = serverDeiDisegni(async).server..guasto = Guasto.spento;
      final viste = Telefono(server).guardaProgetti();
      async.secondi(1);
      expect(viste.last.error, isA<ErroreRete>());
    });

    test('tra uguali prima quello toccato per ultimo, e i finiti da quello finito per ultimo', () {
      Progetto p(
        String id, {
        StatoProgetto stato = StatoProgetto.inCorso,
        int? ultima,
        int? fine,
        int modificato = 0,
      }) => Progetto(
        id: id,
        nome: id,
        stato: stato,
        modificato: modificato,
        ultima: ultima == null ? null : DateTime(2027, 1, ultima),
        fine: fine == null ? null : DateTime(2026, fine),
      );
      final messi = inOrdine([
        p('finito prima', stato: StatoProgetto.finito, fine: 3, ultima: 9),
        p('finito dopo', stato: StatoProgetto.finito, fine: 10),
        p('mai speso', modificato: 5),
        p('speso il 3', ultima: 3),
        p('mai speso, appena toccato', modificato: 9),
        p('speso il 13', ultima: 13),
        p('da fare', stato: StatoProgetto.daFare),
      ]);
      expect(
        [for (final x in messi) x.id],
        [
          'speso il 13',
          'speso il 3',
          'mai speso, appena toccato',
          'mai speso',
          'da fare',
          'finito dopo',
          'finito prima',
        ],
      );
    });
  });

  group('la pagina di uno:', () {
    prova('P3: quanto resta, che cosa si può rendere, le spese con i rimborsi, i documenti', (async, _) {
      final viste = Telefono(serverDeiDisegni(async).server).guardaProgetto('bagno');
      async.secondi(1);
      final d = viste.last.requireValue.dati;
      expect((d.progetto.speso, d.progetto.resta, d.progetto.spese), (139260, 310740, 5));
      expect(nomi(viste.last.requireValue), [
        'Mobile lavabo',
        'Idraulico',
        'Reso raccordi',
        'Rubinetteria',
        'Piastrelle',
      ]);
      expect((d.resi.single.titolo, d.resi.single.entro), ('Piastrelle', DateTime(2027, 1, 22)));
      expect(
        [for (final x in d.documenti) fraseDocumenti(x)],
        ['Fattura e bonifico ci sono', 'Manca la ricevuta della carta'],
      );
    });

    prova('P3: una spesa scritta si vede subito, e mentre parte non sparisce e non si conta due volte', (async, _) {
      final server = serverDeiDisegni(async).server..viaggio = const Duration(milliseconds: 200);
      final t = Telefono(server), viste = t.guardaProgetto('bagno');
      async.secondi(3);
      final prima = viste.length;
      aspetta(async, t.coda.salva(colla()));
      async.secondi(3);
      expect(t.inCoda, isEmpty);
      final dopo = viste.skip(prima).toList();
      expect(spesi(dopo).toSet(), {140260});
      expect({for (final v in dopo) nomi(v.requireValue).where((n) => n == 'Colla').length}, {1});
      // è di oggi: in cima
      expect(nomi(dopo.last.requireValue).first, 'Colla');
    });

    prova('P3: una tolta non ricompare mentre si rilegge, e si porta via il suo rimborso', (async, _) {
      final server = serverDeiDisegni(async).server..viaggio = const Duration(milliseconds: 200);
      final t = Telefono(server), viste = t.guardaProgetto('bagno');
      async.secondi(3);
      final prima = viste.length;
      final via = viste.last.requireValue.dati.spese.firstWhere((s) => s.id == 'rubinetteria');
      aspetta(async, t.coda.togli(via));
      async.secondi(3);
      expect(t.inCoda, isEmpty);
      expect(spesi(viste.skip(prima).toList()).toSet(), {139260 - 14800 + 3680});
      expect(nomi(viste.last.requireValue), ['Mobile lavabo', 'Idraulico', 'Piastrelle']);
    });

    prova('P3: una spostata in un altro progetto cambia pagina', (async, _) {
      final t = Telefono(serverDeiDisegni(async).server);
      final bagno = t.guardaProgetto('bagno'), garage = t.guardaProgetto('garage');
      async.secondi(1);
      final lavabo = bagno.last.requireValue.dati.spese.first;
      aspetta(async, t.coda.salva(lavabo.con(progetto: () => 'garage', modificata: 9000), prima: lavabo));
      async.secondi(1);
      expect((spesi(bagno).last, spesi(garage).last), (139260 - 18900, 31860 + 18900));
      expect(nomi(garage.last.requireValue).first, 'Mobile lavabo');
      // e con lei i documenti
      expect(bagno.last.requireValue.dati.documenti.single.descrizione, 'Idraulico');
    });

    prova('P6: tolta la detrazione, la spesa non chiede più documenti', (async, _) {
      final server = serverDeiDisegni(async).server;
      final t = Telefono(server), viste = t.guardaProgetto('bagno');
      async.secondi(1);
      server.guasto = Guasto.spento; // subito, prima ancora che lo sappia il server
      final lavabo = viste.last.requireValue.dati.spese.first;
      aspetta(async, t.coda.salva(lavabo.con(detrazione: false, modificata: 9000), prima: lavabo));
      async.subito();
      expect(viste.last.requireValue.dati.documenti.single.descrizione, 'Idraulico');
      expect(spesi(viste).last, 139260);
    });

    prova('P3: senza rete si vede quella di prima, con le spese scritte dopo; mai vista è un errore', (async, _) {
      final server = serverDeiDisegni(async).server;
      final t = Telefono(server)..guardaProgetto('bagno');
      async.secondi(1);
      t.chiudi();

      server.guasto = Guasto.spento;
      final dopo = Telefono(server, deposito: t.deposito);
      final bagno = dopo.guardaProgetto('bagno'), garage = dopo.guardaProgetto('garage');
      async.secondi(1);
      expect((spesi(bagno).last, bagno.last.requireValue.vecchia), (139260, true));
      expect(garage.last.error, isA<ErroreRete>());
      aspetta(async, dopo.coda.salva(colla()));
      async.subito();
      expect(spesi(bagno).last, 140260);
      // torna la rete: parte la coda, e anche l'altra pagina arriva
      server.guasto = null;
      dopo.risveglio.add(null);
      async.secondi(1);
      expect((spesi(bagno).last, bagno.last.requireValue.vecchia, spesi(garage).last), (140260, false, 31860));
    });

    prova('P3: una spesa arrivata a pagina chiusa c\'è anche senza rete', (async, _) {
      final server = serverDeiDisegni(async).server;
      final t = Telefono(server)..guarda();
      final pagina = t.c.listen(vistaProgettoProvider('bagno'), (_, _) {});
      async.secondi(1);
      pagina.close();
      async.secondi(1);
      aspetta(async, t.coda.salva(colla()));
      async.secondi(1);
      expect(t.inCoda, isEmpty);
      t.chiudi();

      server.guasto = Guasto.spento;
      final dopo = Telefono(server, deposito: t.deposito)..guarda();
      final viste = dopo.guardaProgetto('bagno');
      async.secondi(1);
      expect(
        (spesi(viste).last, dopo.speso('bagno')),
        (140260, 140260),
        reason: 'la pagina e la lista dicono lo stesso',
      );
    });

    prova('quella di un progetto che non c\'è più non torna dai ricordi', (async, _) {
      final server = serverDeiDisegni(async).server;
      final t = Telefono(server)..guardaProgetto('terrazzo');
      async.secondi(1);
      t.chiudi();
      server.progetti.remove('terrazzo');
      final dopo = Telefono(server, deposito: t.deposito), viste = dopo.guardaProgetto('terrazzo');
      async.secondi(1);
      expect(sparito(viste.last.error), isTrue);
      dopo.chiudi();
      // e nemmeno la volta dopo, senza rete
      server.guasto = Guasto.spento;
      final ancora = Telefono(server, deposito: t.deposito).guardaProgetto('terrazzo');
      async.secondi(1);
      expect(ancora.last.hasValue, isFalse);
    });

    prova('si legge una volta sola all\'avvio, e di nuovo quando si torna sull\'app', (async, _) {
      final server = serverDeiDisegni(async).server..viaggio = const Duration(milliseconds: 50);
      final t = Telefono(server)..guardaProgetto('bagno');
      async.secondi(2);
      int letture() => server.richieste.where((r) => r == 'GET /progetti/bagno').length;
      expect(letture(), 1);
      t.risveglio.add(null);
      async.secondi(2);
      expect(letture(), 2);
    });

    prova('se il Raspberry non risponde lo si sa dopo un\'attesa sola, non due', (async, _) {
      final server = serverDeiDisegni(async).server..guasto = Guasto.muto;
      final viste = Telefono(server).guardaProgetto('bagno');
      async.secondi(11);
      expect(viste.last.isLoading, isTrue);
      async.secondi(2);
      expect(viste.last.error, isA<ErroreRete>());
    });

    prova('uscendo non resta niente sul telefono', (async, _) {
      final t = Telefono(serverDeiDisegni(async).server)
        ..guardaProgetto('bagno')
        ..guardaProgetti();
      async.secondi(1);
      expect(t.deposito.voci.keys.where((k) => k.contains('/progetti')), hasLength(2));
      aspetta(async, t.c.read(sessioneProvider.notifier).esci());
      async.secondi(1);
      expect(t.deposito.voci, isEmpty);
    });
  });

  group('storie a caso:', () {
    for (var primo = 0; primo < storie; primo += 40) {
      test('la pagina non perde e non raddoppia niente, gli anni fanno sempre il totale, semi da $primo', () {
        for (var seme = primo; seme < primo + 40; seme++) {
          fakeAsync((async) {
            final p = ProvaProgetti(async, ServerProgetti(ServerFinto(async)).server, seme);
            for (var i = 0; i < 45; i++) {
              p.passo();
            }
            p
              ..allaFine()
              ..confronta();
            p.t.chiudi();
          }, initialTime: inizio);
        }
      }, timeout: const Timeout(Duration(minutes: 5)));
    }
  });

  group('le frasi:', () {
    final oggi = DateTime(2027, 1, 16);

    test('P4: il budget detto a parole', () {
      String frase(int? budget, int speso, [StatoProgetto stato = StatoProgetto.inCorso]) =>
          fraseBudget(Progetto(id: 'x', nome: 'X', budget: budget, speso: speso, stato: stato));
      expect(frase(450000, 139260), 'restano €\u00A03.107,40 di 4.500');
      expect(frase(450050, 139260), 'restano €\u00A03.107,90 di 4.500,50');
      expect(frase(80000, 0), 'budget €\u00A0800');
      expect(frase(600000, 624050), '€\u00A0240,50 oltre i 6.000');
      expect(
        [
          for (final b in [80000, 850000, 1100000, 110000, 1800000]) frase(b, b + 100),
        ],
        [
          '€\u00A01,00 oltre gli 800',
          '€\u00A01,00 oltre gli 8.500',
          '€\u00A01,00 oltre gli 11.000',
          '€\u00A01,00 oltre i 1.100',
          '€\u00A01,00 oltre i 18.000',
        ],
      );
      expect(frase(80000, 80000), 'budget finito');
      expect(frase(80000, 76000, StatoProgetto.finito), 'avanzati €\u00A040,00 di 800');
      expect(frase(null, 5), 'senza budget');
    });

    test('quanto, e a che punto è', () {
      expect(quantoSpeso(const Progetto(id: 'x', nome: 'X', budget: 450000, speso: 139260)), '31%');
      expect(quantoSpeso(const Progetto(id: 'x', nome: 'X', speso: 139260)), '€\u00A01.392,60');
      String stato(DateTime? fine) =>
          fraseStato(Progetto(id: 'x', nome: 'X', stato: StatoProgetto.finito, fine: fine), oggi);
      expect(stato(DateTime(2026, 10, 31)), 'Finito a ottobre');
      expect(stato(DateTime(2026, 8, 3)), 'Finito ad agosto');
      expect(stato(DateTime(2025, 10, 31)), 'Finito a ottobre 2025');
      expect(stato(null), 'Finito');
      expect(fraseStato(const Progetto(id: 'x', nome: 'X'), oggi), 'In corso');
    });

    test('P6: quali documenti mancano, secondo come si è pagato', () {
      String frase(Pagamento pagamento, List<String> mancano, [List<String> presenti = const []]) => fraseDocumenti(
        SpesaDetraibile(
          spesa: 's',
          descrizione: 'S',
          data: oggi,
          pagamento: pagamento,
          mancano: mancano,
          presenti: [for (final g in presenti) Documento(id: g, genere: g, nome: g)],
        ),
      );
      expect(frase(Pagamento.bonifico, ['fattura', 'bonifico']), 'Mancano la fattura e il bonifico');
      expect(frase(Pagamento.bonifico, ['bonifico'], ['fattura']), 'Manca il bonifico');
      expect(frase(Pagamento.bonifico, [], ['fattura', 'bonifico']), 'Fattura e bonifico ci sono');
      expect(frase(Pagamento.carta, ['bonifico'], ['fattura']), 'Manca la ricevuta della carta');
      // la foto dello scontrino vale come fattura
      expect(frase(Pagamento.carta, [], ['bonifico']), 'Scontrino e ricevuta della carta ci sono');
      expect(frase(Pagamento.addebito, ['bonifico'], ['fattura']), "Manca la ricevuta dell'addebito");
      expect(frase(Pagamento.contanti, ['bonifico'], ['fattura']), 'Pagata in contanti: la detrazione non vale');
    });
  });
}

const storie = int.fromEnvironment('STORIE', defaultValue: 80);

/// Le storie di test/stato/caso_test.dart, guardate dalle pagine dei progetti.
class ProvaProgetti extends Prova {
  ProvaProgetti(super.async, super.server, super.seme);

  late DateTime _aperta;
  VistaProgetti? _lista;
  final _pagine = <String, VistaProgetto>{};

  @override
  void apri([DepositoCapriccioso? deposito]) {
    super.apri(deposito);
    _aperta = server.adesso();
    for (final p in ['p', 'q']) {
      t.c.listen(vistaProgettoProvider(p), (_, v) => _pagina(p, v.value), fireImmediately: true);
    }
    t.c.listen(vistaProgettiProvider, (_, v) => _anni(v.value), fireImmediately: true);
  }

  void _pagina(String id, VistaProgetto? v) {
    if (v == null) return;
    _pagine[id] = v;
    final suoi = v.dati.spese.map((s) => s.id);
    if (suoi.toSet().length != suoi.length) sbaglio('doppioni nella pagina di $id');
    // Appena riaperta l'app mostra la pagina ricordata, che può essere più vecchia dell'ultima spesa tolta
    if (conRimborsi || v.quando.isBefore(_aperta)) return;
    final giusti = {for (final a in ammessi) a.values.where((s) => s.progetto == id).fold(0, (n, s) => n + s.importo)};
    if (!giusti.contains(v.dati.progetto.speso)) sbaglio('pagina di $id: ${v.dati.progetto.speso} invece di $giusti');
  }

  void _anni(VistaProgetti? v) {
    if (v == null) return;
    _lista = v;
    final somma = v.anni?.values.fold(0, (a, b) => a + b);
    if (somma != null && somma != v.totale) sbaglio('gli anni fanno $somma e il totale ${v.totale}');
  }

  /// Quando si è calmato tutto, le pagine sono quelle del server.
  void confronta() {
    for (final id in ['p', 'q']) {
      final sue = server.spese.values.where((s) => s['progetto'] == id);
      expect(_pagine[id]!.dati.spese.map((s) => s.id).toSet(), {for (final s in sue) s['id']}, reason: 'seme $seme');
      expect(_pagine[id]!.dati.progetto.speso, sue.fold(0, (n, s) => n + (s['importo'] as int)), reason: 'seme $seme');
      expect(_pagine[id]!.vecchia, isFalse, reason: 'seme $seme');
    }
    expect(_lista!.anni, isNotNull, reason: 'seme $seme');
  }
}
