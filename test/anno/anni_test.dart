// La logica della pagina Anno (rami T1-T6): i confronti, l'ordine, e le spese che viaggiano mentre la si guarda.
import 'package:carta/anno/anni.dart';
import 'package:carta/anno/anno_page.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_anni.dart';

final _note = [for (final c in categorie) Categoria.daJson(c)];

AnniLetti letti(
  Map<int, (int, Map<String, int>)> anni, {
  DateTime? dal,
  (int, Map<String, int>) finora = (0, const {}),
  int scorso = 2026,
}) => AnniLetti(
  dal: dal ?? DateTime(anni.keys.first),
  anni: [for (final MapEntry(key: a, value: (p, c)) in anni.entries) SpesoAnno(a, progetti: p, categorie: c)],
  finora: SpesoAnno(scorso, progetti: finora.$1, categorie: finora.$2),
  mese: 1,
  giorno: 16,
);

VistaAnni vista(AnniLetti l, {DateTime? oggi}) =>
    VistaAnni.di(l, categorie: _note, oggi: oggi ?? DateTime(2027, 1, 16));

extension on Telefono {
  List<AsyncValue<VistaAnni>> guardaAnni() {
    final viste = <AsyncValue<VistaAnni>>[];
    c.listen(vistaAnniProvider, (_, v) => viste.add(v), fireImmediately: true);
    return viste;
  }

  List<AsyncValue<VistaCategoria>> guardaCategoria(int anno, String id) {
    final viste = <AsyncValue<VistaCategoria>>[];
    c.listen(vistaCategoriaProvider((anno: anno, id: id)), (_, v) => viste.add(v), fireImmediately: true);
    return viste;
  }
}

List<int> _ultimi(List<AsyncValue<VistaAnni>> viste) => [for (final v in viste) ?v.value?.anni.last.totale];

void main() {
  group('i confronti:', () {
    test("T2: un anno finito si confronta con quello prima, tutto intero", () {
      final v = vista(
        letti({
          2025: (0, {'casa': 100}),
          2026: (900, {'casa': 250}),
          2027: (0, {'casa': 5}),
        }),
      );
      expect((v.differenza(1), v.differenzaDi(v.storie.first, 1)), (150, 150));
      expect(v.differenzaDi(v.storie.last, 1), 900, reason: 'i progetti');
    });

    test("T2: quello in corso si confronta con l'anno scorso fino a oggi", () {
      final v = vista(
        letti(
          {
            2026: (0, {'casa': 5000}),
            2027: (0, {'casa': 300}),
          },
          finora: (0, {'casa': 100}),
        ),
      );
      expect(v.inCorso(1), isTrue);
      expect((v.differenza(1), fraseAnno(v, 1)), (200, '2 in più del 2026, allo stesso giorno'));
    });

    test('T3: con un anno cominciato a metà non ci si confronta', () {
      final v = vista(
        letti({
          2025: (0, {'casa': 100}),
          2026: (0, {'casa': 200}),
          2027: (0, {'casa': 1}),
        }, dal: DateTime(2025, 6, 3)),
      );
      expect((v.cominciaA, v.differenza(0), v.differenza(1)), (6, null, null));
      expect(v.differenza(2), isNotNull);
      // cominciato a gennaio, anche se non il primo, è un anno intero
      final intero = vista(
        letti({
          2025: (0, {'casa': 100}),
          2026: (0, {'casa': 200}),
        }, dal: DateTime(2025, 1, 20)),
      );
      expect((intero.cominciaA, intero.differenza(1)), (null, 100));
    });

    test("T2: dopo Capodanno, senza rete, i dati di prima non fanno confronti sbagliati", () {
      final l = letti(
        {
          2026: (0, {'casa': 5000}),
        },
        finora: (0, {'casa': 100}),
        scorso: 2025,
      );
      final v = vista(l.con([Operazione(n: 1, dopo: spesa('a', 700, data: DateTime(2027, 1, 2)))]));
      expect((v.anni.last.anno, v.differenza(1)), (2027, null));
    });

    test('le frasi', () {
      expect(fraseDifferenza(31200, 2025), '312 in più del 2025');
      expect(fraseDifferenza(-35449, 2025), '354 in meno del 2025');
      expect(fraseDifferenza(-49, 2025), 'come nel 2025');
      final v = vista(
        letti(
          {
            2025: (0, {'casa': 10000}),
            2026: (728300, {'casa': 11000}),
            2027: (0, {'casa': 10000}),
          },
          dal: DateTime(2025, 10),
          finora: (0, {'casa': 10000}),
        ),
        oggi: DateTime(2027, 11, 8),
      );
      expect(fraseAnno(v, 0), 'Nessuna spesa nei progetti');
      expect(fraseAnno(v, 1), 'Senza i progetti 110');
      expect(fraseAnno(v, 2), 'Come nel 2026, allo stesso giorno');
      expect(
        [for (var i = 0; i < 3; i++) periodo(v, i, DateTime(2027, 11, 8))],
        ['Da ottobre', "Tutto l'anno", "Fino all'8 novembre"],
      );
      final solo = vista(
        letti({
          2027: (0, {'casa': 1}),
        }, dal: DateTime(2027, 6)),
        oggi: DateTime(2027, 11, 9),
      );
      expect(periodo(solo, 0, DateTime(2027, 11, 9)), 'Da giugno, fino al 9 novembre');
    });
  });

  group('le righe:', () {
    test("T4: dalla più grande degli ultimi due anni, «Altro» e i progetti in fondo", () {
      final v = vista(
        letti({
          2025: (0, {'salute': 99999}),
          2026: (700, {'altro': 50000, 'casa': 900, 'fuori': 400, 'bollette': 400}),
          2027: (0, {'fuori': 100, 'alimentari': 450}),
        }),
      );
      expect(
        [for (final s in v.storie) s.nome],
        ['Casa e lavori', 'Fuori casa', 'Alimentari', 'Bollette', 'Salute', 'Altro', 'Progetti'],
      );
      expect(v.storie[1].anni, [0, 400, 100]);
    });

    test('un anno vuoto in mezzo si vede, e una categoria che non c\'è più va con «Altro»', () {
      final v = vista(
        letti({
          2024: (0, {'casa': 100, 'vecchia': 5}),
          2026: (0, {'casa': 300, 'altro': 2}),
        }),
      );
      expect([for (final a in v.anni) (a.anno, a.totale)], [(2024, 105), (2025, 0), (2026, 302)]);
      expect(
        {for (final s in v.storie) s.nome: s.anni},
        {
          'Casa e lavori': [100, 0, 300],
          'Altro': [5, 0, 2],
        },
      );
      expect((v.posto(2025), v.posto(null), v.posto(1999)), (1, 2, 2));
    });

    test('niente progetti, niente riga; e il primo giorno niente di niente', () {
      expect(
        vista(
          letti({
            2027: (0, {'casa': 1}),
          }),
        ).storie.single.nome,
        'Casa e lavori',
      );
      final vuota = VistaAnni.di(
        const AnniLetti(finora: SpesoAnno(2026), mese: 1, giorno: 16),
        categorie: _note,
        oggi: DateTime(2027, 1, 16),
      );
      expect([...vuota.anni, ...vuota.storie], isEmpty);
    });
  });

  group('con il server:', () {
    prova('T1: gli anni dei disegni', (async, _) {
      final viste = Telefono(serverDeiDisegni(async)).guardaAnni();
      async.secondi(1);
      final v = viste.last.requireValue;
      expect(
        [for (final a in v.anni) (a.anno, a.senzaProgetti ~/ 100, a.progetti ~/ 100)],
        [(2023, 8290, 0), (2024, 15380, 1250), (2025, 17905, 42300), (2026, 16740 + 159, 6480), (2027, 129, 0)],
      );
      expect((v.cominciaA, v.vecchia), (6, false));
      // 129,50 contro i 60,00 spesi fino al 16 gennaio dell'anno prima: il 17 non conta
      expect((v.differenza(4), v.differenza(3)), (12950 - 6000, (16740 + 159 - 17905) * 100));
    });

    prova('T6: una spesa scritta conta subito, e mentre parte la cifra non balla', (async, _) {
      final server = serverDeiDisegni(async)..viaggio = const Duration(milliseconds: 200);
      final t = Telefono(server), viste = t.guardaAnni();
      async.secondi(3);
      final prima = viste.length;
      aspetta(async, t.coda.salva(spesa('nuova', 1000, modificata: inizio.millisecondsSinceEpoch + 5000)));
      async.secondi(3);
      expect(t.inCoda, isEmpty);
      expect(_ultimi(viste.sublist(prima)).toSet(), {13950}, reason: 'mai di meno e mai due volte');
    });

    prova('T6: corretta di anno, di categoria, di progetto, e tolta con il suo rimborso', (async, _) {
      final server = serverDeiDisegni(async);
      final t = Telefono(server), viste = t.guardaAnni();
      t.guarda();
      async.secondi(1);
      server.guasto = Guasto.spento;
      final conad = t.c.read(ricordoProvider).note.firstWhere((s) => s.id == 'conad');
      Map<String, int> sue(int anno) => viste.last.requireValue.anni.firstWhere((a) => a.anno == anno).categorie;
      void salva(Spesa s) {
        aspetta(async, t.coda.salva(s, prima: conad));
        async.subito();
      }

      salva(conad.con(categoria: 'casa'));
      expect((sue(2027)['alimentari'], sue(2027)['casa']), (3200, 4250));
      salva(conad.con(data: DateTime(2026, 1, 10)));
      expect((sue(2027)['alimentari'], viste.last.requireValue.differenza(4)), (3200, 8700 - 10250));
      salva(conad.con(progetto: () => 'casa'));
      expect((sue(2027)['alimentari'], viste.last.requireValue.anni.last.progetti), (3200, 4250));
      aspetta(async, t.coda.togli(conad));
      async.subito();
      expect(viste.last.requireValue.anni.last.totale, 12950 - 4250);
    });

    prova('T6: senza rete si vedono gli ultimi, con quello che si scrive dopo', (async, _) {
      final server = serverDeiDisegni(async);
      final t = Telefono(server)..guardaAnni();
      async.secondi(1);
      t.chiudi();
      server.guasto = Guasto.spento;
      final dopo = Telefono(server, deposito: t.deposito), viste = dopo.guardaAnni();
      async.secondi(1);
      expect((viste.last.requireValue.anni.last.totale, viste.last.requireValue.vecchia), (12950, true));
      aspetta(async, dopo.coda.salva(spesa('nuova', 50)));
      async.subito();
      expect(viste.last.requireValue.anni.last.totale, 13000);
    });

    prova('mai letti e senza rete è un errore, e poi si riprova', (async, _) {
      final server = serverDeiDisegni(async)..guasto = Guasto.spento;
      final t = Telefono(server), viste = t.guardaAnni();
      async.secondi(1);
      expect((viste.last.hasError, viste.last.hasValue), (true, false));
      server.guasto = null;
      aspetta(async, t.c.read(rileggiAnniProvider)());
      async.secondi(1);
      expect(viste.last.requireValue.anni.length, 5);
    });
  });

  group('una categoria:', () {
    prova('T5: le sue spese di quell\'anno, dalla più recente, senza i progetti', (async, _) {
      final t = Telefono(serverDeiDisegni(async));
      final cibo = t.guardaCategoria(2027, 'alimentari'), casa = t.guardaCategoria(2025, 'casa');
      async.secondi(1);
      expect([for (final s in cibo.last.requireValue.spese) s.id], ['conad', 'lidl']);
      expect([for (final s in casa.last.requireValue.spese) s.id], ['casa2025']);
    });

    prova('T6: una spesa nuova entra al suo posto, una spostata se ne va', (async, _) {
      final server = serverDeiDisegni(async)..viaggio = const Duration(milliseconds: 200);
      final t = Telefono(server), viste = t.guardaCategoria(2027, 'alimentari');
      t.guarda();
      async.secondi(3);
      List<String> ids() => [for (final s in viste.last.requireValue.spese) s.id];
      final prima = viste.length;
      aspetta(async, t.coda.salva(spesa('mezzo', 100, data: DateTime(2027, 1, 9), modificata: 5000)));
      async.secondi(3);
      expect(ids(), ['conad', 'mezzo', 'lidl']);
      expect(viste.sublist(prima + 1).every((v) => v.requireValue.spese.length == 3), isTrue);
      final lidl = viste.last.requireValue.spese.last;
      aspetta(async, t.coda.salva(lidl.con(categoria: 'casa', modificata: 9000), prima: lidl));
      async.secondi(3);
      expect(ids(), ['conad', 'mezzo']);
    });
  });
}
