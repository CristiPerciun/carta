import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:carta/ricorrenti/frasi.dart';
import 'package:carta/ricorrenti/ricorrente.dart';

import 'attrezzi_ricorrenti.dart' show oggi, voce;

/// Senza gli spazi che non vanno a capo.
String piana(String frase) => frase.replaceAll('\u00A0', ' ');

String nuova({
  int? importo = 4500,
  bool variabile = false,
  Cadenza cadenza = Cadenza.mensile,
  required DateTime inizio,
  DateTime? fine,
}) => piana(
  cheSuccede(
    voce('n', 'Nuova', importo: importo, variabile: variabile, cadenza: cadenza, inizio: inizio, fine: fine),
    oggi: oggi,
  ),
);

void main() {
  test('V1 · che cosa succede salvando una voce nuova con l\'importo fisso', () {
    expect(nuova(inizio: DateTime(2027, 2, 5)), 'Si registra da sola il 5 di ogni mese, la prima volta il 5 febbraio.');
    expect(nuova(inizio: oggi), 'Si registra da sola il 16 di ogni mese, la prima volta oggi.');
    expect(nuova(inizio: DateTime(2027, 1, 17)), 'Si registra da sola il 17 di ogni mese, la prima volta domani.');
    expect(nuova(inizio: DateTime(2027, 3, 1)), 'Si registra da sola il 1° di ogni mese, la prima volta il 1° marzo.');
    expect(nuova(inizio: DateTime(2027, 2, 8)), "Si registra da sola l'8 di ogni mese, la prima volta l'8 febbraio.");
    expect(
      nuova(inizio: DateTime(2027, 2, 11), cadenza: const Cadenza(3, Unita.mese)),
      "Si registra da sola l'11, ogni 3 mesi. La prima volta l'11 febbraio, poi l'11 maggio.",
    );
    expect(
      nuova(inizio: DateTime(2027, 3, 3), cadenza: const Cadenza(1, Unita.anno)),
      'Si registra da sola il 3 marzo di ogni anno, la prima volta il 3 marzo.',
    );
    expect(
      nuova(inizio: DateTime(2027, 3, 3), cadenza: const Cadenza(2, Unita.anno)),
      'Si registra da sola il 3 marzo, ogni 2 anni. La prima volta il 3 marzo, poi il 3 marzo 2029.',
    );
    expect(
      nuova(inizio: DateTime(2027, 1, 18), cadenza: const Cadenza(1, Unita.settimana)),
      'Si registra da sola ogni lunedì, la prima volta il 18 gennaio.',
    );
    expect(
      nuova(inizio: DateTime(2027, 1, 24), cadenza: const Cadenza(2, Unita.settimana)),
      'Si registra da sola la domenica, ogni 2 settimane. La prima volta il 24 gennaio, poi il 7 febbraio.',
    );
  });

  test('V6 · il 29, il 30 e il 31 nei mesi corti', () {
    expect(
      nuova(inizio: DateTime(2027, 1, 31)),
      "Si registra da sola il 31 di ogni mese, nei mesi corti l'ultimo giorno. La prima volta il 31 gennaio.",
    );
    for (final giorno in [29, 30]) {
      expect(nuova(inizio: DateTime(2027, 1, giorno)), contains("nei mesi corti l'ultimo giorno"));
    }
    expect(nuova(inizio: DateTime(2027, 1, 28)), isNot(contains('corti')));
    // il 31 di gennaio, ogni 12 mesi, è sempre il 31: non serve dirlo
    expect(nuova(inizio: DateTime(2027, 1, 31), cadenza: const Cadenza(12, Unita.mese)), isNot(contains('corti')));
    expect(nuova(inizio: DateTime(2027, 1, 31), cadenza: const Cadenza(1, Unita.anno)), isNot(contains('manca')));
    // da agosto, ogni sei mesi, cade in febbraio
    expect(nuova(inizio: DateTime(2027, 8, 31), cadenza: const Cadenza(6, Unita.mese)), contains('corti'));
    expect(
      nuova(inizio: DateTime(2028, 2, 29), cadenza: const Cadenza(1, Unita.anno)),
      'Si registra da sola il 29 febbraio di ogni anno, il 28 negli anni in cui manca. La prima volta il 29 febbraio 2028.',
    );
  });

  test('V1 · una voce cominciata anni fa parte dalla prossima data', () {
    expect(
      nuova(inizio: DateTime(2024, 6, 12)),
      'Si registra da sola il 12 di ogni mese, la prima volta il 12 febbraio. Le date già passate non si aggiungono.',
    );
    expect(nuova(inizio: DateTime(2024, 1, 16)), contains('la prima volta oggi. Le date già passate'));
  });

  test('V3 · se l\'importo cambia ogni volta lo chiede', () {
    expect(
      nuova(variabile: true, inizio: DateTime(2027, 2, 20)),
      "Scade il 20 di ogni mese, la prima volta il 20 febbraio. L'importo te lo chiedo una settimana prima.",
    );
    expect(
      nuova(variabile: true, inizio: DateTime(2027, 1, 23)),
      "Scade il 23 di ogni mese, la prima volta il 23 gennaio. L'importo te lo chiedo subito, e poi sempre una settimana prima.",
    );
  });

  test('con una fine', () {
    expect(
      nuova(inizio: DateTime(2027, 2, 5), fine: DateTime(2027, 12, 10)),
      "Si registra da sola il 5 di ogni mese, la prima volta il 5 febbraio. L'ultima il 5 dicembre.",
    );
    expect(
      nuova(inizio: DateTime(2027, 2, 5), fine: DateTime(2027, 2, 20)),
      'Si registra da sola una volta sola, il 5 febbraio.',
    );
    expect(
      nuova(variabile: true, inizio: DateTime(2027, 1, 20), fine: DateTime(2027, 1, 31)),
      "Scade una volta sola, il 20 gennaio. L'importo te lo chiedo subito.",
    );
    expect(nuova(inizio: DateTime(2025, 1, 5), fine: DateTime(2026, 12, 31)), startsWith('Così finisce prima'));
    expect(
      prossimaDopo(
        voce('x', 'X', inizio: DateTime(2025, 1, 5), fine: DateTime(2026, 12, 31)),
        oggi: oggi,
      ),
      isNull,
    );
  });

  group('V7 · cambiando una voce che c\'è già:', () {
    final com = voce('p', 'Palestra', importo: 4500, prossima: DateTime(2027, 2, 5));
    String cambiata(Ricorrente nuova, {Ricorrente? prima}) => piana(cheSuccede(nuova, prima: prima ?? com, oggi: oggi));

    test('il prezzo dice da quando vale', () {
      expect(
        cambiata(voce('p', 'Palestra', importo: 4800)),
        "Da € 45,00 a € 48,00 dal 5 febbraio. Le spese già registrate restano com'erano.",
      );
    });

    test('un prezzo cambiato due volte prima che arrivi: quello di adesso è ancora il primo', () {
      final cambiato = voce(
        'p',
        'Palestra',
        importo: 4800,
        prossima: DateTime(2027, 2, 5),
        variazione: (dal: DateTime(2027, 2, 5), prima: 4500, dopo: 4800),
      );
      expect(cambiata(voce('p', 'Palestra', importo: 5000), prima: cambiato), startsWith('Da € 45,00 a € 50,00'));
      expect(cambiata(voce('p', 'Palestra', importo: 4500), prima: cambiato), startsWith('Si registra da sola'));
    });

    test('la prossima è quella del server, che sa se oggi è già registrata', () {
      final oggiFatta = voce('p', 'Palestra', inizio: DateTime(2026, 1, 16), prossima: DateTime(2027, 2, 16));
      expect(cambiata(oggiFatta, prima: oggiFatta), contains('la prossima volta il 16 febbraio'));
      // cambiando ogni quanto, oggi non si rifà
      final settimane = voce(
        'p',
        'Palestra',
        inizio: DateTime(2026, 1, 16),
        cadenza: const Cadenza(1, Unita.settimana),
      );
      expect(cambiata(settimane, prima: oggiFatta), contains('la prossima volta il 22 gennaio'));
      // e se cade oggi per la prima volta, sì
      final sabati = voce('p', 'Palestra', inizio: DateTime(2027, 1, 2), cadenza: const Cadenza(1, Unita.settimana));
      expect(cambiata(sabati), 'Si registra da sola ogni sabato, la prossima volta oggi.');
    });

    test('da fissa a variabile e il contrario', () {
      expect(
        cambiata(voce('p', 'Palestra', variabile: true)),
        "Scade il 5 di ogni mese, la prossima volta il 5 febbraio. L'importo te lo chiedo una settimana prima.",
      );
      expect(
        cambiata(com, prima: voce('p', 'Palestra', variabile: true, prossima: DateTime(2027, 2, 5))),
        'Si registra da sola il 5 di ogni mese, la prossima volta il 5 febbraio.',
      );
    });

    test('con una fine già passata è finita, e riaperta riparte', () {
      expect(cambiata(voce('p', 'Palestra', fine: DateTime(2027, 1, 20))), startsWith('Finisce qui'));
      final finita = voce('p', 'Palestra', fine: DateTime(2026, 6, 10));
      expect(
        cambiata(voce('p', 'Palestra'), prima: finita),
        'Si registra da sola il 5 di ogni mese, la prossima volta il 5 febbraio.',
      );
    });
  });

  test('le frasi restano corte abbastanza da leggersi sopra il pulsante', () {
    final caso = Random(1);
    var lunga = '';
    for (var i = 0; i < 3000; i++) {
      final inizio = DateTime(2025, 1, 1 + caso.nextInt(1000));
      final v = voce(
        'x',
        'X',
        variabile: caso.nextBool(),
        cadenza: Cadenza(1 + caso.nextInt(60), Unita.values[caso.nextInt(3)]),
        inizio: inizio,
        fine: caso.nextBool() ? DateTime(2027, 1, 1 + caso.nextInt(3000)) : null,
      );
      final frase = piana(cheSuccede(v, oggi: oggi));
      expect(frase, allOf(endsWith('.'), isNot(contains('..')), isNot(contains('null'))));
      if (frase.length > lunga.length) lunga = frase;
    }
    expect(lunga.length, lessThan(240), reason: lunga);
  });

  test('V7 · di quanto è cambiato il prezzo', () {
    String dice(int prima, int dopo, [DateTime? dal]) =>
        cambioDiPrezzo((dal: dal ?? DateTime(2026, 11, 22), prima: prima, dopo: dopo), oggi);
    expect(dice(1199, 1399), 'Da novembre costa 2 euro in più');
    expect(dice(1399, 1299), 'Da novembre costa 1 euro in meno');
    expect(dice(1199, 1349), 'Da novembre costa 1,50 euro in più');
    expect(dice(1199, 1249), 'Da novembre costa 50 centesimi in più');
    expect(dice(1199, 1200), 'Da novembre costa 1 centesimo in più');
    expect(dice(100000, 250000), 'Da novembre costa 1.500 euro in più');
    // questo mese, o più avanti: conta il giorno
    expect(dice(1199, 1399, DateTime(2027, 1, 22)), 'Dal 22 gennaio costa 2 euro in più');
    expect(dice(1199, 1399, DateTime(2027, 1, 8)), "Dall'8 gennaio costa 2 euro in più");
    expect(dice(1199, 1399, oggi), 'Da oggi costa 2 euro in più');
  });

  test('V8 e V3 · quando scade e quanto manca', () {
    expect(quandoScade(DateTime(2027, 1, 20), oggi), 'scade il 20');
    expect(quandoScade(DateTime(2027, 1, 18), oggi), 'scade il 18');
    expect(quandoScade(DateTime(2027, 1, 17), oggi), 'scade domani');
    expect(quandoScade(oggi, oggi), 'scade oggi');
    expect(quandoScade(DateTime(2027, 1, 15), oggi), 'scaduta ieri');
    expect(quandoScade(DateTime(2027, 1, 8), oggi), "scaduta l'8");
    expect(quandoScade(DateTime(2026, 12, 28), oggi), 'scaduta il 28 dicembre');
    expect(quandoScade(DateTime(2027, 2, 1), DateTime(2027, 1, 28)), 'scade il 1° febbraio');
    expect(giorniRimasti(DateTime(2027, 2, 1), oggi), '16 giorni');
    expect(giorniRimasti(DateTime(2027, 1, 17), oggi), '1 giorno');
    expect(giorniRimasti(oggi, oggi), 'oggi');
    expect(ilDi(DateTime(2027, 1, 15), oggi), 'ieri');
    expect(delDi(DateTime(2027, 1, 20), oggi), 'del 20 gennaio');
    expect(alDi(DateTime(2028, 3, 8), oggi), "all'8 marzo 2028");
  });

  test('ogni quanto', () {
    expect(ogniQuanto(Cadenza.mensile), 'Ogni mese');
    expect(ogniQuanto(const Cadenza(2, Unita.settimana)), 'Ogni 2 settimane');
    expect(ogniQuanto(const Cadenza(1, Unita.anno)), 'Ogni anno');
  });
}
