import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/comune/euro.dart';
import 'package:quaderno_app/comune/giorno.dart';

void main() {
  test('gli importi si scrivono all\'italiana', () {
    expect(
      [euro(92285), euro(123456789), euro(5), euro(0), euro(-2200)],
      ['922,85', '1.234.567,89', '0,05', '0,00', '−22,00'],
    );
    expect(euro(4250, simbolo: true), '€\u00A042,50');
    expect([euroTondi(66900), euroTondi(66950), euroTondi(-30), euroTondi(1234500)], ['669', '670', '0', '12.345']);
  });

  test('e si leggono come li scrive la gente', () {
    const buoni = {
      '42,50': 4250, '42.5': 4250, '42': 4200, '0,05': 5, '1.234': 123400, '1.234,56': 123456, '1234,56': 123456, //
      '€ 38': 3800, '38 €': 3800, '38 euro': 3800, '38euro': 3800, ' 12,3 ': 1230,
    };
    for (final MapEntry(key: testo, value: cent) in buoni.entries) {
      expect(centesimi(testo), cent, reason: testo);
    }
    for (final testo in ['', 'ciao', '1,234', '12,345', '1.23.4', '-5', '12 13', '4,', ',5']) {
      expect(centesimi(testo), isNull, reason: testo);
    }
  });

  test('i giorni e i mesi', () {
    expect(iso(DateTime(2027, 1, 7, 23)), '2027-01-07');
    expect(daIso('2027-01-07'), DateTime(2027, 1, 7));
    for (final storta in ['2027-02-30', '2027-1-7', '07/01/2027', '']) {
      expect(() => daIso(storta), throwsFormatException, reason: storta);
    }
    // la notte del 28 marzo 2027 dura un'ora di meno, il giorno resta un giorno
    expect(giorniTra(DateTime(2027, 3, 27), DateTime(2027, 3, 29)), 2);
    expect(piuGiorni(DateTime(2027, 3, 27), 2), DateTime(2027, 3, 29));
    expect(
      (const AnnoMese(2027, 1).prima, const AnnoMese(2026, 12).dopo),
      (const AnnoMese(2026, 12), const AnnoMese(2027, 1)),
    );
    expect('${AnnoMese.da('2027-01')}', '2027-01');
    expect(() => AnnoMese.da('2027-13'), throwsFormatException);
    final oggi = DateTime(2027, 1, 16);
    expect(
      [
        for (final d in [16, 15, 11, -13]) quando(DateTime(2027, 1, d), oggi),
      ],
      ['oggi', 'ieri', 'lunedì 11', '18 dicembre 2026'],
    );
  });
}
