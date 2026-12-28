// Le garanzie dette a parole, e il conto dei mesi: le stesse regole del servizio.
import 'package:carta/comune/fuori.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/garanzie/frasi.dart';
import 'package:carta/garanzie/garanzia.dart';
import 'package:flutter_test/flutter_test.dart';

final oggi = DateTime(2027, 1, 16);

Garanzia una(
  String consegnata, {
  String? comprata,
  int? mesi = 24,
  String? fine,
  String? riparata,
  String negozio = 'Euronics',
}) =>
    Garanzia.nuova(
      id: 'g',
      nome: 'Lavastoviglie',
      negozio: negozio,
      comprata: comprata == null ? null : daIso(comprata),
      consegnata: daIso(consegnata),
    ).con(
      durata: (mesi: fine == null ? mesi : null, fine: fine == null ? null : daIso(fine)),
      riparata: () => riparata == null ? null : daIso(riparata),
    );

void main() {
  test('quanto resta: a giorni quando manca poco, a mesi, e ad anni quando manca tanto', () {
    expect(
      {
        for (final fine in [
          '2027-01-16', '2027-01-17', '2027-02-10', '2027-03-15', '2027-03-16', '2027-09-02', '2027-11-28', //
          '2028-10-20', '2028-12-04', '2029-06-14', '2030-01-15', '2030-01-16', '2036-12-31',
        ])
          fine: quantoResta(daIso(fine), oggi),
      },
      {
        '2027-01-16': 'oggi',
        '2027-01-17': '1 giorno',
        '2027-02-10': '25 giorni',
        '2027-03-15': '58 giorni',
        '2027-03-16': '2 mesi',
        '2027-09-02': '7 mesi',
        '2027-11-28': '10 mesi',
        '2028-10-20': '21 mesi',
        '2028-12-04': '22 mesi',
        '2029-06-14': '28 mesi',
        '2030-01-15': '35 mesi',
        '2030-01-16': '3 anni',
        '2036-12-31': '9 anni',
      },
    );
  });

  test('i mesi di un giorno che non c\'è finiscono il suo ultimo giorno', () {
    expect(iso(piuMesi(DateTime(2026, 2, 28), 24)), '2028-02-28');
    expect(iso(piuMesi(DateTime(2024, 2, 29), 24)), '2026-02-28');
    expect(iso(piuMesi(DateTime(2026, 8, 31), 6)), '2027-02-28');
    expect(mesiTra(DateTime(2026, 8, 31), DateTime(2027, 2, 28)), 6);
    expect(mesiTra(DateTime(2026, 12, 4), DateTime(2027, 1, 3)), 0);
  });

  group('G4 e G7: fino a quando', () {
    // consegnata, comprata, mesi, fine, riparata → legge, fino al, quanto dura, la frase
    for (final (come, g, legge, finoAl, dura, frase) in [
      ('due anni', una('2026-12-04'), '2028-12-04', '2028-12-04', '2 anni', 'Sono i due anni di legge.'),
      (
        'cinque della marca',
        una('2026-12-04', mesi: 60),
        '2028-12-04',
        '2031-12-04',
        '5 anni',
        'I primi due anni sono di legge, gli altri della marca.',
      ),
      (
        'una cosa usata',
        una('2026-12-04', fine: '2027-12-04'),
        '2027-12-04',
        '2027-12-04',
        '1 anno',
        'Meno di due anni: vale per le cose usate.',
      ),
      (
        'riparata',
        una('2026-12-04', riparata: '2027-01-10'),
        '2029-12-04',
        '2029-12-04',
        '2 anni, più 1',
        'Ci sono anche i 12 mesi della riparazione.',
      ),
      (
        'riparata, con cinque anni della marca',
        una('2026-12-04', mesi: 60, riparata: '2027-01-10'),
        '2029-12-04',
        '2031-12-04',
        '5 anni',
        'I primi due anni sono di legge, gli altri della marca.',
      ),
      (
        'riparata, ma comprata prima della regola',
        una('2026-08-02', comprata: '2026-07-30', riparata: '2027-01-10'),
        '2028-08-02',
        '2028-08-02',
        '2 anni',
        'Sono i due anni di legge.',
      ),
      (
        'comprata il primo giorno della regola',
        una('2026-08-02', comprata: '2026-07-31', riparata: '2027-01-10'),
        '2029-08-02',
        '2029-08-02',
        '2 anni, più 1',
        'Ci sono anche i 12 mesi della riparazione.',
      ),
      (
        'fino a un giorno scritto a mano',
        una('2026-12-04', fine: '2029-03-20'),
        '2028-12-04',
        '2029-03-20',
        '27 mesi',
        'I primi due anni sono di legge, gli altri della marca.',
      ),
    ]) {
      test(come, () {
        expect((iso(g.legge), iso(g.finoAl), quantoDura(g), fraseDurata(g)), (legge, finoAl, dura, frase));
      });
    }

    test('togliendo la riparazione torna quella di prima', () {
      final g = una('2026-12-04', riparata: '2027-01-10').con(riparata: () => null);
      expect((iso(g.finoAl), g.allungata), ('2028-12-04', false));
    });
  });

  test('G1: le righe dell\'elenco', () {
    expect(
      [
        una('2025-09-02', negozio: 'Amazon'),
        una('2023-10-20', mesi: 60),
        una('2025-09-02', negozio: ''),
        una('2025-01-16'),
      ].map((g) => fraseRiga(g, oggi)),
      [
        'Amazon, fino al 2 settembre',
        '5 anni della marca, fino al 20 ottobre 2028',
        'Fino al 2 settembre',
        'Euronics, fino a oggi',
      ],
    );
    expect(fraseFinita(una('2024-09-20'), oggi), 'Finita a settembre');
    expect(
      fraseFinita(una('2023-04-20').con(libretto: 'https://x.it'), oggi),
      "Finita ad aprile 2025, il libretto c'è",
    );
  });

  test('G1: che cosa fare della prima che finisce', () {
    expect(
      [
        una('2025-02-10', negozio: 'Tecnomat'),
        una('2025-02-08', negozio: ''),
        una('2022-02-10', mesi: 60),
        una('2025-09-02', negozio: 'Amazon'),
        una('2025-09-02', negozio: ''),
        una('2023-10-20', mesi: 60),
      ].map((g) => chePrima(g, oggi)),
      [
        'Fino al 10 febbraio. Se ha qualcosa che non va, torna adesso da Tecnomat.',
        "Fino all'8 febbraio. Se ha qualcosa che non va, torna adesso nel negozio.",
        "Fino al 10 febbraio. Se ha qualcosa che non va, senti adesso l'assistenza della marca.",
        'Fino al 2 settembre. Se si rompe risponde Amazon.',
        'Fino al 2 settembre. Se si rompe risponde il negozio.',
        'Fino al 20 ottobre 2028. Se si rompe risponde la marca.',
      ],
    );
  });

  test('G6: da chi andare', () {
    String chi(Garanzia g) {
      final (a, b, c) = daChiAndare(g, oggi);
      return '$a[$b]$c';
    }

    expect(chi(una('2026-12-04')), 'Vai da [Euronics]: per due anni risponde il negozio, non la marca.');
    expect(
      chi(una('2026-12-04', negozio: '')),
      'Vai nel negozio dove hai comprato: per due anni risponde lui, non la marca.[]',
    );
    expect(
      chi(una('2026-12-04', riparata: '2027-01-10')),
      'Vai da [Euronics]: fino al 4 dicembre 2029 risponde il negozio, non la marca.',
    );
    expect(
      chi(una('2026-12-04', fine: '2027-12-04')),
      'Vai da [Euronics]: fino al 4 dicembre risponde il negozio, non la marca.',
    );
    expect(
      chi(una('2023-10-20', mesi: 60)),
      'Il negozio non ne risponde più. Fino al 20 ottobre 2028 risponde la marca.[]',
    );
    expect(chi(una('2025-01-15')), 'La garanzia è finita: se si rompe, la riparazione si paga.[]');
  });

  test('il nome dallo scontrino: corto, e senza tagliare le parole', () {
    expect(nomeCorto('  Trapano   avvitatore 18 V '), 'Trapano avvitatore 18 V');
    expect(
      nomeCorto('Lavastoviglie da incasso a scomparsa totale, 14 coperti, classe C, bianca'),
      'Lavastoviglie da incasso a scomparsa totale, 14 coperti',
    );
    expect(nomeCorto('x' * 80), 'x' * 60);
  });

  test('i documenti: che file è', () {
    DocumentoGaranzia d(String tipo, int byte) =>
        DocumentoGaranzia(id: 'd', genere: 'libretto', nome: 'x', tipo: tipo, byte: byte);
    expect(cheFile(d('application/pdf', 1258291)), 'PDF, 1,2 MB');
    expect(cheFile(d('image/jpeg', 81234)), 'Foto, 80 KB');
    expect(cheFile(d('application/pdf', 26214400)), 'PDF, 25,0 MB');
  });

  test('G6: che cosa apre quello che si è scritto per l\'assistenza', () {
    expect(
      {
        for (final t in [
          '800 123 456', '+39 0521 123.456', '02/1234567', 'assistenza@esempio.it', 'www.esempio.it/aiuto', //
          'https://esempio.it', 'Rossi, assistenza', 'chiedere a Mario', '', '12',
        ])
          t: '${indirizzoDi(t)}',
      },
      {
        '800 123 456': 'tel:800123456',
        '+39 0521 123.456': 'tel:+390521123456',
        '02/1234567': 'tel:021234567',
        'assistenza@esempio.it': 'mailto:assistenza@esempio.it',
        'www.esempio.it/aiuto': 'https://www.esempio.it/aiuto',
        'https://esempio.it': 'https://esempio.it',
        'Rossi, assistenza': 'null',
        'chiedere a Mario': 'null',
        '': 'null',
        '12': 'null',
      },
    );
    // Niente che non sia un numero, un'email o un sito: il resto non si deve poter aprire da qui
    for (final t in ['javascript:alert(1)', 'data:text/html,x', 'file:///c:/x', 'http://utente:chiave@x']) {
      expect(indirizzoDi(t)?.scheme, isNot(anyOf('javascript', 'data', 'file')), reason: t);
    }
  });
}
