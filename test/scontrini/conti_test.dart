import 'dart:convert';

import 'package:carta/scontrini/bozza_scontrino.dart';
import 'package:carta/scontrini/conti.dart';
import 'package:carta/scontrini/dati_page.dart';
import 'package:carta/scontrini/scontrino.dart';
import 'package:carta/comune/parole.dart';
import 'package:carta/spese/avvio.dart';
import 'package:carta/spese/spesa.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schermate/attrezzi.dart' show avvio, oggi;
import 'server_scontrini.dart';

Scontrino letto([Json campi = const {}]) => Scontrino.daJson(tecnomat('t', campi));

Articolo a(int importo, {int quantita = 1000, int? prezzo, int sconto = 0, int resi = 0, int parte = 0}) => Articolo(
  riga: 1,
  descrizione: 'A',
  importo: importo,
  quantita: quantita,
  prezzo: prezzo,
  sconto: sconto,
  resi: resi,
  parte: parte,
);

void main() {
  test('le quantità si scrivono e si leggono con la virgola', () {
    expect(
      [
        for (final n in [1000, 2000, 2500, 1250, 500, 12000, 1005]) quantita(n),
      ],
      ['1', '2', '2,5', '1,25', '0,5', '12', '1,005'],
    );
    const buone = {'2': 2000, '2,5': 2500, '0.750': 750, ' 3 ': 3000, '1,005': 1005};
    for (final MapEntry(key: testo, value: n) in buone.entries) {
      expect(millesimi(testo), n, reason: testo);
    }
    for (final testo in ['', '0', '0,0', 'due', '-1', '1,2345', '1.000.000']) {
      expect(millesimi(testo), isNull, reason: testo);
    }
  });

  test('quantità, prezzo e importo di una riga tornano sempre tra loro', () {
    expect(conQuantita(a(645), 2000).importo, 1290);
    expect(conQuantita(a(1000, quantita: 3000), 2000).importo, 666, reason: 'il prezzo di uno si ricava dalla riga');
    expect(conPrezzo(a(1000, quantita: 2500), 399).importo, 998);
    expect(conImporto(a(2980, quantita: 2000, prezzo: 1990), 2980).prezzo, 1490);
    final scontata = a(2680, quantita: 2000, prezzo: 1490, sconto: 300);
    expect(conQuantita(scontata, 3000).importo, 4170, reason: 'lo sconto resta quello');
    expect(conImporto(scontata, 2500).prezzo, 1400);
  });

  test('R14: la differenza va alla parte più grande, e le due fanno sempre il totale', () {
    expect(importiParti(1000, [a(600), a(300, parte: 1)]), (700, 300));
    expect(importiParti(1000, [a(300), a(600, parte: 1)]), (300, 700));
    expect(importiParti(800, [a(600), a(300, parte: 1)]), (500, 300));
    expect(importiParti(900, [a(600), a(300, parte: 1)]), (600, 300));
  });

  test('E3: reso un pezzo alla volta, alla fine è tornato proprio l\'importo della riga', () {
    for (final (importo, pezzi) in const [(1000, 3), (999, 7), (1, 4), (8430, 9)]) {
      var tornati = 0;
      for (var i = 0; i < pezzi; i++) {
        tornati += rimborsoDi(a(importo, quantita: pezzi * 1000, resi: i * 1000), 1000);
      }
      expect(tornati, importo);
    }
    expect(rimborsoDi(a(1290, quantita: 2000), 2000), 1290);
    expect(rimborsoDi(a(999, quantita: 2500), 500), 200);
  });

  test('gli articoli a parole', () {
    expect(
      [
        for (final n in [0, 1, 2, 6, 20, 21]) quantiArticoli(n),
      ],
      ['0 articoli', 'Un articolo', 'Due articoli', 'Sei articoli', 'Venti articoli', '21 articoli'],
    );
    expect(giornoEOra(DateTime(2026, 12, 23), '17:05', oggi), 'Mercoledì 23 dicembre 2026, 17:05');
  });

  test('un giorno passato, sempre con la data', () {
    expect(
      [
        for (final d in [oggi, DateTime(2027, 1, 8), DateTime(2026, 12, 22), DateTime(2025, 3, 11)])
          ilGiornoEMese(d, oggi),
      ],
      ['il 16 gennaio', "l'8 gennaio", 'il 22 dicembre', "l'11 marzo 2025"],
    );
  });

  test("l'ora si scrive come viene", () {
    expect(
      [
        for (final t in ['11:42', '9.05', '905', '0:00', '23,59']) ora(t),
      ],
      ['11:42', '09:05', '09:05', '00:00', '23:59'],
    );
    expect([
      for (final t in ['', '24:00', '11:4', '12:60', 'ieri']) ora(t),
    ], everyElement(isNull));
  });

  group('lo scontrino', () {
    test('si legge com\'è in API.md, con dentro le spese', () {
      final s = Scontrino.daJson(
        jsonDecode(
          jsonEncode(
            tecnomat('t', {
              'stato': 'confermato',
              'articoli': [
                {...articolo(1, 'Colla', 5000), 'spesa': 'due'},
                {...articolo(2, 'Secchio', 3430), 'spesa': 'uno', 'resi': 1000},
              ],
              'spese': [
                {...spesaVera('uno', 3430, 'bagno')},
                {...spesaVera('due', 5000, 'garage')},
                {...spesaVera('r', -3430, 'bagno'), 'rimborso_di': 'uno'},
              ],
            }),
          ),
        ) as Json,
      );
      expect(
        (s.stato, s.data, s.pagamento, s.iva.single.detta),
        (StatoScontrino.confermato, DateTime(2027, 1, 16), Pagamento.carta, '22%'),
      );
      expect([for (final x in s.articoli) x.parte], [1, 0], reason: 'nell\'ordine delle spese');
      expect((s.netto, s.spesePiene.length, s.rimborsi.single.id), (5000, 2, 'r'));
      expect(s.articoli.last.restano, 0);
    });

    test('può mancare tutto, e quello che non si conosce non lo rompe', () {
      final s = Scontrino.daJson({
        'id': 'x',
        'stato': 'nuovo',
        'lettura': 'stelle',
        'nome': '  ',
        'pagamento': 'conchiglie',
      });
      expect((s.nome, s.totale, s.data, s.pagamento, s.netto), (null, null, null, null, 0));
      expect(s.articoli, isEmpty);
      expect(const VoceIva(aliquota: 'N2').detta, 'N2');
    });
  });

  group('la bozza', () {
    test('quello che si manda è quello di API.md', () {
      final b = BozzaScontrino.di(letto()).conProgetto(0, 'garage');
      final corpo = b.corpo(avvio, momento: 1800000000001);
      expect(corpo.keys.toSet(), {
        'nome', 'indirizzo', 'partita_iva', 'matricola', 'data', 'ora', 'numero', 'totale', 'pagamento', 'iva', //
        'transazione', 'codice_fiscale', 'codice_lotteria', 'progetto', 'categoria', 'ambito', 'detrazione', 'nota',
        'giorni_reso', 'articoli', 'modificato', 'parti',
      });
      expect((corpo['progetto'], corpo['modificato']), ('garage', 1800000000001));
      expect(((corpo['articoli'] as List<dynamic>).first as Json).keys.toSet(), {
        'riga', 'descrizione', 'quantita', 'prezzo', 'sconto', 'importo', 'iva', 'codice', 'parte', //
      });
    });

    test('è cambiata solo se c\'è qualcosa da perdere', () {
      final b = BozzaScontrino.di(letto());
      expect(b.cambiata, isFalse);
      expect(b.compilaAMano().cambiata, isFalse);
      expect(b.conProgetto(0, 'garage').cambiata, isTrue);
      expect(b.conProgetto(0, 'garage').conProgetto(0, 'bagno').cambiata, isFalse);
      expect(b.dividi('garage').cambiata, isTrue);
      expect(b.dividi('garage').unisci().cambiata, isFalse);
      expect(b.correggi((s) => s.con(nota: 'x')).cambiata, isTrue);
    });

    test('R18: rispondere è qualcosa da perdere, e quello che era solo proposto segue la risposta', () {
      final b = BozzaScontrino.di(letto({'progetto': null, 'categoria': null, 'ambito': null, 'pagamento': null}));
      final mano = Spesa.daJson({...spesaVera('m', 8430, 'garage'), 'scontrino': null, 'pagamento': 'contanti'});
      final chiesta = b.conGiaScritta(mano);
      expect((chiesta.cambiata, chiesta.sua, chiesta.parti.single), (false, null, b.parti.single));
      final si = chiesta.rispondi(true);
      expect((si.cambiata, si.parti.single), (true, (spesa: 'm', progetto: 'garage')));
      expect((si.adesso.categoria, si.adesso.pagamento, si.ambito(avvio)), ('casa', Pagamento.contanti, Ambito.casa));
      final senza = si.conGiaScritta(null);
      expect((senza.cambiata, senza.stessa, senza.parti.single), (false, null, b.parti.single));
      expect((senza.adesso.categoria, senza.adesso.pagamento, senza.adesso.ambito), (null, null, null));
      // personale con un progetto: lo era quando è stata scritta, e resta così finché qui non se ne sceglie un altro
      final personale = b.conGiaScritta(Spesa.daJson({...mano.toJson(), 'ambito': 'personale'})).rispondi(true);
      expect(
        (personale.ambito(avvio), personale.conProgetto(0, 'bagno').ambito(avvio)),
        (Ambito.personale, Ambito.casa),
      );
    });

    test('la seconda spesa ha sempre lo stesso id, anche ripensandoci', () {
      final b = BozzaScontrino.di(letto());
      expect(b.dividi('garage').parti[1].spesa, b.dividi(null).unisci().dividi('garage').parti[1].spesa);
      expect(b.dividi('garage').parti[0].spesa, b.parti[0].spesa);
    });

    test('la categoria e di casa: scelte, dell\'ultima volta, dal nome del negozio, dal progetto', () {
      const abitudini = [
        Abitudine(descrizione: 'Rossi', categoria: 'salute', ambito: Ambito.personale, pagamento: Pagamento.contanti),
      ];
      final con = Avvio(categorie: avvio.categorie, progetti: avvio.progetti, abitudini: abitudini);
      (String, Ambito) proposta(Json campi, {String? progetto}) {
        final b = BozzaScontrino.di(letto({'categoria': null, 'ambito': null, 'progetto': progetto, ...campi}));
        return (b.categoria(con), b.ambito(con));
      }

      expect(proposta({'nome': 'ROSSI'}), ('salute', Ambito.personale));
      expect(proposta({'nome': 'Conad City'}), ('alimentari', Ambito.casa));
      expect(proposta({'nome': 'Bottega sconosciuta'}), ('altro', Ambito.personale));
      expect(proposta({'nome': 'Bottega sconosciuta'}, progetto: 'bagno'), ('casa', Ambito.casa));
      expect(proposta({'nome': 'Conad', 'categoria': 'persona', 'ambito': 'personale'}), ('persona', Ambito.personale));
    });
  });
}

Json spesaVera(String id, int importo, String progetto) => {
  'id': id,
  'importo': importo,
  'data': '2027-01-16',
  'descrizione': 'Tecnomat',
  'categoria': 'casa',
  'ambito': 'casa',
  'pagamento': 'carta',
  'progetto': progetto,
  'scontrino': 't',
  'rimborso_di': null,
  'detrazione': false,
  'nota': '',
  'modificata': 1800000000000,
};
