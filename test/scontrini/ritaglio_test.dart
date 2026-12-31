// Il taglio dello scontrino: dove lo cerca (lib/comune/ritaglio_ricerca.dart) e come lo raddrizza
// (lib/comune/ritaglio.dart). Le foto sono finte, così di ognuna si sa dove sta davvero la carta.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:carta/comune/ritaglio.dart';
import 'package:carta/comune/ritaglio_ricerca.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fotografie.dart';

/// Come è andata su una foto: quanto resta fuori delle scritte, in centesimi del lato lungo (meno di zero: niente), e
/// quanto è grande il taglio rispetto alla carta.
Future<({Foglio foglio, double fuori, double grande})> taglia(Fotografia f) async {
  final (rgba, w, h) = f.piccola(latoRicerca);
  final foglio = await cercaFoglio(rgba, w, h);
  final q = (foglio.trovato ? foglio.angoli : Angoli.interi).su(f.largo, f.alto);
  var fuori = double.negativeInfinity;
  for (var p in f.scritte) {
    p = Offset(
      p.dx.clamp(0, f.largo).toDouble(),
      p.dy.clamp(0, f.alto).toDouble(),
    ); // quello che non è nella foto non si perde
    for (var i = 0; i < 4; i++) {
      final a = q[i], l = q[(i + 1) % 4] - a;
      fuori = max(fuori, -(l.dx * (p.dy - a.dy) - l.dy * (p.dx - a.dx)) / l.distance);
    }
  }
  return (foglio: foglio, fuori: fuori / max(f.largo, f.alto) * 100, grande: _area(q) / _area(f.carta));
}

double _area(List<Offset> p) {
  var s = 0.0;
  for (var i = 0; i < p.length; i++) {
    final a = p[i], b = p[(i + 1) % p.length];
    s += a.dx * b.dy - a.dy * b.dx;
  }
  return s.abs() / 2;
}

void main() {
  group('R20: della foto resta solo lo scontrino', () {
    const tranquilli = [Sfondo.tavoloScuro, Sfondo.legno, Sfondo.legnoChiaro, Sfondo.tessuto, Sfondo.inMano];

    for (final sfondo in tranquilli) {
      test('intero e senza tavolo intorno: ${sfondo.name}', () async {
        for (var seme = 0; seme < 3; seme++) {
          final t = await taglia(await fotografa(sfondo, seme));
          expect(t.foglio.trovato, isTrue, reason: 'seme $seme');
          expect(t.fuori, lessThan(.2), reason: 'seme $seme');
          expect(t.grande, inInclusiveRange(.97, 1.16), reason: 'seme $seme');
        }
      });
    }

    test('una riga tratteggiata, una piega e un\'ombra non sono il suo bordo', () async {
      for (final sfondo in tranquilli) {
        final t = await taglia(await fotografa(sfondo, 5, piega: true, ombra: true, riempie: .85));
        expect(t.fuori, lessThan(.2), reason: sfondo.name);
        expect(t.grande, inInclusiveRange(.97, 1.2), reason: sfondo.name);
      }
    });

    test('una fascia nera in cima, o in fondo, è ancora scontrino', () async {
      for (final sfondo in tranquilli) {
        final t = await taglia(await fotografa(sfondo, 4, fasce: true));
        expect(t.fuori, lessThan(.7), reason: sfondo.name);
      }
    });

    for (final (come, fai) in <(String, Future<Fotografia> Function(Sfondo))>[
      ('storto', (s) => fotografa(s, 1, gradi: 20)),
      ('di sbieco', (s) => fotografa(s, 0, obliqua: .13)),
      ('lunghissimo', (s) => fotografa(s, 2, lunga: 5, riempie: .94)),
      ('sbiadito e mosso', (s) => fotografa(s, 1, inchiostro: .5, mossa: 2)),
    ]) {
      test('su qualunque sfondo non si perde niente di scritto: $come', () async {
        // I limiti che si conoscono: su un tavolo bianco come lui, o su un altro foglio scritto, può mancare l'ultima riga
        const difficili = [Sfondo.tavoloBianco, Sfondo.foglioStampato];
        for (final sfondo in Sfondo.values) {
          final fuori = (await taglia(await fai(sfondo))).fuori;
          expect(fuori, lessThan(difficili.contains(sfondo) ? 1.8 : .7), reason: sfondo.name);
        }
      });
    }
  });

  group('R20: nel dubbio la foto resta intera', () {
    test('se è già tutta lo scontrino, come una scansione', () async {
      for (var seme = 0; seme < 4; seme++) {
        for (final margine in const [0.0, 45.0]) {
          final t = await taglia(await scansiona(seme, margine: margine));
          expect(t.fuori, lessThan(.2), reason: 'seme $seme, margine $margine');
        }
      }
      // E se le scritte la riempiono tutta non dice nemmeno che non lo trova
      final foglio = (await taglia(await scansiona(1))).foglio;
      expect((foglio.trovato, foglio.angoli), (true, Angoli.interi));
    });

    test('se non c\'è nessuno scontrino', () async {
      for (final sfondo in Sfondo.values) {
        // Un foglio scritto è un foglio, e un quadretto della tovaglia un po' gli somiglia
        if (sfondo == Sfondo.foglioStampato || sfondo == Sfondo.tovagliaAQuadri) continue;
        final foglio = (await taglia(await fotografaNiente(sfondo, 1))).foglio;
        expect(!foglio.trovato || foglio.angoli == Angoli.interi, isTrue, reason: sfondo.name);
      }
      final nero = Uint8List(300 * 400 * 4);
      final niente = await cercaFoglio(nero, 300, 400);
      expect((niente.angoli, niente.trovato), (Angoli.interi, false));
    });

    test('se è minuscola, o una striscia', () async {
      for (final (w, h) in const [(1, 1), (3, 2), (39, 400), (400, 7), (40, 40), (41, 400)]) {
        final caso = Random(1), punti = Uint8List.fromList([for (var i = 0; i < w * h * 4; i++) caso.nextInt(256)]);
        final foglio = await cercaFoglio(punti, w, h);
        expect(!foglio.trovato || foglio.angoli.punti.every((o) => o.isFinite), isTrue, reason: '$w×$h');
      }
    });

    test('se arriva al bordo della foto lo dice, e se ci sta tutto no', () async {
      expect((await taglia(await fotografa(Sfondo.legno, 0, riempie: 1.35))).foglio.alBordo, isTrue);
      expect((await taglia(await fotografa(Sfondo.legno, 0, riempie: .8))).foglio.alBordo, isFalse);
    });

    test('cercando lascia respirare la pagina', () async {
      final (rgba, w, h) = (await fotografa(Sfondo.legno, 0)).piccola(latoRicerca);
      var respiri = 0;
      await cercaFoglio(rgba, w, h, respiro: () async => respiri++);
      expect(respiri, greaterThanOrEqualTo(2));
    });
  });

  group('R20: raddrizzarlo', () {
    const storti = [Offset(30, 20), Offset(210, 44), Offset(190, 330), Offset(12, 300)];

    test('ogni angolo va nel suo angolo, e la prospettiva sparisce', () {
      final p = proiezione(100, 200, storti);
      for (final (i, o) in const [Offset.zero, Offset(100, 0), Offset(100, 200), Offset(0, 200)].indexed) {
        expect((proietta(p, o) - storti[i]).distance, lessThan(1e-6));
      }
      // Quello che era dritto resta dritto: il mezzo sta sulle due diagonali
      final [a, b, c, d] = storti;
      final m = proietta(p, const Offset(50, 100));
      double accanto(Offset da, Offset a) =>
          ((a - da).dx * (m - da).dy - (a - da).dy * (m - da).dx).abs() / (a - da).distance;
      expect(accanto(a, c), lessThan(1e-6));
      expect(accanto(b, d), lessThan(1e-6));
    });

    test('viene grande com\'era nella foto, e mai più del dovuto', () {
      const meta = Angoli([Offset(.25, .1), Offset(.75, .1), Offset(.75, .9), Offset(.25, .9)]);
      expect(misuraFoglio(meta, 3000, 4000, 2576), (largo: 1208, alto: 2576, scala: 2576 / 3200));
      expect(misuraFoglio(meta, 600, 800, 2576), (largo: 300, alto: 640, scala: 1.0));
    });

    test('i punti finiscono al loro posto, e fuori dalla foto è bianco', () {
      // Una foto con quattro colori, uno per quarto
      const w = 80, h = 60, colori = [Color(0xFFC02020), Color(0xFF20A040), Color(0xFF2040C0), Color(0xFF101010)];
      final foto = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        final c = colori[(i ~/ w < h ~/ 2 ? 0 : 2) + (i % w < w ~/ 2 ? 0 : 1)];
        foto.setAll(i * 4, [(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), 255]);
      }
      List<int> punto(Uint8List da, int largo, int x, int y) =>
          da.sublist((y * largo + x) * 4, (y * largo + x) * 4 + 4);

      // Tutta la foto, a pezzi: è la foto
      final uguale = Uint8List(w * h * 4), tutta = proiezione(w + .0, h + .0, Angoli.interi.su(w, h));
      for (var y = 0; y < h; y += 7) {
        stendi(foto, w, h, tutta, uguale, w, daRiga: y, aRiga: min(h, y + 7));
      }
      expect(uguale, foto);

      // Metà destra, e altrettanto oltre il bordo
      final su = Uint8List(w * h * 4);
      stendi(
        foto,
        w,
        h,
        proiezione(w + .0, h + .0, const [Offset(40, 0), Offset(120, 0), Offset(120, 60), Offset(40, 60)]),
        su,
        w,
        daRiga: 0,
        aRiga: h,
      );
      expect(punto(su, w, 5, 5), [0x20, 0xA0, 0x40, 255]);
      expect(punto(su, w, 5, 55), [0x10, 0x10, 0x10, 255]);
      expect(punto(su, w, 70, 30), [255, 255, 255, 255]);
    });

    test('un angolo si sposta senza toccare gli altri', () {
      final a = Angoli.interi.con(2, const Offset(.8, .9));
      expect(a.punti, const [Offset.zero, Offset(1, 0), Offset(.8, .9), Offset(0, 1)]);
      expect(a.su(200, 100)[2], const Offset(160, 90));
      expect((a == Angoli.interi, a == Angoli.interi.con(2, const Offset(.8, .9))), (false, true));
    });
  });
}
