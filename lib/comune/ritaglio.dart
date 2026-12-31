// Come tirare fuori da una foto solo il foglio, dritto. Dove sia lo cerca ritaglio_ricerca.dart; qui si lavora su punti
// in memoria, e aprire la foto e scrivere quella nuova è di file_web.dart.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show immutable, listEquals;

/// Quattro angoli, girando come un orologio da quello in alto a sinistra. In frazioni della foto: da 0 a 1, e poco
/// fuori se un angolo del foglio non è nell'inquadratura.
@immutable
class Angoli {
  const Angoli(this.punti);

  /// Tutta la foto.
  static const interi = Angoli([Offset.zero, Offset(1, 0), Offset(1, 1), Offset(0, 1)]);

  final List<Offset> punti;

  /// Con l'angolo [quale] da un'altra parte.
  Angoli con(int quale, Offset dove) => Angoli([for (final (i, p) in punti.indexed) i == quale ? dove : p]);

  /// Gli stessi, in punti di una foto [largo]×[alto].
  List<Offset> su(num largo, num alto) => [for (final p in punti) p.scale(largo.toDouble(), alto.toDouble())];

  @override
  bool operator ==(Object other) => other is Angoli && listEquals(other.punti, punti);

  @override
  int get hashCode => Object.hashAll(punti);
}

/// Dove sta il foglio, o tutta la foto se la riempie già. Se non si è trovato gli angoli sono solo una proposta. E poi: se
/// arriva al bordo della foto ed è ancora scritto, perché allora può mancarne un pezzo; e quanto è sicuro, da 0 a 1.
typedef Foglio = ({Angoli angoli, bool trovato, bool alBordo, double sicuro});

/// Il lato lungo della foto su cui si cerca: di più non aiuta, e un telefono ci metterebbe troppo.
const latoRicerca = 400;

/// Quanto viene grande il foglio, preso da una foto [largo]×[alto], e quanto è più piccolo che lì: il lato lungo è al
/// massimo [lato].
({int largo, int alto, double scala}) misuraFoglio(Angoli angoli, int largo, int alto, int lato) {
  final [a, b, c, d] = angoli.su(largo, alto);
  final l = max((b - a).distance, (c - d).distance), h = max((d - a).distance, (c - b).distance);
  final scala = min(1.0, lato / max(l, h));
  return (largo: max(1, (l * scala).round()), alto: max(1, (h * scala).round()), scala: scala);
}

/// Mette in [su], largo [largo], le righe del foglio da [daRiga] ad [aRiga], prese dalla foto [da], di
/// [largoDa]×[altoDa] punti, con la trasformazione [p] di [proiezione]. A pezzi, così tra l'uno e l'altro la pagina può
/// respirare. Fuori dalla foto è bianco.
void stendi(
  Uint8List da,
  int largoDa,
  int altoDa,
  List<double> p,
  Uint8List su,
  int largo, {
  required int daRiga,
  required int aRiga,
}) {
  for (var v = daRiga; v < aRiga; v++) {
    for (var u = 0, o = v * largo * 4; u < largo; u++, o += 4) {
      final sotto = p[6] * (u + .5) + p[7] * (v + .5) + 1;
      final x = (p[0] * (u + .5) + p[1] * (v + .5) + p[2]) / sotto - .5;
      final y = (p[3] * (u + .5) + p[4] * (v + .5) + p[5]) / sotto - .5;
      su[o + 3] = 255;
      if (x < -.5 || y < -.5 || x > largoDa - .5 || y > altoDa - .5) {
        su[o] = su[o + 1] = su[o + 2] = 255;
        continue;
      }
      // Ogni punto nuovo sta tra quattro vecchi: di ognuno prende quanto gli è vicino
      final x0 = x < 0 ? 0 : x.floor(), y0 = y < 0 ? 0 : y.floor();
      final fx = x < 0 ? 0.0 : x - x0, fy = y < 0 ? 0.0 : y - y0;
      final i = (y0 * largoDa + x0) * 4, destra = x0 + 1 < largoDa ? 4 : 0, giu = y0 + 1 < altoDa ? largoDa * 4 : 0;
      for (var c = 0; c < 3; c++) {
        final sopra = da[i + c] + (da[i + destra + c] - da[i + c]) * fx;
        final basso = da[i + giu + c] + (da[i + giu + destra + c] - da[i + giu + c]) * fx;
        su[o + c] = (sopra + (basso - sopra) * fy).round();
      }
    }
  }
}

// ---------------------------------------------------------------------- la geometria

/// La trasformazione che porta il rettangolo [largo]×[alto] sui quattro [angoli]: il punto (u, v) va in
/// x = (p0·u + p1·v + p2) / (p6·u + p7·v + 1), e y allo stesso modo con p3, p4, p5.
List<double> proiezione(double largo, double alto, List<Offset> angoli) {
  final [a, b, c, d] = angoli;
  final lati = b - c, alti = d - c, resto = a - b + c - d;
  final base = lati.dx * alti.dy - alti.dx * lati.dy;
  final g = (resto.dx * alti.dy - alti.dx * resto.dy) / base, h = (lati.dx * resto.dy - resto.dx * lati.dy) / base;
  return [
    (b.dx - a.dx + g * b.dx) / largo, (d.dx - a.dx + h * d.dx) / alto, a.dx, //
    (b.dy - a.dy + g * b.dy) / largo, (d.dy - a.dy + h * d.dy) / alto, a.dy,
    g / largo, h / alto,
  ];
}

/// Dove va il punto [o] con la trasformazione [p].
Offset proietta(List<double> p, Offset o) {
  final sotto = p[6] * o.dx + p[7] * o.dy + 1;
  return Offset((p[0] * o.dx + p[1] * o.dy + p[2]) / sotto, (p[3] * o.dx + p[4] * o.dy + p[5]) / sotto);
}
