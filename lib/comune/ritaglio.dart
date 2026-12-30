// Dove sta un foglio dentro una foto, e come tirarne fuori solo lui, dritto. Qui si lavora su punti in memoria: aprire la foto e
// scrivere quella nuova è di file_web.dart.
//
// Le scritte dicono da che parte pende. Raddrizzata, i lati sono quattro linee lungo cui la carta è più chiara di quello che ha
// accanto: se ne provano tante, e si tengono le quattro con il salto di luce più netto che non lasciano fuori niente di scritto. Nel
// dubbio è meglio tenere un po' di tavolo che perdere un pezzo di foglio.
//
// I numeri di questo file (soglie, pesi, distanze) vengono da un centinaio di foto finte su sfondi difficili: chi li cambia guardi che
// cosa ne dice test/scontrini/ritaglio_test.dart.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show immutable, listEquals;

/// Quattro angoli, girando come un orologio da quello in alto a sinistra. In frazioni della foto: da 0 a 1, e poco fuori se un
/// angolo del foglio non è nell'inquadratura.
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

/// Dove sta il foglio; se arriva al bordo della foto, e allora può mancarne un pezzo; e quanto è sicuro, circa da 0 a 1.
typedef Foglio = ({Angoli angoli, bool alBordo, double sicuro});

/// Il lato lungo della foto su cui si cerca: di più non aiuta, e un telefono ci metterebbe troppo.
const latoRicerca = 400;

/// Cerca il foglio in una foto piccola, di [largo]×[alto] punti RGBA. Null se non c'è niente di scritto, o se è già tutta la foto.
Foglio? trovaFoglio(Uint8List rgba, int largo, int alto) => _Foto(rgba, largo, alto).cerca();

/// Quanto viene grande il foglio, preso da una foto [largo]×[alto], e quanto è più piccolo che lì: il lato lungo è al massimo [lato].
({int largo, int alto, double scala}) misuraFoglio(Angoli angoli, int largo, int alto, int lato) {
  final [a, b, c, d] = angoli.su(largo, alto);
  final l = max((b - a).distance, (c - d).distance), h = max((d - a).distance, (c - b).distance);
  final scala = min(1.0, lato / max(l, h));
  return (largo: max(1, (l * scala).round()), alto: max(1, (h * scala).round()), scala: scala);
}

/// Mette in [su], largo [largo], le righe del foglio da [daRiga] ad [aRiga], prese dalla foto [da], di [largoDa]×[altoDa] punti, con la
/// trasformazione [p] di [proiezione]. A pezzi, così tra l'uno e l'altro la pagina può respirare. Fuori dalla foto è bianco.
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

// ---------------------------------------------------------------------- la foto

class _Foto {
  _Foto(Uint8List rgba, this.w, this.h) {
    final n = w * h;
    chiaro = Uint8List(n);
    for (var i = 0, p = 0; i < n; i++, p += 4) {
      // Il canale più scuro: la carta li ha alti tutti e tre, anche se la lampadina è calda; il legno, la pelle e le stoffe no
      chiaro[i] = min(rgba[p], min(rgba[p + 1], rgba[p + 2]));
    }
    carta = _filtro(_filtro(_senzaScritte(3), 3, false), 3, true);
    final piena = _senzaScritte(max(4, (max(w, h) / 66).round()));
    scritto = Uint8List(n);
    for (var i = 0; i < n; i++) {
      final sotto = piena[i] - chiaro[i];
      if (sotto > 12 && sotto * 7 > piena[i]) scritto[i] = 1;
    }
  }

  final int w, h;

  /// Quanto è chiaro ogni punto; e lo stesso senza le scritte, che spariscono riempiendole con il chiaro che hanno intorno, e senza le
  /// cose chiare ma sottili, come la fuga tra due piastrelle.
  late final Uint8List chiaro, carta;

  /// Uno dove c'è un segno scuro e piccolo su qualcosa di più chiaro, come una lettera.
  late final Uint8List scritto;

  Uint8List _senzaScritte(int r) => _filtro(_filtro(chiaro, r, true), r, false);

  /// Ogni punto diventa il più grande, o il più piccolo, del quadrato intorno.
  Uint8List _filtro(Uint8List da, int r, bool grande) {
    final mezzo = Uint8List(w * h), su = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0, i = y * w; x < w; x++, i++) {
        var v = da[i];
        for (var k = max(-r, -x), u = min(r, w - 1 - x); k <= u; k++) {
          final o = da[i + k];
          if (grande ? o > v : o < v) v = o;
        }
        mezzo[i] = v;
      }
    }
    for (var y = 0; y < h; y++) {
      final prima = max(-r, -y), ultima = min(r, h - 1 - y);
      for (var x = 0, i = y * w; x < w; x++, i++) {
        var v = mezzo[i];
        for (var k = prima; k <= ultima; k++) {
          final o = mezzo[i + k * w];
          if (grande ? o > v : o < v) v = o;
        }
        su[i] = v;
      }
    }
    return su;
  }

  /// Di quanto possono pendere le righe scritte, in gradi. Quando sono dritte, a guardarle di lato si alternano fasce piene e vuote: si
  /// prova a girarle, e valgono i versi con le fasce più nette. Possono essere più d'uno: anche una tovaglia o una tastiera ha le sue
  /// righe. Quello che sta in mezzo alla foto conta di più.
  List<(double gradi, double forza)> _pendenze() {
    final xs = <double>[], ys = <double>[], pesi = <double>[];
    for (var y = h ~/ 8; y < h * 7 ~/ 8; y++) {
      for (var x = w ~/ 8; x < w * 7 ~/ 8; x++) {
        if (scritto[y * w + x] == 0) continue;
        final dx = x - w / 2, dy = y - h / 2;
        xs.add(dx);
        ys.add(dy);
        pesi.add(exp(-pow(dx / (w * .26), 2) - pow(dy / (h * .36), 2)));
      }
    }
    final fasce = Float64List(w + h);
    double nette(double gradi) {
      fasce.fillRange(0, fasce.length, 0);
      final c = cos(gradi * pi / 180), s = sin(gradi * pi / 180), mezzo = fasce.length / 2;
      for (var i = 0; i < xs.length; i++) {
        final v = ys[i] * c - xs[i] * s + mezzo, sotto = v.floor();
        fasce[sotto] += (1 - (v - sotto)) * pesi[i];
        fasce[sotto + 1] += (v - sotto) * pesi[i];
      }
      // Tre punti contro i tre dopo: la trama di una stoffa è più fitta delle righe di uno scontrino, e così non conta
      var somma = 0.0;
      for (var i = 5; i < fasce.length - 5; i++) {
        final d = fasce[i - 2] + fasce[i - 1] + fasce[i] - fasce[i + 1] - fasce[i + 2] - fasce[i + 3];
        somma += d * d;
      }
      return somma;
    }

    final voti = [for (var g = -34; g <= 34; g++) nette(g.toDouble())];
    final cime = [
      for (var i = 2; i < voti.length - 2; i++)
        if ([-2, -1, 1, 2].every((k) => voti[i] >= voti[i + k])) i,
    ]..sort((a, b) => voti[b].compareTo(voti[a]));
    double fine(int i) =>
        [for (var d = -.75; d <= .75; d += .25) i - 34 + d]
            .map((g) => (g, nette(g)))
            .reduce((a, b) => b.$2 > a.$2 ? b : a)
            .$1;
    final prima = cime.isEmpty ? 0.0 : voti[cime.first];
    return [
      for (final i in cime.take(3))
        if (voti[i] > prima * .15) (fine(i), voti[i] / prima),
    ];
  }

  Foglio? cerca() {
    (double, List<Offset>, bool)? migliore;
    for (final (gradi, forza) in _pendenze()) {
      final (voto, angoli, alBordo) = _Girata(this, gradi * pi / 180).cerca();
      final v = voto - (1 - forza) * .25;
      if (v > (migliore?.$1 ?? 0)) migliore = (v, angoli, alBordo);
    }
    if (migliore == null) return null;
    // Tagliare via due dita di tavolo intorno a un foglio che riempie la foto non serve a niente
    final [a, b, c, d] = migliore.$2;
    if (((c - a).dx * (d - b).dy - (c - a).dy * (d - b).dx).abs() / 2 > w * h * .94) return null;
    return (
      angoli: Angoli([for (final p in migliore.$2) Offset(p.dx / w, p.dy / h)]),
      alBordo: migliore.$3,
      sicuro: migliore.$1,
    );
  }
}

// ---------------------------------------------------------------------- la foto girata, con le righe scritte orizzontali

/// Una linea quasi dritta: per i fianchi x = a + b·(y − metà), per gli altri due lati y = a + b·(x − metà). [bordo]: è dove finisce la
/// foto, e il foglio può continuare.
class _Linea {
  const _Linea(this.a, this.b, {this.forza = 0, this.bordo = false});

  final double a, b, forza;
  final bool bordo;
}

/// Quale dei quattro lati: se è un fianco, e da che parte ha il foglio (1: dopo di lui).
enum _Lato {
  sinistra(true, 1),
  destra(true, -1),
  sopra(false, 1),
  sotto(false, -1);

  const _Lato(this.fianco, this.verso);

  final bool fianco;
  final int verso;
}

class _Girata {
  _Girata(this.foto, double pende) : _c = cos(pende), _s = sin(pende) {
    final _Foto(:w, :h) = foto;
    gw = (w * _c.abs() + h * _s.abs()).ceil();
    gh = (w * _s.abs() + h * _c.abs()).ceil();
    final n = gw * gh, logaritmo = Float32List(256);
    for (var v = 0; v < 256; v++) {
      logaritmo[v] = log(max(v, 12));
    }
    carta = Float32List(n);
    chiaro = Float32List(n);
    scritto = Uint8List(n);
    vero = Uint8List(n);
    for (var y = 0; y < gh; y++) {
      for (var x = 0, i = y * gw; x < gw; x++, i++) {
        final o = nellaFoto(x + .5, y + .5), fx = o.dx.floor(), fy = o.dy.floor();
        if (fx < 0 || fy < 0 || fx >= w || fy >= h) continue;
        final da = fy * w + fx;
        vero[i] = 1;
        carta[i] = logaritmo[foto.carta[da]];
        chiaro[i] = logaritmo[foto.chiaro[da]];
        scritto[i] = foto.scritto[da];
      }
    }
    _quanti = Int32List((gw + 1) * gh);
    _scritti = Int32List((gw + 1) * gh);
    _chiari = Float64List((gw + 1) * gh);
    for (var y = 0; y < gh; y++) {
      for (var x = 0, i = y * gw, o = y * (gw + 1); x < gw; x++, i++, o++) {
        _quanti[o + 1] = _quanti[o] + vero[i];
        _chiari[o + 1] = _chiari[o] + carta[i];
        _scritti[o + 1] = _scritti[o] + scritto[i];
      }
    }
  }

  final _Foto foto;
  final double _c, _s;

  /// Quanto è larga e alta girata: gli angoli che avanzano sono vuoti.
  late final int gw, gh;

  /// Quanto è chiaro ogni punto senza le scritte, e com'è. Sono logaritmi: un'ombra non cambia i salti tra una cosa e l'altra.
  late final Float32List carta, chiaro;

  /// Uno dove c'è scritto, e uno dove c'è la foto.
  late final Uint8List scritto, vero;

  /// Le somme lungo ogni riga, da sinistra: con quelle la media di un tratto non costa niente.
  late final Int32List _quanti, _scritti;
  late final Float64List _chiari;

  Offset nellaFoto(double x, double y) {
    final dx = x - gw / 2, dy = y - gh / 2;
    return Offset(dx * _c - dy * _s + foto.w / 2, dx * _s + dy * _c + foto.h / 2);
  }

  /// Di un pezzo di riga: quanti punti, quanto chiaro e quanto scritto, in tutto.
  (int, double, int) tratto(int y, int da, int a) {
    final o = y * (gw + 1), x0 = da.clamp(0, gw), x1 = a.clamp(0, gw);
    if (x1 <= x0) return (0, 0, 0);
    return (_quanti[o + x1] - _quanti[o + x0], _chiari[o + x1] - _chiari[o + x0], _scritti[o + x1] - _scritti[o + x0]);
  }

  // ------------------------------------------------------------------ i salti di luce

  late final Map<_Lato, Float32List> _salti = {for (final l in _Lato.values) l: _salto(l)};

  /// Quanto ogni punto somiglia a un punto del lato [l]: da −1 a 1. Basta poco per arrivare vicino a 1, come tra una carta e un tavolo
  /// bianchi; il resto è per un salto forte. Mediato lungo il lato, così la grana della foto sparisce.
  ///
  /// Bianco su bianco a volte c'è solo il filo d'ombra che fa la carta. Vale meno, perché anche una venatura del legno è un filo scuro; e
  /// solo se è continuo e più in là non c'è scritto niente: se no è una riga di testo.
  Float32List _salto(_Lato l) {
    final su = Float32List(gw * gh), grezzi = Float32List(gw * gh), ombre = Uint8List(gw * gh);
    final inizio = l.fianco ? 1 : gw, altro = l.fianco ? gw : 1, passo = inizio * l.verso;
    final fine = l.fianco ? gw : gh, fineAltro = l.fianco ? gh : gw;
    for (var p = 6; p < fine - 6; p++) {
      for (var q = 0; q < fineAltro; q++) {
        final i = p * inizio + q * altro;
        if (vero[i - 5 * passo] == 0 || vero[i + 4 * passo] == 0) continue;
        final dentro = carta[i + passo] + carta[i + 2 * passo] + carta[i + 3 * passo] + carta[i + 4 * passo];
        final fuori = carta[i - 2 * passo] + carta[i - 3 * passo] + carta[i - 4 * passo] + carta[i - 5 * passo];
        grezzi[i] = (dentro - fuori) / 4;
        final ombra = dentro - chiaro[i] - chiaro[i - passo] - chiaro[i - 2 * passo] - chiaro[i - 3 * passo];
        if (ombra < .12) continue;
        var pulito = true;
        for (var k = 6; k <= 13 && pulito; k++) {
          final j = p - k * l.verso;
          if (j < 0 || j >= fine) break;
          pulito = scritto[j * inizio + q * altro] == 0;
        }
        if (pulito) ombre[i] = 1;
      }
    }
    for (var p = 6; p < fine - 6; p++) {
      for (var q = 7; q < fineAltro - 7; q++) {
        final i = p * inizio + q * altro;
        var somma = 0.0, fili = 0;
        for (var k = -4; k <= 4; k++) {
          somma += grezzi[i + k * altro];
        }
        for (var k = -7; k <= 7; k++) {
          fili += ombre[i + k * altro];
        }
        somma /= 9;
        final salto = (somma / .09).clamp(-1, 1) * .8 + (somma / .4).clamp(-1, 1) * .2;
        su[i] = max(salto, ((fili / 15 - .6) / .3).clamp(0, 1) * .5);
      }
    }
    return su;
  }

  /// Le linee che possono essere il lato [l], dalle più nette.
  List<_Linea> _linee(_Lato l) {
    final salti = _salti[l]!, lunga = l.fianco ? gh : gw, larga = l.fianco ? gw : gh;
    final passo = l.fianco ? gw : 1, altro = l.fianco ? 1 : gw;
    final trovate = <_Linea>[];
    for (var k = -5; k <= 5; k++) {
      final b = k * .022;
      for (var a = 6; a < larga - 6; a++) {
        var corsa = 0.0, migliore = 0.0;
        for (var q = 4; q < lunga - 4; q += 3) {
          final p = (a + b * (q - lunga / 2)).round();
          corsa += (p < 0 || p >= larga ? 0.0 : salti[q * passo + p * altro]) - .25;
          if (corsa < 0) corsa = 0;
          if (corsa > migliore) migliore = corsa;
        }
        if (migliore > lunga * .012) trovate.add(_Linea(a.toDouble(), b, forza: migliore));
      }
    }
    trovate.sort((x, y) => y.forza.compareTo(x.forza));
    final tenute = <_Linea>[];
    for (final n in trovate) {
      final doppia = tenute.any((t) => (t.a - n.a).abs() < 4 && ((t.b - n.b) * lunga * .25).abs() < 5);
      if (!doppia) tenute.add(n);
      if (tenute.length == 14) break;
    }
    return tenute;
  }

  /// Quanto è netto il lato [l] lungo la linea [n], tra [da] e [a]: da 0 a 1.
  double netto(_Lato l, _Linea n, double da, double a) {
    if (n.bordo) return .4;
    final salti = _salti[l]!, lunga = l.fianco ? gh : gw, larga = l.fianco ? gw : gh, margine = (a - da) * .04;
    var somma = 0.0, quanti = 0;
    for (var q = da + margine; q < a - margine; q += 3) {
      final lungo = q.round(), p = (n.a + n.b * (q - lunga / 2)).round();
      if (lungo < 0 || p < 0 || lungo >= lunga || p >= larga) continue;
      final i = l.fianco ? lungo * gw + p : p * gw + lungo;
      if (vero[i] == 0) continue;
      quanti++;
      somma += max(-.3, salti[i]);
    }
    return quanti < 5 ? 0 : somma / quanti;
  }

  // ------------------------------------------------------------------ i quattro lati

  /// Il voto, gli angoli in punti della foto, e se il foglio arriva al bordo dell'inquadratura.
  (double, List<Offset>, bool) cerca() {
    final linee = {for (final l in _Lato.values) l: _linee(l)};
    var voto = .3;
    // Se non c'è niente di meglio si parte da tutta la foto
    var scelte = [
      const _Linea(0, 0, bordo: true),
      _Linea(gw.toDouble(), 0, bordo: true),
      _Linea(gh.toDouble(), 0, bordo: true),
      const _Linea(0, 0, bordo: true),
    ];
    for (final s in [...linee[_Lato.sinistra]!, const _Linea(0, 0, bordo: true)]) {
      for (final d in [...linee[_Lato.destra]!, _Linea(gw.toDouble(), 0, bordo: true)]) {
        final largo = d.a - s.a;
        if (largo < gw * .1 || s.a > gw * .62 || d.a < gw * .38 || !s.bordo && !d.bordo && (s.b - d.b).abs() > .13) {
          continue;
        }
        final f = _Fianchi(this, s, d);
        if (f.solito < .03) continue;
        final cime = f.scelte(_Lato.sopra, linee[_Lato.sopra]!), fondi = f.scelte(_Lato.sotto, linee[_Lato.sotto]!);
        for (final (cima, votoCima) in cime) {
          for (final (fondo, votoFondo) in fondi) {
            if (fondo.a - cima.a < gh * .1) continue;
            final righe = f.righe(cima.a, fondo.a);
            if (righe < .25) continue;
            final vs = netto(_Lato.sinistra, s, cima.a, fondo.a) - f.continua(_Lato.sinistra, cima.a, fondo.a) * .8;
            final vd = netto(_Lato.destra, d, cima.a, fondo.a) - f.continua(_Lato.destra, cima.a, fondo.a) * .8;
            final media = (vs + vd + votoCima + votoFondo) / 4;
            final minimo = min(min(vs, vd), min(votoCima, votoFondo));
            final v = media * .7 + minimo * .3 - largo * (fondo.a - cima.a) / (gw * gh) * .1 + min(.6, righe) * .2;
            if (v > voto) (voto, scelte) = (v, [cima, d, fondo, s]);
          }
        }
      }
    }
    var [cima, destra, fondo, sinistra] = scelte;
    for (var volta = 0; volta < 2; volta++) {
      sinistra = _affina(_Lato.sinistra, sinistra, cima, fondo);
      destra = _affina(_Lato.destra, destra, cima, fondo);
      cima = _affina(_Lato.sopra, cima, sinistra, destra);
      fondo = _affina(_Lato.sotto, fondo, sinistra, destra);
    }
    cima = _allarga(_Lato.sopra, cima, sinistra, destra);
    fondo = _allarga(_Lato.sotto, fondo, sinistra, destra);
    sinistra = _allarga(_Lato.sinistra, sinistra, cima, fondo);
    destra = _allarga(_Lato.destra, destra, cima, fondo);
    // Prima di lato, e poi di sopra e di sotto: ognuno guarda solo tra gli altri
    for (var volta = 0; volta < 2; volta++) {
      sinistra = _stringi(_Lato.sinistra, sinistra, cima, fondo);
      destra = _stringi(_Lato.destra, destra, cima, fondo);
      cima = _stringi(_Lato.sopra, cima, sinistra, destra);
      fondo = _stringi(_Lato.sotto, fondo, sinistra, destra);
    }
    return (
      voto,
      [_angolo(sinistra, cima), _angolo(destra, cima), _angolo(destra, fondo), _angolo(sinistra, fondo)],
      [cima, destra, fondo, sinistra].any((l) => l.bordo),
    );
  }

  /// Un lato che non si è trovato è rimasto sul bordo della foto. Se tra il bordo e le scritte non c'è niente, come su un tavolo bianco
  /// quanto la carta, si stringe fino a poco prima: non si perde niente. Se invece le scritte arrivano fin lì, resta sul bordo.
  _Linea _stringi(_Lato l, _Linea n, _Linea prima, _Linea dopo) {
    if (!n.bordo) return n;
    final larga = l.fianco ? gw : gh, margine = larga * .03;
    var vuoto = 0;
    while (vuoto < larga * .6 && _scrittoA(l, n, -vuoto - 1, prima.a, dopo.a) < .012) {
      vuoto++;
    }
    return vuoto < margine * 1.7 ? n : _Linea(n.a + (vuoto - margine) * l.verso, 0);
  }

  /// La stessa linea, spostata e girata di poco dove il salto è più netto.
  _Linea _affina(_Lato l, _Linea n, _Linea prima, _Linea dopo) {
    if (n.bordo) return n;
    final da = prima.a, a = dopo.a;
    var migliore = n, voto = netto(l, n, da, a);
    for (var db = -4; db <= 4; db++) {
      for (var d = -4; d <= 4; d++) {
        final prova = _Linea(n.a + d, n.b + db * .0055, forza: n.forza), quanto = netto(l, prova, da, a);
        if (quanto > voto + .004) (migliore, voto) = (prova, quanto);
      }
    }
    return migliore;
  }

  /// Quanto è scritta la linea parallela a [n], [d] punti più in fuori, tra [da] e [a]: da 0 a 1.
  double _scrittoA(_Lato l, _Linea n, double d, double da, double a) {
    final lunga = l.fianco ? gh : gw, larga = l.fianco ? gw : gh, margine = (a - da) * .05;
    var quanti = 0, segni = 0;
    for (var q = da + margine; q < a - margine; q++) {
      final lungo = q.round(), p = (n.a + n.b * (q - lunga / 2) - d * l.verso).round();
      if (lungo < 0 || p < 0 || lungo >= lunga || p >= larga) continue;
      final i = l.fianco ? lungo * gw + p : p * gw + lungo;
      if (vero[i] == 0) continue;
      quanti++;
      segni += scritto[i];
    }
    return quanti < 5 ? 0 : segni / quanti;
  }

  /// La stessa linea, più in fuori se lì accanto c'è ancora qualcosa di scritto. Se lo sfondo è tutto un disegno non si può dire: allora
  /// il salto di luce è netto, e resta dov'è.
  _Linea _allarga(_Lato l, _Linea n, _Linea prima, _Linea dopo) {
    if (n.bordo) return n;
    final da = prima.a, a = dopo.a, quanto = l.fianco ? gw : gh, poco = _Linea(n.a - l.verso * 2.2, n.b);
    if (netto(l, n, da, a) > .8) return poco;
    final fuori = [for (var d = 0; d < 44; d++) _scrittoA(l, n, d.toDouble(), da, a)];
    // Una trama è scritta dappertutto; un testo finisce
    if (fuori.skip(24).fold(0.0, (s, v) => s + v) / 20 > .05) return poco;
    var ultimo = 0;
    for (var d = 0; d < 24; d++) {
      if (fuori[d] > .03 && fuori[d] < .75) ultimo = d;
    }
    return _Linea(n.a - l.verso * (ultimo == 0 ? 2.2 : min(ultimo + quanto * .008, 30)), n.b);
  }

  /// Dove si incontrano un fianco, x = a + b·(y − metà), e un lato corto, y = c + d·(x − metà).
  Offset _angolo(_Linea fianco, _Linea corto) {
    final x = (fianco.a + fianco.b * (corto.a - corto.b * gw / 2 - gh / 2)) / (1 - fianco.b * corto.b);
    return nellaFoto(x, corto.a + corto.b * (x - gw / 2));
  }
}

/// Due fianchi possibili, e riga per riga che cosa c'è in mezzo a loro e appena di lato. Finché c'è la carta il mezzo è più chiaro dei
/// lati, e scritto; dove finisce c'è lo stesso sfondo in mezzo e di lato. Una piega o un'ombra, invece, continuano a essere carta.
class _Fianchi {
  _Fianchi(this.g, this.s, this.d)
    : _mezzo = Float64List(g.gh),
      _sinistra = Float64List(g.gh),
      _destra = Float64List(g.gh),
      _chiaro = Float64List(g.gh + 1),
      _scritto = Float64List(g.gh + 1),
      _lati = Float64List(g.gh + 1),
      _ritmo = Float64List(g.gh + 1) {
    var pieno = 0.0, segni = 0.0, righe = 0;
    for (var y = 0; y < g.gh; y++) {
      final da = _x(s, y), a = _x(d, y);
      final (nm, cm, sm) = g.tratto(y, da + 3, a - 3);
      var chiaro = 0.0, scritto = 0.0;
      if (nm > 4) {
        // Un po' in là: appena fuori c'è l'ombra che fa la carta
        final (nl, cl, sl) = g.tratto(y, da - 22, da - 9);
        final (nr, cr, sr) = g.tratto(y, a + 9, a + 22);
        _mezzo[y] = sm / nm;
        if (nl > 0) _sinistra[y] = sl / nl;
        if (nr > 0) _destra[y] = sr / nr;
        // Con il lato che gli somiglia di più: di qua ci può essere il tavolo, e di là un altro foglio
        if (nl + nr > 3) chiaro = cm / nm - max(nl > 0 ? cl / nl : 0, nr > 0 ? cr / nr : 0);
        scritto = _mezzo[y] - max(_sinistra[y], _destra[y]);
        if ((y - g.gh / 2).abs() < g.gh * .14) {
          pieno += chiaro;
          segni += _mezzo[y];
          righe++;
        }
      }
      _chiaro[y + 1] = _chiaro[y] + chiaro;
      _scritto[y + 1] = _scritto[y] + scritto;
      _lati[y + 1] = _lati[y] + max(_sinistra[y], _destra[y]);
    }
    for (var y = 0; y < g.gh; y++) {
      var intorno = 0.0;
      for (var k = max(-4, -y); k <= min(4, g.gh - 1 - y); k++) {
        intorno += _mezzo[y + k];
      }
      _ritmo[y + 1] = _ritmo[y] + (_mezzo[y] - intorno / 9).abs();
    }
    _contrasto = righe == 0 ? 0 : pieno / righe;
    solito = righe == 0 ? 0 : segni / righe;
  }

  final _Girata g;
  final _Linea s, d;

  /// Quanto è scritta ogni riga: in mezzo, e nella striscia appena fuori da ogni fianco.
  final Float64List _mezzo, _sinistra, _destra;

  /// Le somme dall'alto: quanto il mezzo è più chiaro e più scritto dei lati, quanto sono scritti i lati, e quanto in mezzo le righe si
  /// alternano al vuoto. Una trama ha tanti segni, ma non quel ritmo.
  final Float64List _chiaro, _scritto, _lati, _ritmo;

  /// A metà foto: quanto il mezzo è più chiaro dei lati, e quanto è scritto.
  late final double _contrasto, solito;

  int _x(_Linea l, num y) => (l.a + l.b * (y - g.gh / 2)).round();

  double _media(Float64List somme, double da, double a) {
    final y0 = da.round().clamp(0, g.gh), y1 = a.round().clamp(0, g.gh);
    return y1 - y0 < 3 ? 0 : (somme[y1] - somme[y0]) / (y1 - y0);
  }

  /// Quanto è forte quel ritmo tra due altezze, rispetto a quanto c'è scritto.
  double righe(double da, double a) {
    var somma = 0.0;
    for (var y = da.round().clamp(0, g.gh), fine = a.round().clamp(0, g.gh); y < fine; y++) {
      somma += _mezzo[y];
    }
    return a - da < 10 || somma == 0 ? 0 : _media(_ritmo, da, a) * (a - da) / somma;
  }

  /// Quanto le righe scritte in mezzo continuano oltre un fianco: da 0 a 1. Una trama dello sfondo non va a tempo con loro.
  double continua(_Lato l, double da, double a) {
    if ((l == _Lato.sinistra ? s : d).bordo) return 0;
    final fuori = l == _Lato.sinistra ? _sinistra : _destra;
    final y0 = da.round().clamp(0, g.gh), y1 = a.round().clamp(0, g.gh), n = y1 - y0;
    if (n < 10) return 0;
    var m1 = 0.0, m2 = 0.0;
    for (var y = y0; y < y1; y++) {
      m1 += _mezzo[y];
      m2 += fuori[y];
    }
    m1 /= n;
    m2 /= n;
    var insieme = 0.0, solo = 0.0;
    for (var y = y0; y < y1; y++) {
      insieme += (_mezzo[y] - m1) * (fuori[y] - m2);
      solo += (_mezzo[y] - m1) * (_mezzo[y] - m1);
    }
    return solo <= 0 ? 0 : (insieme / solo * 1.6).clamp(0, 1);
  }

  /// Le linee migliori per il lato di sopra, o per quello di sotto, con il loro voto.
  List<(_Linea, double)> scelte(_Lato l, List<_Linea> linee) {
    final voti = [
      for (final n in [...linee, _bordo(l)]) (n, _voto(l, n)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return voti.take(4).toList();
  }

  double _voto(_Lato l, _Linea n) {
    final salto = g.netto(l, n, _x(s, n.a).toDouble(), _x(d, n.a).toDouble());
    if (n.bordo) return salto;
    double oltre(Float64List somme, double da, double a) =>
        l == _Lato.sopra ? _media(somme, n.a - a, n.a - da) : _media(somme, n.a + da, n.a + a);
    // Su uno sfondo liscio ogni segno conta, su uno pieno di segni conta il ritmo delle righe
    final liscio = oltre(_lati, 2, 30) < .04;
    final perso = liscio
        ? (oltre(_scritto, 2, 30) / max(.05, solito)).clamp(0.0, 1.0)
        : (oltre(_ritmo, 3, 30) / max(.02, _media(_ritmo, g.gh * .36, g.gh * .64)) * 1.3 - .3).clamp(0.0, 1.0);
    // Dove il foglio finisce si fermano anche i fianchi: se proseguono dritti quella è una piega
    final (da, a) = l == _Lato.sopra ? (n.a - 46, n.a - 5) : (n.a + 5, n.a + 46);
    final proseguono = [
      if (!s.bordo) g.netto(_Lato.sinistra, s, da, a),
      if (!d.bordo) g.netto(_Lato.destra, d, da, a),
    ].fold(1.0, min);
    final piega = s.bordo && d.bordo ? 0.0 : ((proseguono - .35) / .4).clamp(0.0, 1.0) * .6;
    // Se tra carta e sfondo c'è poco salto non dice niente
    if (_contrasto < .04) return salto * .7 + .15 - perso - piega;
    final carta = (oltre(_chiaro, 4, 24) / _contrasto).clamp(0.0, 1.0);
    // Se il salto è forte, e più in là è uguale ai lati, il foglio finisce lì: quei segni sono dello sfondo
    final sicuro = ((_contrasto - .1) / .2).clamp(0.0, 1.0) * (1 - carta);
    return salto * .7 + (1 - carta) * .3 - max(0, carta - .4) - perso * (1 - sicuro * .7) - piega;
  }

  /// La riga più lontana dove, tra i due fianchi, c'è ancora foto.
  _Linea _bordo(_Lato l) {
    for (var k = 0; k < g.gh; k++) {
      final y = l == _Lato.sopra ? k : g.gh - 1 - k;
      if (g.tratto(y, _x(s, y), _x(d, y)).$1 > 0) {
        return _Linea(l == _Lato.sopra ? y.toDouble() : y + 1.0, 0, bordo: true);
      }
    }
    return _Linea(l == _Lato.sopra ? 0 : g.gh.toDouble(), 0, bordo: true);
  }
}
