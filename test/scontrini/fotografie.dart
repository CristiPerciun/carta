// Scontrini finti fotografati su sfondi di ogni specie: tavoli, tovaglie, fogli, una mano. Di ognuno si sa dove sta la
// carta, quindi si può misurare se il taglio (lib/comune/ritaglio.dart) la trova, e se ne perde un pezzo.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:carta/comune/ritaglio.dart';

/// Su che cosa è appoggiato, o chi lo tiene.
enum Sfondo {
  tavoloScuro,
  legno,
  legnoChiaro,
  tavoloBianco,
  marmo,
  granito,
  tovagliaAQuadri,
  tessuto,
  foglioStampato,
  tastiera,
  inMano,
  piastrelle,
}

/// Una foto finta, e dove sta davvero la carta.
class Fotografia {
  Fotografia(this.rgba, this.largo, this.alto, this.carta, this.scritte);

  final Uint8List rgba;
  final int largo, alto;

  /// Il contorno della carta, e quello di tutto quello che c'è stampato sopra, in punti della foto.
  final List<Offset> carta, scritte;

  /// Con il lato lungo di [lato] punti, facendo la media come il browser quando la rimpicciolisce.
  (Uint8List rgba, int largo, int alto) piccola(int lato) {
    final scala = lato / max(largo, alto), w = (largo * scala).round(), h = (alto * scala).round();
    final su = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      final y0 = y * alto ~/ h, y1 = max(y0 + 1, (y + 1) * alto ~/ h);
      for (var x = 0; x < w; x++) {
        final x0 = x * largo ~/ w, x1 = max(x0 + 1, (x + 1) * largo ~/ w), quanti = (y1 - y0) * (x1 - x0);
        for (var c = 0; c < 4; c++) {
          var somma = 0;
          for (var j = y0; j < y1; j++) {
            for (var i = (j * largo + x0) * 4 + c; i < (j * largo + x1) * 4; i += 4) {
              somma += rgba[i];
            }
          }
          su[(y * w + x) * 4 + c] = somma ~/ quanti;
        }
      }
    }
    return (su, w, h);
  }
}

/// [riempie]: quanta parte della foto prende in altezza; più di 1 e ne resta fuori un pezzo. [gradi]: quanto è storto.
/// [lunga]: quante volte è più lunga che larga. [arriccia]: quanto fanno pancia i lati lunghi, con la carta larga 480.
/// [inchiostro]: 1 è nero, meno è sbiadito. [obliqua]: quanto si stringe verso l'alto, se la foto è presa di sbieco.
/// [mossa]: quanto è sfocata, in punti. [accanto]: ce n'è un altro vicino.
Future<Fotografia> fotografa(
  Sfondo sfondo,
  int seme, {
  double? gradi,
  double? riempie,
  bool? ombra,
  bool? piega,
  double? lunga,
  double arriccia = 7,
  double inchiostro = 1,
  double obliqua = 0,
  double mossa = 0,
  bool accanto = false,
  bool fasce = false,
  int largo = 900,
  int alto = 1200,
}) async {
  final caso = Random(seme * 100 + sfondo.index);
  double tra(double da, double a) => da + (a - da) * caso.nextDouble();
  final disegno = PictureRecorder(), foto = Size(largo.toDouble(), alto.toDouble());
  final tela = Canvas(disegno, Offset.zero & foto);
  _stendi(tela, foto, sfondo, caso);

  // La carta: larga 80 mm, lunga quanto serve. Storta, un po' sghemba, non per forza in mezzo
  final volte = lunga ?? tra(1.35, 3.4), quanto = riempie ?? tra(.55, .93);
  final altezza = min(alto * quanto, largo * .92 * quanto / .93 * volte), larghezza = altezza / volte;
  final storta = (gradi ?? tra(-9, 9)) * pi / 180;
  final centro = Offset(
    largo / 2 + tra(-1, 1) * max(0, (largo - larghezza) * .25),
    alto / 2 + tra(-1, 1) * max(0, (alto - altezza) * .3),
  );
  final angoli = [
    for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)])
      centro +
          Offset(
            x * larghezza / 2 * tra(.95, 1.03) * (1 + y * obliqua),
            y * altezza / 2 * tra(.98, 1.02),
          )._girato(storta),
  ];
  const l = 480.0;
  final a = l * volte, p = proiezione(l, a, angoli);
  Offset dove(Offset o) => proietta(p, o);

  // I lati lunghi non sono mai dritti: la carta termica si arriccia
  final pancia = tra(-arriccia, arriccia), fianco = tra(-arriccia, arriccia);
  final contorno = Path()
    ..lineTo(l, 0)
    ..quadraticBezierTo(l + fianco, a / 2, l, a)
    ..lineTo(0, a)
    ..quadraticBezierTo(pancia, a / 2, 0, 0)
    ..close();
  final tinta = Color.lerp(const Color(0xFFFCFBF8), const Color(0xFFEDEBE4), caso.nextDouble())!;
  final nero = Color.lerp(tinta, _nero, inchiostro)!;
  if (accanto) {
    final via = Offset(larghezza * tra(1.05, 1.3) * (caso.nextBool() ? 1 : -1), altezza * tra(-.3, .3));
    tela
      ..save()
      ..transform(_matrice(proiezione(l, a, [for (final o in angoli) o + via._girato(storta + tra(-.1, .1))])))
      ..drawRect(Rect.fromLTWH(0, 0, l, a), Paint()..color = tinta);
    _stampa(tela, l, a, nero, caso);
    tela.restore();
  }
  tela
    ..save()
    ..transform(_matrice(p))
    ..drawPath(
      contorno.shift(const Offset(5, 7)),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, tra(.18, .4))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, tra(4, 12)),
    )
    ..drawPath(contorno, Paint()..color = tinta)
    ..clipPath(contorno);
  final fine = _stampa(tela, l, a, nero, caso, fasce: fasce);
  // Arrotolata in cima e in fondo, e magari piegata in quattro nel portafoglio
  tela.drawRect(
    Rect.fromLTWH(-20, 0, l + 40, a),
    Paint()
      ..shader = Gradient.linear(
        Offset.zero,
        Offset(0, a),
        [const Color(0x30000000), const Color(0x00000000), const Color(0x00000000), const Color(0x26000000)],
        const [0, .12, .85, 1],
      ),
  );
  if (piega ?? caso.nextInt(3) == 0) {
    final y = a * tra(.35, .65);
    tela
      ..drawRect(Rect.fromLTWH(-20, y, l + 40, a), Paint()..color = Color.fromRGBO(0, 0, 0, tra(.05, .14)))
      ..drawLine(
        Offset(-20, y),
        Offset(l + 20, y),
        Paint()
          ..color = const Color(0x40000000)
          ..strokeWidth = 3,
      );
  }
  tela.restore();
  if (sfondo == Sfondo.inMano) _dita(tela, [for (final x in angoli) x], caso);

  // Chi fotografa fa ombra, e la luce non è mai uguale dappertutto
  if (ombra ?? caso.nextInt(3) == 0) {
    final da = Offset(largo * tra(-.2, 1.2), alto * tra(.3, 1.1));
    tela.drawPath(
      Path()..addPolygon([
        da,
        da + Offset(largo * tra(.5, 1.2), -alto * tra(.1, .5)),
        Offset(largo * 1.3, alto * 1.3),
        Offset(-largo * .3, alto * 1.3),
      ], true),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, tra(.2, .45))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, tra(6, 40)),
    );
  }
  final verso = Offset(cos(tra(0, 2 * pi)), sin(tra(0, 2 * pi)));
  tela.drawRect(
    Offset.zero & foto,
    Paint()
      ..shader = Gradient.linear(
        Offset(largo / 2, alto / 2) - verso * (alto * .6),
        Offset(largo / 2, alto / 2) + verso * (alto * .6),
        [const Color(0x00000000), Color.fromRGBO(0, 0, 0, tra(.05, .38))],
      ),
  );

  final punti = await _scatta(disegno, largo, alto, mossa);
  _sviluppa(punti, caso, luce: tra(.72, 1.02), calda: tra(-.06, .16));
  Iterable<Offset> bordo() sync* {
    for (final m in contorno.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        yield dove(m.getTangentForOffset(d)!.position);
      }
    }
  }

  return Fotografia(punti, largo, alto, bordo().toList(), [
    for (final o in [const Offset(26, 35), const Offset(l - 34, 35), Offset(l - 34, fine - 6), Offset(26, fine - 6)])
      dove(o),
  ]);
}

/// Uno scontrino che è già tutta l'immagine: uscito da uno scanner, o la schermata di uno arrivato per posta.
/// [margine]: quanto bianco ha intorno, con la carta larga 480.
Future<Fotografia> scansiona(int seme, {double margine = 0, int largo = 720}) async {
  final caso = Random(seme), volte = 1.35 + 2.2 * caso.nextDouble(), l = 480 + margine * 2, k = largo / l;
  final a = 480 * volte + margine * 2, alto = (a * k).round(), disegno = PictureRecorder();
  final tela = Canvas(disegno)
    ..drawColor(caso.nextBool() ? const Color(0xFFFFFFFF) : const Color(0xFFF1F0EC), BlendMode.src)
    ..scale(k)
    ..translate(margine, margine);
  final fine = _stampa(tela, 480, 480 * volte, _nero, caso);
  return Fotografia(
    await _scatta(disegno, largo, alto, 0),
    largo,
    alto,
    [for (final o in Angoli.interi.punti) o.scale(largo.toDouble(), alto.toDouble())],
    [
      for (final o in [const Offset(26, 35), const Offset(446, 35), Offset(446, fine - 6), Offset(26, fine - 6)])
        (o + Offset(margine, margine)) * k,
    ],
  );
}

/// Lo sfondo e basta: nella foto non c'è nessuno scontrino.
Future<Fotografia> fotografaNiente(Sfondo sfondo, int seme, {int largo = 900, int alto = 1200}) async {
  final caso = Random(seme * 100 + sfondo.index), disegno = PictureRecorder();
  _stendi(Canvas(disegno), Size(largo.toDouble(), alto.toDouble()), sfondo, caso);
  final punti = await _scatta(disegno, largo, alto, 0);
  _sviluppa(punti, caso, luce: .9, calda: .05);
  return Fotografia(punti, largo, alto, const [], const []);
}

Future<Uint8List> _scatta(PictureRecorder disegno, int largo, int alto, double mossa) async {
  var immagine = await disegno.endRecording().toImage(largo, alto);
  if (mossa > 0) {
    final altro = PictureRecorder();
    Canvas(altro)
        .drawImage(immagine, Offset.zero, Paint()..imageFilter = ImageFilter.blur(sigmaX: mossa, sigmaY: mossa));
    immagine.dispose();
    immagine = await altro.endRecording().toImage(largo, alto);
  }
  final punti = (await immagine.toByteData())!.buffer.asUint8List();
  immagine.dispose();
  return punti;
}

extension on Offset {
  Offset _girato(double r) => Offset(dx * cos(r) - dy * sin(r), dx * sin(r) + dy * cos(r));
}

Float64List _matrice(List<double> p) => Float64List.fromList([
  p[0], p[3], 0, p[6], //
  p[1], p[4], 0, p[7],
  0, 0, 1, 0,
  p[2], p[5], 0, 1,
]);

const _nero = Color(0xFF2A2826);

/// Quello che c'è scritto su uno scontrino, con le righe tratteggiate: somigliano al bordo di un foglio, ma non lo
/// sono. Risponde con l'altezza a cui finisce.
double _stampa(Canvas tela, double l, double a, Color nero, Random caso, {bool fasce = false}) {
  const margine = 26.0;
  var y = margine;
  if (fasce) {
    final alta = 34.0 + caso.nextInt(46);
    for (final da in [margine / 2, a - margine / 2 - alta]) {
      tela.drawRect(Rect.fromLTWH(margine / 2, da, l - margine, alta), Paint()..color = nero);
    }
    y += alta;
  }
  void scrivi(String testo, double misura, {TextAlign verso = TextAlign.left, FontWeight peso = FontWeight.w400}) {
    final p =
        ParagraphBuilder(
            ParagraphStyle(fontFamily: 'IBM Plex Mono', fontSize: misura, fontWeight: peso, textAlign: verso),
          )
          ..pushStyle(TextStyle(color: nero))
          ..addText(testo);
    final riga = p.build()..layout(ParagraphConstraints(width: l - margine * 2));
    tela.drawParagraph(riga, Offset(margine, y));
    y += riga.height + 3;
  }

  scrivi('TECNOMAT', 40, verso: TextAlign.center, peso: FontWeight.w500);
  scrivi('VIA DEI MESTIERI 12, 40100 ESEMPIO', 15, verso: TextAlign.center);
  scrivi('P.IVA 01234567897', 15, verso: TextAlign.center);
  y += 10;
  scrivi('DOCUMENTO COMMERCIALE', 19, verso: TextAlign.center);
  scrivi('-' * 34, 21);
  y += 6;
  const cose = [
    'COLLA PIASTR. C2',
    'PROFILO ACCIAIO',
    'FUGANTE GRIGIO',
    'SECCHIO 12L',
    'CROCETTE 2MM',
    'SILICONE SANIT.',
    'VITI 4X40',
  ];
  final fondo = a - 306 - (fasce ? 84 : 0);
  while (y < fondo) {
    final cosa = cose[caso.nextInt(cose.length)], quanto = '${caso.nextInt(90) + 1},${caso.nextInt(90) + 10}';
    scrivi('${cosa.padRight(18)} 22%${quanto.padLeft(9)}', 21);
  }
  scrivi('=' * 34, 21);
  y += 8;
  scrivi('TOTALE  ${caso.nextInt(300) + 10},30', 32, peso: FontWeight.w500);
  scrivi('-' * 34, 21);
  scrivi('16-01-2027 11:42  DOC. 0412-0087', 17, verso: TextAlign.center);
  final modulo = 100 / 24;
  for (var i = 0; i < 24; i++) {
    for (var j = 0; j < 24; j++) {
      if (i == 0 || j == 23 || caso.nextBool()) {
        tela.drawRect(Rect.fromLTWH(l / 2 - 50 + i * modulo, y + j * modulo, modulo, modulo), Paint()..color = nero);
      }
    }
  }
  y += 108;
  scrivi('RT 99ABC012345', 17, verso: TextAlign.center);
  return min(y, a - 4);
}

// ---------------------------------------------------------------------- gli sfondi

void _stendi(Canvas tela, Size foto, Sfondo sfondo, Random caso) {
  double tra(double da, double a) => da + (a - da) * caso.nextDouble();
  Color uno(List<int> colori) => Color(colori[caso.nextInt(colori.length)]);
  final tutto = Offset.zero & foto, w = foto.width, h = foto.height;
  void riempi(Color c) => tela.drawRect(tutto, Paint()..color = c);
  void macchie(int quante, double piccola, double grande, List<int> colori, double forza, {double sfumata = 0}) {
    for (var i = 0; i < quante; i++) {
      tela.drawOval(
        Rect.fromCenter(
          center: Offset(tra(0, w), tra(0, h)),
          width: tra(piccola, grande),
          height: tra(piccola, grande),
        ),
        Paint()
          ..color = uno(colori).withValues(alpha: forza)
          ..maskFilter = sfumata == 0 ? null : MaskFilter.blur(BlurStyle.normal, sfumata),
      );
    }
  }

  void venature(Color c, double forza, int quante, double onda) {
    for (var i = 0; i < quante; i++) {
      final y = tra(-40, h + 40), linea = Path()..moveTo(-10, y);
      var qui = y;
      for (var x = 0.0; x < w + 60; x += 60) {
        qui += tra(-onda, onda);
        linea.lineTo(x, qui);
      }
      tela.drawPath(
        linea,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = tra(1, 7)
          ..color = c.withValues(alpha: tra(forza * .3, forza)),
      );
    }
  }

  switch (sfondo) {
    case Sfondo.tavoloScuro:
      riempi(uno([0xFF2B2723, 0xFF1C1E22, 0xFF3A2A20, 0xFF45484C]));
    case Sfondo.legno:
      riempi(uno([0xFF8A5E3B, 0xFF6F4A2D, 0xFF9C7248]));
      venature(const Color(0xFF3A2314), .5, 90, 5);
      for (var y = tra(40, 200); y < h; y += tra(180, 300)) {
        tela.drawLine(
          Offset(0, y),
          Offset(w, y + 4),
          Paint()
            ..color = const Color(0xAA20130A)
            ..strokeWidth = 4,
        );
      }
    case Sfondo.legnoChiaro:
      riempi(uno([0xFFD9BE96, 0xFFCDAF85, 0xFFE0C9A6]));
      venature(const Color(0xFFA9835A), .45, 90, 4);
    case Sfondo.tavoloBianco:
      riempi(uno([0xFFE4E3E0, 0xFFD9D9D8, 0xFFE9E7E2]));
    case Sfondo.marmo:
      riempi(uno([0xFFDAD9D6, 0xFFCFCECC]));
      venature(const Color(0xFF77787C), .5, 14, 34);
      macchie(30, 60, 300, [0xFFBDBCBA, 0xFFEFEEEC], .3, sfumata: 30);
    case Sfondo.granito:
      riempi(const Color(0xFF77736E));
      macchie(5200, 4, 15, [0xFF2C2A29, 0xFFCFCBC4, 0xFF9A8F84, 0xFF4E4A47], .8);
    case Sfondo.tovagliaAQuadri:
      riempi(const Color(0xFFF2EFEA));
      final lato = tra(46, 90), colore = uno([0xFFB5282B, 0xFF2D4F8B, 0xFF3D7A45]);
      for (var x = 0.0; x < w; x += lato * 2) {
        tela.drawRect(Rect.fromLTWH(x, 0, lato, h), Paint()..color = colore.withValues(alpha: .5));
      }
      for (var y = 0.0; y < h; y += lato * 2) {
        tela.drawRect(Rect.fromLTWH(0, y, w, lato), Paint()..color = colore.withValues(alpha: .5));
      }
    case Sfondo.tessuto:
      riempi(uno([0xFF7C8794, 0xFFA59A8B, 0xFF5B6B5A, 0xFFB9B2A6]));
      for (var x = 0.0; x < w; x += 9) {
        tela.drawLine(
          Offset(x, 0),
          Offset(x, h),
          Paint()
            ..color = const Color(0x44000000)
            ..strokeWidth = 3,
        );
      }
      for (var y = 0.0; y < h; y += 9) {
        tela.drawLine(
          Offset(0, y),
          Offset(w, y),
          Paint()
            ..color = const Color(0x33FFFFFF)
            ..strokeWidth = 3,
        );
      }
    case Sfondo.foglioStampato:
      riempi(const Color(0xFF6D5641));
      tela
        ..save()
        ..translate(w * tra(-.1, .1), h * tra(-.1, .05))
        ..rotate(tra(-.35, .35))
        ..drawRect(Rect.fromLTWH(0, 0, w * .95, h * .9), Paint()..color = const Color(0xFFD3D0C9));
      for (var y = 40.0; y < h * .85; y += 26) {
        for (var x = 40.0; x < w * .85; x += tra(30, 90)) {
          tela.drawRect(Rect.fromLTWH(x, y, tra(18, 60), 9), Paint()..color = const Color(0xCC4A4A4C));
        }
      }
      tela.restore();
    case Sfondo.tastiera:
      riempi(const Color(0xFFA9ABAE));
      for (var y = 0.0; y < h; y += 96) {
        for (var x = -40.0; x < w; x += 98) {
          tela.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x + (y / 96 % 3) * 24, y, 86, 84), const Radius.circular(9)),
            Paint()..color = const Color(0xFF1D1E20),
          );
          tela.drawRect(
            Rect.fromLTWH(x + 36 + (y / 96 % 3) * 24, y + 30, 14, 20),
            Paint()..color = const Color(0xFFE6E6E6),
          );
        }
      }
    case Sfondo.inMano:
      riempi(uno([0xFF6E7276, 0xFF8C7B69, 0xFF4F5A50]));
      macchie(26, 160, 620, [0xFF2E3033, 0xFFB9B4AA, 0xFF7B5E48, 0xFF9FB1BC, 0xFFE4E2DC], .55, sfumata: 45);
    case Sfondo.piastrelle:
      riempi(uno([0xFFB9AFA0, 0xFF8E8A84, 0xFFC9C3B8]));
      macchie(60, 80, 260, [0xFFA89C8B, 0xFFCFC8BC], .25, sfumata: 22);
      final lato = tra(240, 380), x0 = tra(0, lato), y0 = tra(0, lato);
      final fuga = Paint()
        ..color = const Color(0xFFE2DED6)
        ..strokeWidth = 9;
      for (var x = x0; x < w; x += lato) {
        tela.drawLine(Offset(x, 0), Offset(x + 12, h), fuga);
      }
      for (var y = y0; y < h; y += lato) {
        tela.drawLine(Offset(0, y), Offset(w, y - 12), fuga);
      }
  }
}

/// Un pollice da una parte e qualche dito dall'altra, sopra il bordo della carta.
void _dita(Canvas tela, List<Offset> angoli, Random caso) {
  final pelle = Paint()..color = const Color(0xFFC98F72), ombra = Paint()..color = const Color(0x55402010);
  void dito(Offset dove, double verso, double grosso) {
    tela
      ..save()
      ..translate(dove.dx, dove.dy)
      ..rotate(verso);
    for (final (sposta, colore) in [(const Offset(3, 5), ombra), (Offset.zero, pelle)]) {
      tela.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-grosso * .5, -grosso * .5, grosso * 5, grosso).shift(sposta),
          Radius.circular(grosso / 2),
        ),
        colore,
      );
    }
    tela.restore();
  }

  final destra = Offset.lerp(angoli[1], angoli[2], .8)!, sinistra = Offset.lerp(angoli[0], angoli[3], .75)!;
  dito(destra, .35, 74);
  for (var i = 0; i < 3; i++) {
    dito(sinistra + Offset(6.0 * i, 62.0 * i), pi - .2, 54);
  }
}

/// Quello che ci mette la fotocamera: la luce, il colore della lampadina, un po' di sfocatura e di grana.
void _sviluppa(Uint8List punti, Random caso, {required double luce, required double calda}) {
  final canali = [luce, luce * (1 - calda * .45), luce * (1 - calda)];
  final grana = Float64List.fromList([
    for (var i = 0; i < 4096; i++) (caso.nextDouble() + caso.nextDouble() + caso.nextDouble() - 1.5) * 9,
  ]);
  for (var i = 0, g = 0; i < punti.length; i += 4, g = g * 5 + 7 + (i >> 9) & 4095) {
    for (var c = 0; c < 3; c++) {
      punti[i + c] = (punti[i + c] * canali[c] + grana[g]).round().clamp(0, 255);
    }
  }
}
