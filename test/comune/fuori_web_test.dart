// Aprire un sito, un numero o un'email fuori da Carta. Come deposito_web_test.dart, su Windows parte solo da una copia del
// progetto con questo file direttamente in test/.
@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:carta/comune/fuori.dart';
import 'package:carta/comune/fuori_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

@JS('HTMLAnchorElement.prototype.click')
external set _premi(JSFunction funzione);

void main() {
  test('un sito va in un\'altra scheda, un numero e un\'email all\'app che ci pensa', () {
    final aperti = <(String, String, String)>[];
    _premi = ((web.HTMLAnchorElement a) => aperti.add((a.href, a.target, a.rel))).toJSCaptureThis;
    for (final scritto in ['www.esempio.it/aiuto', '800 123 456', 'aiuto@esempio.it']) {
      apriFuori(indirizzoDi(scritto)!);
    }
    expect(aperti, [
      ('https://www.esempio.it/aiuto', '_blank', 'noopener noreferrer'),
      ('tel:800123456', '', 'noopener noreferrer'),
      ('mailto:aiuto@esempio.it', '', 'noopener noreferrer'),
    ]);
  });
}
