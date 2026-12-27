import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/comune/deposito.dart';
import 'package:quaderno_app/comune/deposito_altrove.dart';
import 'package:quaderno_app/comune/giorno.dart';

import 'deposito_prove.dart';

void main() {
  final solo = DepositoMemoria();
  group('in memoria', () => proveDeposito(() => solo));

  test('le chiavi di due account non si toccano, nemmeno se una email comincia come l\'altra', () {
    final uno = Chiavi('a@b.it'), due = Chiavi('a@b.item'), strana = Chiavi('a@b.it/coda');
    for (final altra in [due, strana]) {
      for (final k in [altra.avvio, altra.inCoda('x'), altra.mese(const AnnoMese(2027, 1))]) {
        expect(k.startsWith(uno.tutte), isFalse, reason: k);
      }
    }
    expect(uno.inCoda('x').startsWith(uno.coda), isTrue);
    expect(uno.mese(const AnnoMese(2027, 1)), endsWith('mese/2027-01'));
    expect(uno.avvio.startsWith(uno.coda), isFalse);
  });
}
