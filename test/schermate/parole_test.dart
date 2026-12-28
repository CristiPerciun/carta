import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/parole.dart';

import 'attrezzi.dart' show oggi;

void main() {
  test('i giorni interi', () {
    expect(giornoIntero(oggi, oggi), 'oggi, sabato 16 gennaio');
    expect(giornoIntero(DateTime(2027, 1, 15), oggi), 'ieri, venerdì 15 gennaio');
    expect(giornoIntero(DateTime(2027, 1, 7), oggi), 'giovedì 7 gennaio');
    expect(giornoIntero(DateTime(2026, 12, 31), oggi), 'giovedì 31 dicembre 2026');
  });

  test("l'ora", () {
    expect(alle(DateTime(2027, 1, 1, 21, 40)), 'alle 21:40');
    expect(alle(DateTime(2027, 1, 1, 1, 5)), "all'1:05");
    expect(alle(DateTime(2027)), 'alle 0:00');
  });

  test('di quando', () {
    expect(diQuando(DateTime(2027, 1, 16, 3, 12), oggi), 'di oggi alle 3:12');
    expect(diQuando(DateTime(2027, 1, 15, 21, 40), oggi), 'di ieri alle 21:40');
    expect(diQuando(DateTime(2027, 1, 12, 9, 5), oggi), 'di martedì 12 alle 9:05');
    expect(diQuando(DateTime(2026, 12, 3, 9, 5), oggi), 'del 3 dicembre 2026 alle 9:05');
    expect(diQuando(DateTime(2026, 12, 8, 9, 5), oggi), "dell'8 dicembre 2026 alle 9:05");
  });

  test('il giorno di una scadenza, e fino a quando', () {
    expect(ilGiorno(DateTime(2027, 1, 20), oggi), 'il 20');
    expect(ilGiorno(DateTime(2027, 1, 8), oggi), "l'8");
    expect(ilGiorno(DateTime(2027, 1, 15), oggi), 'ieri');
    expect(ilGiorno(DateTime(2027, 2, 11), oggi), "l'11 febbraio");
    expect(alGiorno(DateTime(2027, 1, 22), oggi), 'al 22 gennaio');
    expect(alGiorno(DateTime(2027, 2, 8), oggi), "all'8 febbraio");
    expect(alGiorno(DateTime(2027, 1, 17), oggi), 'a domani');
    // L'anno solo se è lontano: a dicembre «fino al 10 gennaio» si capisce da sé
    expect(alGiorno(DateTime(2028, 1, 16), oggi), 'al 16 gennaio 2028');
    expect(alGiorno(DateTime(2025, 2, 14), oggi), 'al 14 febbraio 2025');
    expect(alGiorno(DateTime(2027, 1, 10), DateTime(2026, 12, 28)), 'al 10 gennaio');
  });

  test('quante', () {
    expect(quanteSpese(1), '1 spesa');
    expect(quanteSpese(7), '7 spese');
  });
}
