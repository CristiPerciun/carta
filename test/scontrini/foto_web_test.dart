// Quattro pezzi da un megabyte e mezzo nel deposito del browser vero. Come test/comune/deposito_web_test.dart, su Windows
// parte solo da una copia del progetto con questo file direttamente in test/.
@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:carta/comune/deposito.dart';
import 'package:carta/comune/deposito_web.dart';
import 'package:carta/scontrini/coda_foto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

double ora() => web.window.performance.now();

/// Quanto ci ha messo [fai], e quanto è rimasta ferma la pagina nel frattempo, in millesimi di secondo.
Future<(T, int, int)> misura<T>(Future<T> Function() fai) async {
  final da = ora();
  var peggio = 0.0, ultimo = da;
  final battito = Timer.periodic(const Duration(milliseconds: 4), (_) {
    peggio = max(peggio, ora() - ultimo);
    ultimo = ora();
  });
  final esito = await fai();
  final quanto = ora() - da;
  await Future<void>.delayed(const Duration(milliseconds: 20));
  battito.cancel();
  return (esito, quanto.round(), peggio.round());
}

void main() {
  test('C7: quattro pezzi da 1,5 MB si scrivono e si rileggono in fretta, e le spese non li aspettano', () async {
    final caso = Random(7), chiavi = ChiaviFoto('prova@esempio.it');
    final pezzi = [for (var i = 0; i < 4; i++) Uint8List.fromList(List.generate(1500000, (_) => caso.nextInt(256)))];
    final d = DepositoWeb(nome: 'foto-prove'), altra = DepositoWeb(nome: 'foto-prove');
    await altra.leggi('x'); // già aperto, come nell'app

    late int spesa;
    final (_, scritti, ferma) = await misura(() async {
      final foto = d.scrivi({
        chiavi.testa('a'): '{}',
        for (final (i, p) in pezzi.indexed) chiavi.pezzo('a', i + 1): base64Encode(p),
      });
      final da = ora();
      await altra.scrivi({'spesa': '{"importo": 320}'});
      spesa = (ora() - da).round();
      await foto;
    });
    final (teste, tTeste, _) = await misura(() => d.leggi(chiavi.teste));
    expect(teste.keys, [chiavi.testa('a')], reason: 'l\'elenco non si porta dietro le foto');
    final (terzo, tPezzo, fermaPezzo) = await misura(() async {
      final voci = await d.leggi(chiavi.pezzo('a', 3));
      return base64Decode(voci.values.single);
    });
    expect(terzo, pezzi[2]);
    final (_, tolti, _) = await misura(() => d.scrivi({for (var n = 1; n <= 4; n++) chiavi.pezzo('a', n): null}));
    expect(await d.leggi('foto/'), hasLength(1));
    // ignore: avoid_print
    print(
      'scritti in $scritti ms (pagina ferma $ferma), una spesa intanto in $spesa ms, elenco $tTeste ms, '
      'un pezzo riletto in $tPezzo ms (ferma $fermaPezzo), tolti in $tolti ms',
    );
    // Il deposito rinuncia dopo cinque secondi: su un telefono dieci volte più lento di questo PC ci si sta ancora
    expect(scritti, lessThan(1500));
  });
}
