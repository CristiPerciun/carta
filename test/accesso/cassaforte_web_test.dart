// Nel browser vero: come si fa partire è scritto in test/comune/deposito_web_test.dart.
@TestOn('browser')
library;

import 'package:carta/accesso/cassaforte_web.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quello che si chiude si riapre anche dopo aver chiuso e riaperto l\'app', () async {
    final chiuso = await CassaforteWeb(nome: 'prova-a').chiudi('Però che password! €');
    expect(chiuso, isNot(contains('password')));
    expect(await CassaforteWeb(nome: 'prova-a').apri(chiuso), 'Però che password! €');
  });

  test('la stessa password chiusa due volte dà due testi diversi', () async {
    final c = CassaforteWeb(nome: 'prova-b');
    expect(await c.chiudi('uguale'), isNot(await c.chiudi('uguale')));
  });

  test('con un\'altra chiave, senza chiave o con un testo rovinato non si apre, e non si rompe niente', () async {
    final chiuso = await CassaforteWeb(nome: 'prova-c').chiudi('segreta');
    expect(await CassaforteWeb(nome: 'mai-usata').apri(chiuso), isNull);
    final altra = CassaforteWeb(nome: 'prova-d');
    await altra.chiudi('x');
    expect(await altra.apri(chiuso), isNull);
    for (final rotto in ['', 'x', 'a.b.c', '${chiuso}A', chiuso.replaceRange(20, 24, 'AAAA')]) {
      expect(await CassaforteWeb(nome: 'prova-c').apri(rotto), isNull, reason: rotto);
    }
  });
}
