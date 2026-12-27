// Nel browser vero: flutter test --platform chrome. Su Windows parte solo da una copia del progetto, come dice
// deposito_web_test.dart. «Condividi» del sistema qui si finge: aprirebbe una finestra che nessuno può chiudere.
@TestOn('browser')
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:carta/comune/condividi_web.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

@JS('Object.defineProperty')
external void _definisci(JSObject oggetto, String nome, JSObject come);

/// Mette [valore] al posto di quello del browser, fino alla fine della prova.
void fingi(JSObject oggetto, String nome, JSAny? valore) {
  _definisci(oggetto, nome, {'value': valore, 'configurable': true}.jsify()! as JSObject);
  addTearDown(() => oggetto.delete(nome.toJS));
}

final byte = Uint8List.fromList(utf8.encode('PK però'));

Future<String> contenuto(web.Blob blob) async => (await blob.text().toDart).toDart;

void main() {
  late List<web.File> condivisi;
  late List<(String nome, String indirizzo)> scaricati;
  late String? Function() rifiuto;

  setUp(() {
    condivisi = [];
    scaricati = [];
    rifiuto = () => null;
    // Un collegamento premuto da qui farebbe scaricare davvero: si guarda solo che cosa scaricherebbe
    final prototipo = (globalContext['HTMLAnchorElement']! as JSObject)['prototype']! as JSObject;
    fingi(
      prototipo,
      'click',
      ((web.HTMLAnchorElement a) {
        scaricati.add((a.download, a.href));
      }).toJSCaptureThis,
    );
  });

  void fingiCondividi({bool sa = true}) {
    fingi(web.window.navigator, 'canShare', ((web.ShareData _) => sa).toJS);
    fingi(
      web.window.navigator,
      'share',
      ((web.ShareData dati) {
        condivisi.addAll(dati.files.toDart);
        final nome = rifiuto();
        return nome == null
            ? Future<void>.value().toJS
            : (globalContext['Promise']! as JSObject).callMethod('reject'.toJS, web.DOMException('no', nome));
      }).toJS,
    );
  }

  void sul(TargetPlatform quale) {
    debugDefaultTargetPlatformOverride = quale;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  test('sul telefono si apre «Condividi», con il file, il suo nome e il suo tipo', () async {
    sul(TargetPlatform.iOS);
    fingiCondividi();
    await condividi(byte, 'Bagno - documenti.zip', 'application/zip');
    expect((condivisi.single.name, condivisi.single.type), ('Bagno - documenti.zip', 'application/zip'));
    expect(await contenuto(condivisi.single), 'PK però');
    expect(scaricati, isEmpty);
  });

  test('chiudere il foglio senza scegliere non è un errore', () async {
    sul(TargetPlatform.iOS);
    fingiCondividi();
    rifiuto = () => 'AbortError';
    await condividi(byte, 'a.zip', 'application/zip');
    expect(scaricati, isEmpty);
  });

  test('se è passato troppo tempo dal tocco Safari dice di no, e chi chiama lo sa', () async {
    sul(TargetPlatform.iOS);
    fingiCondividi();
    rifiuto = () => 'NotAllowedError';
    await expectLater(condividi(byte, 'a.zip', 'application/zip'), throwsA(anything));
  });

  for (final (quando, sa) in [('non sa condividere quel file', false), ('non sa condividere niente', null)]) {
    test('se il telefono $quando, lo scarica', () async {
      sul(TargetPlatform.android);
      if (sa != null) {
        fingiCondividi(sa: sa);
      } else {
        fingi(web.window.navigator, 'canShare', null);
      }
      await condividi(byte, 'a.zip', 'application/zip');
      expect(condivisi, isEmpty);
      expect(scaricati.single.$1, 'a.zip');
    });
  }

  test('sul computer si scarica, anche se il browser saprebbe condividere', () async {
    sul(TargetPlatform.windows);
    fingiCondividi();
    await condividi(byte, 'Carta 2027-01-16.zip', 'application/zip');
    expect(condivisi, isEmpty);
    final (nome, indirizzo) = scaricati.single;
    expect((nome, indirizzo.startsWith('blob:')), ('Carta 2027-01-16.zip', true));
    // il collegamento vale ancora: il browser comincia a leggerlo dopo
    final letto = await web.window.fetch(indirizzo.toJS).toDart;
    expect(await contenuto(await letto.blob().toDart), 'PK però');
  });
}
