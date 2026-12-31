// Le foto nel browser vero, grandi come quelle di un iPhone e con la posizione dentro. Come deposito_web_test.dart, su
// Windows parte solo da una copia del progetto con questo file direttamente in test/.
@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:carta/comune/file.dart';
import 'package:carta/comune/file_web.dart';
import 'package:carta/comune/ritaglio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

const rosso = '#d02020', verde = '#20a040', blu = '#2040d0', bianco = '#ffffff';

/// Un angolo per colore: rosso, verde, blu, bianco, dal primo in alto a sinistra girando come un orologio. In mezzo un
/// po' di rumore, se no peserebbe niente.
Future<Uint8List> disegna(int largo, int alto, {String tipo = 'image/jpeg', bool trasparente = false}) async {
  final tela = web.HTMLCanvasElement()
    ..width = largo
    ..height = alto;
  final penna = tela.getContext('2d')! as web.CanvasRenderingContext2D;
  final mezzo = largo / 2, meta = alto / 2;
  if (!trasparente) {
    for (final (i, colore) in [rosso, verde, blu, bianco].indexed) {
      penna
        ..fillStyle = colore.toJS
        ..fillRect(i == 1 || i == 2 ? mezzo : 0, i > 1 ? meta : 0, mezzo, meta);
    }
    final caso = Random(1);
    for (var i = 0; i < 4000; i++) {
      penna
        ..fillStyle = 'rgba(${caso.nextInt(255)}, ${caso.nextInt(255)}, 90, .5)'.toJS
        ..fillRect(largo * (.3 + .4 * caso.nextDouble()), alto * (.3 + .4 * caso.nextDouble()), largo / 90, alto / 90);
    }
  }
  final fatta = Completer<web.Blob>();
  tela.toBlob(((web.Blob b) => fatta.complete(b)).toJS, tipo, .92.toJS);
  final byte = (await (await fatta.future).arrayBuffer().toDart).toDart.asUint8List();
  tela
    ..width = 0
    ..height = 0;
  return byte;
}

const giallo = '#d0a010';

/// Uno scontrino lungo il doppio di quanto è largo, storto di 7 gradi su un tavolo scuro. Vicino a ogni angolo ha un
/// segno colorato.
Future<Uint8List> scontrinoSulTavolo(int largo, int alto, {bool vuoto = false}) async {
  final tela = web.HTMLCanvasElement()
    ..width = largo
    ..height = alto;
  final penna = tela.getContext('2d')! as web.CanvasRenderingContext2D, k = alto / 3024;
  void riempi(String colore, double x, double y, double w, double h) => penna
    ..fillStyle = colore.toJS
    ..fillRect(x, y, w, h);
  riempi('#3b2a20', 0, 0, largo.toDouble(), alto.toDouble());
  final caso = Random(3);
  for (var i = 0; i < 3000; i++) {
    final chiaro = caso.nextInt(40);
    riempi('rgba(${60 + chiaro}, ${44 + chiaro}, 34, .3)', largo * caso.nextDouble(), alto * caso.nextDouble(), 9, 3);
  }
  penna
    ..translate(largo / 2, alto / 2)
    ..rotate(7 * pi / 180)
    ..scale(k, k);
  if (!vuoto) riempi('#f6f4ee', -620, -1240, 1240, 2480);
  for (var y = -1000.0; y < 1000 && !vuoto; y += 62) {
    for (var x = -540.0; x < 500; x += 40) {
      if (caso.nextInt(4) > 0) riempi('#2b2826', x, y, 26, 30);
    }
  }
  const segni = [(rosso, -610, -1230), (verde, 390, -1230), (blu, 390, 1030), (giallo, -610, 1030)];
  for (final (colore, x, y) in vuoto ? const <(String, int, int)>[] : segni) {
    riempi(colore, x.toDouble(), y.toDouble(), 220, 200);
  }
  final fatta = Completer<web.Blob>();
  tela.toBlob(((web.Blob b) => fatta.complete(b)).toJS, 'image/jpeg', .92.toJS);
  final byte = (await (await fatta.future).arrayBuffer().toDart).toDart.asUint8List();
  tela
    ..width = 0
    ..height = 0;
  return byte;
}

const modello = 'iPhone finto';

/// Aggiunge a un JPEG quello che ci mette un telefono: com'era girato, il modello, e dove si era.
Uint8List conDati(Uint8List jpeg, {required int giro}) {
  final tiff = BytesBuilder();
  void due(int n) => tiff.add([n & 255, n >> 8]);
  void quattro(int n) => tiff.add([n & 255, n >> 8 & 255, n >> 16 & 255, n >> 24 & 255]);
  void voce(int nome, int tipo, int quanti, int valore) {
    due(nome);
    due(tipo);
    quattro(quanti);
    quattro(valore);
  }

  tiff.add(ascii.encode('II'));
  due(42);
  quattro(8);
  due(3); // tre voci: modello, giro, dove
  final dopo = 8 + 2 + 3 * 12 + 4;
  voce(0x0110, 2, modello.length + 1, dopo);
  voce(0x0112, 3, 1, giro);
  voce(0x8825, 4, 1, dopo + modello.length + 1);
  quattro(0);
  tiff.add([...ascii.encode(modello), 0]);
  final posizione = dopo + modello.length + 1, numeri = posizione + 2 + 4 * 12 + 4;
  due(4);
  voce(1, 2, 2, 'N'.codeUnitAt(0));
  voce(2, 5, 3, numeri);
  voce(3, 2, 2, 'E'.codeUnitAt(0));
  voce(4, 5, 3, numeri + 24);
  quattro(0);
  for (final n in [44, 48, 5, 10, 19, 41]) {
    quattro(n);
    quattro(1);
  }
  final corpo = [...ascii.encode('Exif'), 0, 0, ...tiff.takeBytes()];
  return Uint8List.fromList([
    ...jpeg.take(2), 0xFF, 0xE1, corpo.length + 2 >> 8, corpo.length + 2 & 255, ...corpo, ...jpeg.skip(2), //
  ]);
}

web.File file(List<int> byte, String nome, String tipo) =>
    web.File([Uint8List.fromList(byte).toJS].toJS, nome, web.FilePropertyBag(type: tipo));

/// Misure e angoli di una foto pronta, sempre girando come un orologio.
Future<(int, int, List<String>)> guarda(Uint8List jpeg) async {
  final foto = web.HTMLImageElement()
    ..src = web.URL.createObjectURL(web.Blob([jpeg.toJS].toJS, web.BlobPropertyBag(type: 'image/jpeg')));
  await foto.decode().toDart;
  final largo = foto.naturalWidth, alto = foto.naturalHeight;
  final tela = web.HTMLCanvasElement()
    ..width = largo
    ..height = alto;
  final penna = (tela.getContext('2d')! as web.CanvasRenderingContext2D)..drawImage(foto, 0, 0);
  String colore(int x, int y) {
    final p = penna.getImageData(x, y, 1, 1).data.toDart;
    int lontano(String c) =>
        [for (var i = 0; i < 3; i++) (int.parse(c.substring(1 + i * 2, 3 + i * 2), radix: 16) - p[i]).abs()]
            .reduce((a, b) => a + b);
    return [rosso, verde, blu, bianco, giallo].reduce((a, b) => lontano(a) <= lontano(b) ? a : b);
  }

  final (x, y) = (largo ~/ 12, alto ~/ 12);
  return (largo, alto, [colore(x, y), colore(largo - x, y), colore(largo - x, alto - y), colore(x, alto - y)]);
}

bool contiene(Uint8List byte, String che) => latin1.decode(byte).contains(che);

/// Quanto è rimasta ferma al massimo la pagina mentre [fai] lavorava, in millesimi di secondo.
Future<(T, int)> fermandoPoco<T>(Future<T> Function() fai) async {
  var peggio = 0.0, ultimo = web.window.performance.now();
  final battito = Timer.periodic(const Duration(milliseconds: 4), (_) {
    final adesso = web.window.performance.now();
    peggio = max(peggio, adesso - ultimo);
    ultimo = adesso;
  });
  final esito = await fai();
  await Future<void>.delayed(const Duration(milliseconds: 20));
  battito.cancel();
  return (esito, peggio.round());
}

Matcher rifiutato(String frase) => throwsA(isA<ErroreFile>().having((e) => e.messaggio, 'frase', contains(frase)));

web.HTMLInputElement? get campo => web.document.querySelector('input[type=file]') as web.HTMLInputElement?;

void main() {
  group('R3: una foto', () {
    test('da 48 megapixel, girata e con la posizione, diventa dritta, piccola e senza dati', () async {
      final originale = conDati(await disegna(8064, 6048), giro: 6);
      expect(contiene(originale, modello), isTrue);
      final (pronta, ferma) = await fermandoPoco(() => prepara(file(originale, 'IMG_0412.jpeg', 'image/jpeg')));
      final (largo, alto, angoli) = await guarda(pronta.byte);
      expect((largo, alto), (1932, 2576));
      // scattata con il telefono in piedi: il primo angolo del sensore è quello in alto a destra
      expect(angoli, [bianco, rosso, verde, blu]);
      for (final traccia in [modello, 'Exif', 'GPS', 'http://ns.adobe.com']) {
        expect(contiene(pronta.byte, traccia), isFalse, reason: traccia);
      }
      expect((pronta.nome, pronta.tipo), ('IMG_0412.jpeg', 'image/jpeg'));
      expect(pronta.byte.length, lessThan(3 << 20));
      // ignore: avoid_print
      print('48 megapixel, ${originale.length} byte → ${pronta.byte.length}; la pagina è rimasta ferma $ferma ms');
      expect(ferma, lessThan(600));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('comunque sia girata viene dritta', () async {
      final dritta = await disegna(1200, 900);
      const attesi = {
        1: [rosso, verde, blu, bianco],
        2: [verde, rosso, bianco, blu],
        3: [blu, bianco, rosso, verde],
        4: [bianco, blu, verde, rosso],
        5: [rosso, bianco, blu, verde],
        6: [bianco, rosso, verde, blu],
        7: [blu, verde, rosso, bianco],
        8: [verde, blu, bianco, rosso],
      };
      for (final MapEntry(key: giro, value: angoli) in attesi.entries) {
        final pronta = await prepara(file(conDati(dritta, giro: giro), 'a.jpg', 'image/jpeg'));
        final (largo, alto, visti) = await guarda(pronta.byte);
        expect((largo, alto), giro < 5 ? (1200, 900) : (900, 1200), reason: 'giro $giro');
        expect(visti, angoli, reason: 'giro $giro');
      }
    });

    test('piccola non si ingrandisce, e quello che era trasparente diventa bianco', () async {
      final pronta = await prepara(
        file(await disegna(640, 480, tipo: 'image/png', trasparente: true), 'schermo.png', 'image/png'),
      );
      final (largo, alto, angoli) = await guarda(pronta.byte);
      expect((largo, alto), (640, 480));
      expect(angoli.toSet(), {bianco});
      expect(pronta.tipo, 'image/jpeg');
    });

    test('dodici di fila, come chi fotografa una pila di scontrini, non esauriscono la memoria', () async {
      final originale = conDati(await disegna(4032, 3024), giro: 6);
      for (var i = 0; i < 12; i++) {
        final (largo, alto, _) = await guarda((await prepara(file(originale, '$i.jpg', 'image/jpeg'))).byte);
        expect((largo, alto), (1932, 2576), reason: '$i');
      }
      expect(web.document.querySelectorAll('canvas, input[type=file]').length, 0);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('R20: di uno scontrino resta solo lui', () {
    test('storto su un tavolo, in una foto da 12 megapixel girata: dritto, intero, e dall\'originale', () async {
      final originale = conDati(await scontrinoSulTavolo(4032, 3024), giro: 1);
      final (pronta, ferma) = await fermandoPoco(
        () => prepara(file(originale, 'IMG_1.jpeg', 'image/jpeg'), scontrino: true),
      );
      final taglio = pronta.taglio!;
      final (largo, alto, segni) = await guarda(pronta.byte);
      expect(taglio.esito, EsitoTaglio.bene);
      // Ogni segno sta nel suo angolo, girando come un orologio: niente è rimasto fuori, e niente è storto
      expect(segni, [rosso, verde, blu, giallo]);
      expect(alto / largo, closeTo(2, .06), reason: 'lungo il doppio di quanto è largo');
      expect(alto, greaterThan(2300), reason: 'dalla foto rimpicciolita sarebbero 1500 punti');
      expect(contiene(pronta.byte, 'Exif'), isFalse);
      // ignore: avoid_print
      print('scontrino $largo×$alto, ${pronta.byte.length} byte; la pagina è rimasta ferma $ferma ms');
      // Qui il codice non è ottimizzato: compilato come nell'app la pagina sta ferma venti volte meno
      expect(ferma, lessThan(3000));

      final (_, interaAlta, _) = await guarda(taglio.intera);
      expect(interaAlta, 1050);
      expect(taglio.forma, closeTo(4 / 3, .001));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('si taglia di nuovo dove si dice, e tutta la foto è tutta la foto', () async {
      final originale = await scontrinoSulTavolo(4032, 3024);
      final pronta = await prepara(file(originale, 'a.jpg', 'image/jpeg'), scontrino: true);
      final meta = await pronta.taglio!.rifai(const Angoli([Offset(.5, 0), Offset(1, 0), Offset(1, 1), Offset(.5, 1)]));
      final (largo, alto, _) = await guarda(meta.byte);
      expect((largo, alto), (1717, 2576));
      expect((meta.taglio!.esito, meta.taglio!.angoli.punti.first), (EsitoTaglio.aMano, const Offset(.5, 0)));
      final (tutta, _, _) = await guarda((await meta.taglio!.rifai(Angoli.interi)).byte);
      expect(tutta, 2576);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('con il telefono in piedi il sensore scrive la foto di lato: il taglio segue la foto come si vede', () async {
      final originale = conDati(await disegna(4032, 3024), giro: 6);
      final pronta = await prepara(file(originale, 'IMG_2.jpeg', 'image/jpeg'), scontrino: true);
      expect(pronta.taglio!.forma, closeTo(3 / 4, .001));
      const inAltoADestra = Angoli([Offset(.6, 0), Offset(1, 0), Offset(1, .3), Offset(.6, .3)]);
      final (largo, alto, segni) = await guarda((await pronta.taglio!.rifai(inAltoADestra)).byte);
      expect((largo, alto), (1210, 1210));
      expect(segni, List.filled(4, rosso));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('se non c\'è uno scontrino la foto resta intera, e i documenti non si tagliano', () async {
      final tavolo = await scontrinoSulTavolo(1200, 900, vuoto: true);
      final senza = await prepara(file(tavolo, 'a.jpg', 'image/jpeg'), scontrino: true);
      expect(senza.taglio!.esito, EsitoTaglio.intera);
      final (largo, alto, _) = await guarda(senza.byte);
      expect((largo, alto), (1200, 900));
      expect((await prepara(file(await scontrinoSulTavolo(1200, 900), 'a.jpg', 'image/jpeg'))).taglio, isNull);
    });
  });

  group('R4: quello che non va si dice subito', () {
    test('un PDF resta com\'è, fino a 10 MB', () async {
      final pdf = [...ascii.encode('%PDF-1.7\n'), for (var i = 0; i < 5000; i++) i & 255, ...ascii.encode('%%EOF\n')];
      final scelto = await prepara(file(pdf, 'fattura 12.pdf', 'application/pdf'));
      expect(scelto.byte, pdf);
      expect((scelto.nome, scelto.tipo), ('fattura 12.pdf', 'application/pdf'));

      final giusto = Uint8List(pesoMassimo)
        ..setAll(0, ascii.encode('%PDF-1.7'))
        ..setAll(pesoMassimo - 6, ascii.encode('%%EOF\n'));
      expect((await prepara(file(giusto, 'g.pdf', 'application/pdf'))).byte, hasLength(pesoMassimo));
      final troppo = Uint8List(pesoMassimo + 1)..setAll(0, ascii.encode('%PDF-1.7'));
      await expectLater(prepara(file(troppo, 't.pdf', 'application/pdf')), rifiutato('pesa 11 MB'));
      // Il libretto di una garanzia può pesare di più
      final libretto = Uint8List(pesoMassimo + 1)
        ..setAll(0, ascii.encode('%PDF-1.7'))
        ..setAll(pesoMassimo - 5, ascii.encode('%%EOF\n'));
      expect(
        (await prepara(file(libretto, 'l.pdf', 'application/pdf'), massimo: pesoLibretto)).byte,
        hasLength(pesoMassimo + 1),
      );
      final enorme = Uint8List(pesoLibretto + 1)..setAll(0, ascii.encode('%PDF-1.7'));
      await expectLater(
        prepara(file(enorme, 'e.pdf', 'application/pdf'), massimo: pesoLibretto),
        rifiutato('al massimo 25'),
      );
      await expectLater(prepara(file(pdf.take(4000).toList(), 'm.pdf', 'application/pdf')), rifiutato('incompleto'));
    });

    test('né foto né PDF, vuoto, rovinato, HEIC dove non si apre', () async {
      await expectLater(
        prepara(file(utf8.encode('ciao'), 'a.txt', 'text/plain')),
        rifiutato('non è una foto né un PDF'),
      );
      await expectLater(
        prepara(file(utf8.encode('ciao'), 'a.pdf', 'application/pdf')),
        rifiutato('non è una foto né un'),
      );
      await expectLater(prepara(file(const [], 'a.jpg', 'image/jpeg')), rifiutato('vuoto'));
      final rovinata = (await disegna(300, 200)).sublist(0, 60);
      await expectLater(prepara(file(rovinata, 'a.jpg', 'image/jpeg')), rifiutato('forse il file è rovinato'));
      final heic = [0, 0, 0, 24, ...ascii.encode('ftypheic'), 0, 0, 0, 0, ...ascii.encode('mif1heic')];
      await expectLater(prepara(file(heic, 'IMG_1.HEIC', 'image/heic')), rifiutato('HEIC'));
    });
  });

  group('la scelta', () {
    test('annullata è null, e nella pagina non resta niente', () async {
      final scelta = prendiFile(fotocamera: true);
      expect((campo!.accept, campo!.getAttribute('capture')), ('image/*', 'environment'));
      campo!.dispatchEvent(web.Event('cancel'));
      expect(await scelta, isNull);
      expect(campo, isNull);
    });

    test('scelto un file lo prepara; senza fotocamera vanno bene anche i PDF', () async {
      final scelta = prendiFile();
      expect((campo!.accept, campo!.getAttribute('capture')), ('image/*,application/pdf', null));
      final dati = web.DataTransfer()..items.add(file(await disegna(640, 480), 'foto.jpg', 'image/jpeg') as JSAny);
      campo!
        ..files = dati.files
        ..dispatchEvent(web.Event('change'));
      expect((await scelta)!.nome, 'foto.jpg');
      expect(campo, isNull);
    });

    test('se la prima non risponde più, la seconda la chiude', () async {
      final prima = prendiFile(), seconda = prendiFile();
      expect(await prima, isNull);
      expect(web.document.querySelectorAll('input[type=file]').length, 1);
      campo!.dispatchEvent(web.Event('cancel'));
      expect(await seconda, isNull);
    });
  });
}
