import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/ricorrenti/ricorrente.dart';

import 'server_ricorrenti.dart' show cade;

List<String> prime(Cadenza c, DateTime inizio, int quante, {DateTime? dal, DateTime? fine}) =>
    c.date(inizio, dal: dal ?? inizio, fine: fine).take(quante).map(iso).toList();

void main() {
  test('V6 · chi comincia il 31 nei mesi corti cade l\'ultimo giorno, e poi torna il 31', () {
    expect(prime(Cadenza.mensile, DateTime(2027, 1, 31), 13), [
      '2027-01-31', '2027-02-28', '2027-03-31', '2027-04-30', '2027-05-31', '2027-06-30', '2027-07-31', //
      '2027-08-31', '2027-09-30', '2027-10-31', '2027-11-30', '2027-12-31', '2028-01-31',
    ]);
    // anche guardando da metà strada: la data prima, più corta, non conta
    expect(prime(Cadenza.mensile, DateTime(2027, 1, 31), 3, dal: DateTime(2027, 2, 28)), [
      '2027-02-28',
      '2027-03-31',
      '2027-04-30',
    ]);
    expect(prime(Cadenza.mensile, DateTime(2027, 1, 30), 3), ['2027-01-30', '2027-02-28', '2027-03-30']);
    expect(prime(Cadenza.mensile, DateTime(2028, 1, 30), 3), ['2028-01-30', '2028-02-29', '2028-03-30']);
  });

  test('V6 · il 29 febbraio torna negli anni che ce l\'hanno', () {
    expect(prime(const Cadenza(1, Unita.anno), DateTime(2028, 2, 29), 5), [
      '2028-02-29',
      '2029-02-28',
      '2030-02-28',
      '2031-02-28',
      '2032-02-29',
    ]);
    expect(prime(const Cadenza(6, Unita.mese), DateTime(2027, 8, 31), 4), [
      '2027-08-31',
      '2028-02-29',
      '2028-08-31',
      '2029-02-28',
    ]);
  });

  test('ogni tante settimane, anche a cavallo dell\'ora legale e dell\'anno', () {
    expect(prime(const Cadenza(1, Unita.settimana), DateTime(2027, 3, 22), 3), [
      '2027-03-22',
      '2027-03-29',
      '2027-04-05',
    ]);
    expect(prime(const Cadenza(2, Unita.settimana), DateTime(2026, 12, 21), 3), [
      '2026-12-21',
      '2027-01-04',
      '2027-01-18',
    ]);
    expect(prime(const Cadenza(2, Unita.settimana), DateTime(2026, 12, 21), 2, dal: DateTime(2027, 1, 5)), [
      '2027-01-18',
      '2027-02-01',
    ]);
    // il 31 ottobre 2027 torna l'ora solare: un conto fatto sulle ore perderebbe un giorno
    expect(prime(const Cadenza(1, Unita.settimana), DateTime(2027, 10, 25), 2), ['2027-10-25', '2027-11-01']);
  });

  test('il giorno di partenza e quello di fine sono compresi', () {
    final cinque = DateTime(2027, 2, 5);
    expect(prime(Cadenza.mensile, cinque, 9, fine: DateTime(2027, 4, 5)), ['2027-02-05', '2027-03-05', '2027-04-05']);
    expect(prime(Cadenza.mensile, cinque, 9, fine: DateTime(2027, 4, 4)), ['2027-02-05', '2027-03-05']);
    expect(prime(Cadenza.mensile, cinque, 1, dal: cinque), ['2027-02-05']);
    expect(prime(Cadenza.mensile, cinque, 1, dal: DateTime(2027, 2, 6)), ['2027-03-05']);
    expect(prime(Cadenza.mensile, cinque, 9, fine: DateTime(2027, 2, 4)), isEmpty);
    expect(prime(Cadenza.mensile, cinque, 9, dal: DateTime(2027, 5), fine: DateTime(2027, 4, 5)), isEmpty);
  });

  test('le date sono quelle che si trovano guardando il calendario giorno per giorno', () {
    final caso = Random(2027);
    var corte = 0;
    for (var prova = 0; prova < 400; prova++) {
      final unita = Unita.values[caso.nextInt(3)],
          ogni = caso.nextInt(4) == 0 ? 1 + caso.nextInt(60) : 1 + caso.nextInt(6);
      // tanti inizi a fine mese, dove si sbaglia
      final anno = 2000 + caso.nextInt(40), mese = 1 + caso.nextInt(12);
      final inizio = caso.nextBool()
          ? DateTime(anno, mese + 1, -caso.nextInt(3))
          : DateTime(anno, mese, 1 + caso.nextInt(28));
      final dal = piuGiorni(inizio, caso.nextInt(4000) - 200);
      final fine = caso.nextInt(3) == 0 ? piuGiorni(dal, caso.nextInt(900) - 100) : null;
      final ultimo = piuGiorni(dal, 500);

      final attese = <String>[];
      for (var g = dal; !g.isAfter(ultimo); g = piuGiorni(g, 1)) {
        if (cade(g, inizio: inizio, ogni: ogni, unita: unita.name, fine: fine)) attese.add(iso(g));
      }
      final trovate = Cadenza(
        ogni,
        unita,
      ).date(inizio, dal: dal, fine: fine).takeWhile((d) => !d.isAfter(ultimo)).map(iso).toList();
      expect(trovate, attese, reason: 'dal ${iso(inizio)} ogni $ogni ${unita.name}, da ${iso(dal)} a $fine');
      corte += trovate.where((d) => daIso(d).day < inizio.day && unita != Unita.settimana).length;
    }
    expect(corte, greaterThan(20), reason: 'i mesi corti ci sono finiti davvero');
  });
}
