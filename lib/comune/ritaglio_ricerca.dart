// Dove sta uno scontrino in una foto.
//
// Il bordo della carta da solo non basta a trovarlo: una riga tratteggiata, una piega o l'ombra del telefono fanno un
// salto di luce anche più netto, e su un tavolo bianco il bordo quasi non si vede. Allora si prova un riquadro dopo
// l'altro, decine di migliaia, e a ognuno si dà un voto fatto di tanti indizi insieme:
//
// 1. la foto si dimezza e si tolgono le scritte, riempiendole con il chiaro che hanno intorno: resta la carta;
// 2. le righe scritte e i bordi dicono di quanto può pendere, e per ognuna di queste pendenze si raddrizza tutto;
// 3. raddrizzato, un foglio è quasi un rettangolo: per ogni lato si prendono le linee dove cambia di più la luce o la
//    tinta, e si provano tutti i riquadri che ci si possono fare;
// 4. quanto conta ogni indizio lo dice ritaglio_voto.dart, imparato da foto di scontrini veri;
// 5. il riquadro scelto si mette a posto, lato per lato.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'ritaglio.dart';
import 'ritaglio_voto.dart';

/// Cerca il foglio in una foto piccola, di [largo]×[alto] punti RGBA ([latoRicerca] per il lato lungo). Tra un passo e
/// l'altro aspetta [respiro], così la pagina non resta ferma.
Future<Foglio> cercaFoglio(Uint8List rgba, int largo, int alto, {Future<void> Function()? respiro}) async {
  const niente = (angoli: Angoli.interi, trovato: false, alBordo: false, sicuro: 0.0);
  if (min(largo, alto) < 40) return niente;
  final foto = FotoPiccola(rgba, largo, alto), buoni = <_Scelta>[];
  _Scelta? scelto, proposto;
  for (final (gradi, accordo) in foto.pendenze()) {
    await respiro?.call();
    final girata = Girata(foto, gradi, accordo);
    girata.riquadri((indizi, lati) {
      final v = voto(indizi), grande = indizi[Indizio.grandezza.index];
      final bordi = indizi[Indizio.bordoFianchi.index] + indizi[Indizio.bordoCorti.index];
      final quasi = v > (scelto?.voto ?? double.negativeInfinity) - 6;
      // Se alla fine vince tutta la foto, da dove cominciare a sistemarla a mano
      final propone = bordi <= .5 && grande < .85 && v > (proposto?.voto ?? double.negativeInfinity);
      if (!quasi && !propone) return;
      final questo = (voto: v, grande: grande, girata: girata, lati: lati());
      if (quasi) buoni.add(questo);
      if (v > (scelto?.voto ?? double.negativeInfinity)) scelto = questo;
      if (propone) proposto = questo;
    });
  }
  // Un angolo appena fuori dalla foto si ferma al bordo, se no nel taglio resterebbe uno spicchio bianco
  double fermo(double x) => x < 0 && x > -.06 ? 0 : (x > 1 && x < 1.06 ? 1 : x);
  Angoli finito(_Scelta r) => Angoli([
    for (final o in r.girata.angoli(r.girata.rifinisci(r.lati))) Offset(fermo(o.dx / largo), fermo(o.dy / alto)),
  ]);
  final migliore = scelto, altro = proposto;
  if (migliore == null) return niente;
  final alBordo = migliore.girata.scrittoFinoAlBordo(migliore.lati);
  if (migliore.grande > .93) {
    if (foto.tuttaScritta) return (angoli: Angoli.interi, trovato: true, alBordo: alBordo, sicuro: 1.0);
    // Troppo lontano dal voto di tutta la foto, l'altro è solo un riquadro a caso
    final buono = altro != null && altro.voto > migliore.voto - 10;
    return (angoli: buono ? finito(altro) : Angoli.interi, trovato: false, alBordo: false, sicuro: 0.0);
  }

  // Quanto è sicuro: che parte dei voti va a riquadri che in pratica sono lo stesso
  final suoi = migliore.girata.angoli(migliore.lati), vicino = max(largo, alto) * .05;
  var stessi = 0.0, tutti = 0.0;
  for (final b in buoni) {
    if (b.voto < migliore.voto - 6) continue;
    final peso = exp(b.voto - migliore.voto), angoli = b.girata.angoli(b.lati);
    tutti += peso;
    if ([for (final (i, o) in angoli.indexed) (o - suoi[i]).distance].every((d) => d < vicino)) stessi += peso;
  }
  return (angoli: finito(migliore), trovato: true, alBordo: alBordo, sicuro: stessi / tutti);
}

/// Un riquadro che piace: il suo voto, quanta foto prende, e da dove viene.
typedef _Scelta = ({double voto, double grande, Girata girata, List<Linea> lati});

const _quantiColori = 16;

/// La foto a metà grandezza e senza scritte: la luce e la tinta della carta, di che colore è ogni punto, e dove c'è
/// scritto.
class FotoPiccola {
  FotoPiccola(this._rgba, this._largo, this._alto) : w = _largo >> 1, h = _alto >> 1 {
    final n = w * h,
        chiari = [for (var c = 0; c < 3; c++) Uint8List(n)],
        scuri = [for (var c = 0; c < 3; c++) Uint8List(n)];
    // Di ogni quattro punti il più chiaro, che è carta, e il più scuro di ogni canale, che può essere inchiostro
    for (var i = 0; i < n; i++) {
      var meglio = -1, dove = 0, r = 255, g = 255, b = 255;
      for (var k = 0; k < 4; k++) {
        final p = ((i ~/ w * 2 + (k >> 1)) * _largo + i % w * 2 + (k & 1)) * 4;
        final cr = _rgba[p], cg = _rgba[p + 1], cb = _rgba[p + 2];
        if (cr + cg + cb > meglio) (meglio, dove) = (cr + cg + cb, p);
        r = min(r, cr);
        g = min(g, cg);
        b = min(b, cb);
      }
      for (var c = 0; c < 3; c++) {
        chiari[c][i] = _rgba[dove + c];
      }
      scuri[0][i] = r;
      scuri[1][i] = g;
      scuri[2][i] = b;
    }
    _carta = [for (final c in chiari) _vicini(_vicini(c, piu: true), piu: false)];
    luce = Float32List(n);
    rosso = Float32List(n);
    blu = Float32List(n);
    segno = Uint8List(n);
    final tratto = Float32List(n);
    for (var i = 0; i < n; i++) {
      final r = _carta[0][i], g = _carta[1][i], b = _carta[2][i], somma = r + g + b + 24;
      // Un logaritmo: un'ombra non cambia i salti tra una cosa e l'altra
      luce[i] = log(somma / 3);
      rosso[i] = (r - g) / somma * 4;
      blu[i] = (2 * b - r - g) / somma * 2;
      for (var c = 0; c < 3; c++) {
        tratto[i] = max(tratto[i], 1 - (scuri[c][i] + 4) / (_carta[c][i] + 4));
      }
    }
    // Quello che per una foto è grana, per un'altra è già una scritta sbiadita: le soglie si adattano
    final grana = _mediana(tratto);
    for (var i = 0; i < n; i++) {
      segno[i] = ((tratto[i] - grana * 1.6 - .018) / (.1 + grana) * 255).clamp(0, 255).toInt();
    }
    final salti = Float32List(n), tinte = Float32List(n);
    for (var y = 3; y < h - 3; y++) {
      for (var x = 3; x < w - 3; x++) {
        final i = y * w + x, a = (x + y).isEven ? 1 : w;
        double salto(Float32List v) =>
            (v[i + a] + v[i + 2 * a] + v[i + 3 * a] - v[i - a] - v[i - 2 * a] - v[i - 3 * a]).abs() / 3;
        salti[i] = salto(luce);
        tinte[i] = salto(rosso) + salto(blu);
      }
    }
    scalaLuce = (_mediana(salti) * 5).clamp(.02, .14);
    scalaTinta = (_mediana(tinte) * 5).clamp(.03, .25);
    _raggruppa();
  }

  final Uint8List _rgba;
  final int _largo, _alto;

  /// Quanto è larga e alta, a metà.
  final int w, h;

  /// Quanto è chiaro ogni punto, senza le scritte; e la tinta, che con un'ombra non cambia.
  late final Float32List luce, rosso, blu;

  /// Quanto è scritto ogni punto, da 0 a 255.
  late final Uint8List segno;

  /// Di che gruppo di colori è ogni punto.
  late final Uint8List colore;

  /// Di quanto devono cambiare la luce e la tinta, in questa foto, perché sia un bordo e non grana.
  late final double scalaLuce, scalaTinta;

  late final List<Uint8List> _carta;

  /// Le scritte prendono quasi tutta la foto, in largo e in alto: non c'è un tavolo da togliere, è già solo lo scontrino.
  bool get tuttaScritta {
    final colonne = Int32List(w), righe = Int32List(h);
    var tutti = 0;
    for (var i = 0; i < segno.length; i++) {
      if (segno[i] < 90) continue;
      colonne[i % w]++;
      righe[i ~/ w]++;
      tutti++;
    }
    // Da dove a dove, lasciando fuori pochi segni per parte: possono essere un granello di polvere
    double copre(Int32List v) {
      var fino = 0, da = -1, a = -1;
      for (var i = 0; i < v.length; i++) {
        fino += v[i];
        if (da < 0 && fino > tutti * .04) da = i;
        if (fino <= tutti * .96) a = i;
      }
      return (a - da) / v.length;
    }

    return tutti > 0 && copre(colonne) > .76 && copre(righe) > .65;
  }

  /// Ogni punto diventa il più grande, o il più piccolo, dei suoi vicini.
  Uint8List _vicini(Uint8List da, {required bool piu}) {
    var qui = da;
    for (final (passo, lungo) in [(1, w), (w, h)]) {
      final su = Uint8List(w * h);
      for (var i = 0; i < su.length; i++) {
        final p = i ~/ passo % lungo;
        var v = qui[i];
        for (var k = max(-3, -p), u = min(3, lungo - 1 - p); k <= u; k++) {
          final o = qui[i + k * passo];
          if (piu ? o > v : o < v) v = o;
        }
        su[i] = v;
      }
      qui = su;
    }
    return qui;
  }

  static double _mediana(Float32List v) {
    final conta = Int32List(1001);
    for (final x in v) {
      conta[min(1000, (x * 1000).round())]++;
    }
    var fino = 0, k = 0;
    while (k < 1000 && (fino += conta[k]) * 2 < v.length) {
      k++;
    }
    return k / 1000;
  }

  /// Mette i punti in pochi gruppi, per colore: si divide ogni volta il gruppo più sparso, e alla fine si aggiusta.
  void _raggruppa() {
    final canali = [luce, rosso, blu];
    final campione = [
      for (var y = 0; y < h; y += 2)
        for (var x = y >> 1 & 1; x < w; x += 2) y * w + x,
    ];

    /// Quanto è sparso un gruppo, lungo quale canale, e dove ha il mezzo.
    (double, int, double) sparso(List<int> gruppo) {
      var peggio = (0.0, 0, 0.0);
      for (final (c, v) in canali.indexed) {
        var somma = 0.0, quadrati = 0.0;
        for (final i in gruppo) {
          somma += v[i];
          quadrati += v[i] * v[i];
        }
        final media = somma / gruppo.length, tanto = quadrati - media * somma;
        if (tanto > peggio.$1) peggio = (tanto, c, media);
      }
      return peggio;
    }

    final gruppi = [campione], misure = [sparso(campione)];
    while (gruppi.length < _quantiColori) {
      var k = 0;
      for (var i = 1; i < gruppi.length; i++) {
        if (misure[i].$1 > misure[k].$1) k = i;
      }
      final (tanto, c, media) = misure[k];
      final sotto = <int>[], sopra = <int>[];
      for (final i in gruppi[k]) {
        (canali[c][i] < media ? sotto : sopra).add(i);
      }
      if (tanto < 1e-4 || sotto.isEmpty || sopra.isEmpty) break;
      gruppi[k] = sotto;
      misure[k] = sparso(sotto);
      gruppi.add(sopra);
      misure.add(sparso(sopra));
    }
    final n = gruppi.length, centri = Float64List(n * 3);
    for (final (k, gruppo) in gruppi.indexed) {
      for (var c = 0; c < 3; c++) {
        centri[k * 3 + c] = gruppo.fold(0.0, (s, i) => s + canali[c][i]) / gruppo.length;
      }
    }
    int vicino(int i) {
      final l = luce[i], r = rosso[i], b = blu[i];
      var meglio = double.infinity, quale = 0;
      for (var k = 0, o = 0; k < n; k++, o += 3) {
        final dl = l - centri[o], dr = r - centri[o + 1], db = b - centri[o + 2], d = dl * dl + dr * dr + db * db;
        if (d < meglio) (meglio, quale) = (d, k);
      }
      return quale;
    }

    for (var volta = 0; volta < 4; volta++) {
      final somme = Float64List(n * 4);
      for (final i in campione) {
        final k = vicino(i) * 4;
        somme[k]++;
        for (var c = 0; c < 3; c++) {
          somme[k + c + 1] += canali[c][i];
        }
      }
      for (var k = 0; k < n; k++) {
        if (somme[k * 4] == 0) continue;
        for (var c = 0; c < 3; c++) {
          centri[k * 3 + c] = somme[k * 4 + c + 1] / somme[k * 4];
        }
      }
    }
    colore = Uint8List(w * h);
    for (var i = 0; i < colore.length; i++) {
      colore[i] = vicino(i);
    }
  }

  /// Di quanto può pendere, in gradi, e quanto sono d'accordo le righe scritte, da 0 a 1. La prima è quella che dicono
  /// loro.
  List<(double gradi, double accordo)> pendenze() {
    const massima = 34;
    // Quando le righe sono dritte, a guardarle di lato si alternano fasce piene e vuote: valgono i versi con le fasce
    // più nette
    final xs = <double>[], ys = <double>[], pesi = <double>[];
    for (var y = _alto ~/ 10; y < _alto * 9 ~/ 10; y++) {
      for (var x = _largo ~/ 10; x < _largo * 9 ~/ 10; x++) {
        final int p = (y * _largo + x) * 4, i = min(h - 1, y >> 1) * w + min(w - 1, x >> 1);
        var forte = 0.0;
        for (var c = 0; c < 3; c++) {
          forte = max(forte, 1 - (_rgba[p + c] + 4) / (_carta[c][i] + 4));
        }
        if (forte < .13) continue;
        final dx = x - _largo / 2, dy = y - _alto / 2;
        xs.add(dx);
        ys.add(dy);
        // Quello che sta in mezzo alla foto conta di più
        pesi.add(exp(-pow(dx / (_largo * .3), 2) - pow(dy / (_alto * .36), 2)) * min(1, (forte - .08) / .15));
      }
    }
    final fasce = Float64List(_largo + _alto + 4);
    double nette(double gradi) {
      fasce.fillRange(0, fasce.length, 0);
      final c = cos(gradi * pi / 180), s = sin(gradi * pi / 180), mezzo = fasce.length / 2;
      for (var i = 0; i < xs.length; i++) {
        final v = ys[i] * c - xs[i] * s + mezzo, sotto = v.floor();
        fasce[sotto] += (1 - (v - sotto)) * pesi[i];
        fasce[sotto + 1] += (v - sotto) * pesi[i];
      }
      var somma = 0.0;
      for (var i = 5; i < fasce.length - 5; i++) {
        final d = fasce[i - 2] + fasce[i - 1] + fasce[i] - fasce[i + 1] - fasce[i + 2] - fasce[i + 3];
        somma += d * d;
      }
      return somma;
    }

    final righe = [for (var g = -massima; g <= massima; g++) nette(g.toDouble())];
    // I bordi: ogni punto dice da che parte cambia la luce, e i quattro lati di un foglio dicono tutti la stessa cosa
    final bordi = Float64List(massima * 2 + 5);
    for (var y = 2; y < h - 2; y++) {
      for (var x = 2; x < w - 2; x++) {
        final i = y * w + x;
        double salto(int a, int b) =>
            luce[i + a] - luce[i - a] + (luce[i + a + b] - luce[i - a + b] + luce[i + a - b] - luce[i - a - b]) / 2;
        final gx = salto(1, w), gy = salto(w, 1), forza = sqrt(gx * gx + gy * gy);
        if (forza < .06) continue;
        var g = atan2(gy, gx) * 180 / pi;
        while (g > 45) {
          g -= 90;
        }
        while (g <= -45) {
          g += 90;
        }
        final k = g.round() + massima + 2;
        if (k >= 2 && k < bordi.length - 2) bordi[k] += min(forza, .5);
      }
    }
    final lisci = [
      for (var i = 2; i < bordi.length - 2; i++)
        bordi[i] * 3 + (bordi[i - 1] + bordi[i + 1]) * 2 + bordi[i - 2] + bordi[i + 2],
    ];
    List<int> cime(List<double> v) => ([
      for (var i = 0; i < v.length; i++)
        if ([-2, -1, 1, 2].every((k) => i + k < 0 || i + k >= v.length || v[i] >= v[i + k])) i,
    ]..sort((a, b) => v[b].compareTo(v[a]))).take(2).toList();

    final massimo = righe.reduce(max), scelte = <(double, double)>[];
    void aggiungi(double g) {
      if (scelte.any((s) => (s.$1 - g).abs() < 1.6)) return;
      final quanto = massimo <= 0 ? 0.0 : righe[(g.round() + massima).clamp(0, righe.length - 1)] / massimo;
      scelte.add((g, scelte.isEmpty ? 1 : min(.99, quanto)));
    }

    for (final i in cime(righe)) {
      if (massimo <= 0 || righe[i] < massimo * .2) continue;
      final prove = [for (var d = -.75; d <= .75; d += .25) i - massima + d];
      aggiungi(prove.map((g) => (g, nette(g))).reduce((a, b) => b.$2 > a.$2 ? b : a).$1);
    }
    for (final i in cime(lisci)) {
      aggiungi((i - massima).toDouble());
    }
    if (massimo <= 0) aggiungi(0);
    return scelte;
  }
}

/// Una linea quasi dritta: per i fianchi x = a + b·(y − metà), per gli altri due lati y = a + b·(x − metà). [bordo]: è
/// dove finisce la foto, e il foglio può continuare.
class Linea {
  const Linea(this.a, this.b, {this.bordo = false});

  final double a, b;
  final bool bordo;
}

/// n·ln n, per non rifare milioni di logaritmi.
final _nln = () {
  final t = Float64List(70000);
  for (var i = 2; i < t.length; i++) {
    t[i] = i * log(i);
  }
  return t;
}();

/// La foto girata finché le righe scritte sono orizzontali. I lati sono sempre in quest'ordine: sinistra, destra,
/// sopra, sotto.
class Girata {
  Girata(this._foto, double gradi, this._accordo) : _c = cos(gradi * pi / 180), _s = sin(gradi * pi / 180) {
    final FotoPiccola(:w, :h) = _foto;
    _w = (w * _c.abs() + h * _s.abs()).ceil();
    _h = (w * _s.abs() + h * _c.abs()).ceil();
    final n = _w * _h;
    _luce = Float32List(n);
    _rosso = Float32List(n);
    _blu = Float32List(n);
    _segno = Uint8List(n);
    _colore = Uint8List(n)..fillRange(0, n, _fuori);
    for (var y = 0; y < _h; y++) {
      for (var x = 0, i = y * _w; x < _w; x++, i++) {
        final dx = x + .5 - _w / 2, dy = y + .5 - _h / 2;
        final fx = (dx * _c - dy * _s + w / 2).floor(), fy = (dx * _s + dy * _c + h / 2).floor();
        if (fx < 0 || fy < 0 || fx >= w || fy >= h) continue;
        final da = fy * w + fx;
        _luce[i] = _foto.luce[da];
        _rosso[i] = _foto.rosso[da];
        _blu[i] = _foto.blu[da];
        _segno[i] = _foto.segno[da];
        _colore[i] = _foto.colore[da];
      }
    }
    _testo = _cercaTesto();
  }

  final FotoPiccola _foto;
  final double _accordo, _c, _s;
  late final int _w, _h;
  late final Float32List _luce, _rosso, _blu;
  late final Uint8List _segno, _testo;

  /// Il gruppo di colori di ogni punto; [_fuori] negli angoli che avanzano, dove non c'è la foto.
  late final Uint8List _colore;
  static const _fuori = 255;

  /// Un testo è fatto di righe: guardandolo di lato si alternano fasce scritte e vuote. Una trama ha tanti segni, ma
  /// non quel ritmo. Per ogni punto quanto ne fa parte, da 0 a 255.
  Uint8List _cercaTesto() {
    final fascia = Float32List(_w * _h), somma = Int32List(_w + 1), su = Uint8List(_w * _h);
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        somma[x + 1] = somma[x] + _segno[y * _w + x];
      }
      for (var x = 0; x < _w; x++) {
        final a = max(0, x - 5), b = min(_w, x + 6);
        fascia[y * _w + x] = (somma[b] - somma[a]) / (b - a);
      }
    }
    for (var x = 0; x < _w; x++) {
      var corsa = 0.0;
      for (var y = -4; y < _h; y++) {
        if (y + 4 < _h) corsa += fascia[(y + 4) * _w + x];
        if (y >= 5) corsa -= fascia[(y - 5) * _w + x];
        if (y < 0) continue;
        final i = y * _w + x, media = corsa / (min(_h - 1, y + 4) - max(0, y - 4) + 1);
        su[i] = min(255, (fascia[i] - media).abs() * 2.2).toInt();
      }
    }
    return su;
  }

  /// Quello che si guarda in ogni punto per dire se può stare sul lato [k], messo in fila: se c'è la foto; quanto si
  /// vede il bordo, per com'è questa foto e in assoluto; quanto cambia la luce, poco e tanto, e la tinta; e se c'è un
  /// filo d'ombra.
  static const _vero = 0, _visto = 1, _netto = 2, _lucePoco = 3, _luceTanto = 4, _tinta = 5, _filo = 6, _misure = 7;

  Float32List _guarda(int k) {
    final fianco = k < 2, passo = (fianco ? 1 : _w) * (k.isEven ? 1 : -1), altro = (fianco ? _w : 1) * _misure;
    final fine = fianco ? _w : _h, lungo = fianco ? _h : _w;
    final grezzo = Float32List(_w * _h * _misure), su = Float32List(_w * _h * _misure);
    for (var p = 4; p < fine - 4; p++) {
      for (var q = 0; q < lungo; q++) {
        final i = fianco ? q * _w + p : p * _w + q;
        if (_colore[i] == _fuori || _colore[i - 3 * passo] == _fuori || _colore[i + 3 * passo] == _fuori) continue;
        // Tra i tre punti di dentro e i tre di fuori
        double cambia(Float32List v) =>
            (v[i + passo] + v[i + 2 * passo] + v[i + 3 * passo] - v[i - passo] - v[i - 2 * passo] - v[i - 3 * passo]) /
            3;
        final l = cambia(_luce), t = cambia(_rosso).abs() + cambia(_blu).abs(), o = i * _misure;
        final filo = max(_segno[i], max(_segno[i - passo], _segno[i + passo])) / 255;
        final poco = min(1.0, l.abs() / .1), tanto = min(1.0, l.abs() / .7), tinta = min(1.0, t / .25);
        // La carta di solito è più chiara di quello che ha intorno: se è più scura conta un po' meno
        final suo = min(1.0, l.abs() / _foto.scalaLuce) * (l < 0 ? .45 : .6);
        grezzo[o + _vero] = 1;
        grezzo[o + _visto] = max(min(1, suo + min(1, t / _foto.scalaTinta) * .45 + tanto * .4), filo * .5);
        grezzo[o + _netto] = max(min(1, (poco * .5 + tanto * .4 + tinta * .5) * (l < 0 ? .7 : 1)), filo * .45);
        grezzo[o + _lucePoco] = poco;
        grezzo[o + _luceTanto] = tanto;
        grezzo[o + _tinta] = tinta;
        grezzo[o + _filo] = filo;
      }
    }
    // Un po' di media lungo il lato, contro la grana
    for (var i = 0; i < _w * _h; i++) {
      final o = i * _misure, q = fianco ? i ~/ _w : i % _w;
      if (grezzo[o] == 0 || q < 2 || q >= lungo - 2) continue;
      for (var m = o; m < o + _misure; m++) {
        su[m] = (grezzo[m - 2 * altro] + grezzo[m - altro] + grezzo[m] + grezzo[m + altro] + grezzo[m + 2 * altro]) / 5;
      }
      su[o] = 1;
    }
    return su;
  }

  /// Le linee che possono essere il lato [k], dalle più nette; per ultima dove finisce la foto.
  List<Linea> _linee(int k, Float32List punti) {
    final fianco = k < 2,
        lunga = fianco ? _h : _w,
        larga = fianco ? _w : _h,
        passo = fianco ? _w : 1,
        altro = fianco ? 1 : _w;
    final trovate = <(double, Linea)>[];
    for (var i = -6; i <= 6; i++) {
      final b = i * .025;
      for (var a = 4; a < larga - 4; a++) {
        // Il tratto migliore: un lato può vedersi solo in parte
        var corsa = 0.0, migliore = 0.0;
        for (var q = 2; q < lunga - 2; q += 2) {
          final p = (a + b * (q - lunga / 2)).round();
          corsa = max(0, corsa + (p < 0 || p >= larga ? 0 : punti[(q * passo + p * altro) * _misure + _visto]) - .22);
          migliore = max(migliore, corsa);
        }
        if (migliore > lunga * .02) trovate.add((migliore, Linea(a.toDouble(), b)));
      }
    }
    trovate.sort((x, y) => y.$1.compareTo(x.$1));
    final tenute = <Linea>[];
    for (final (_, n) in trovate) {
      if (tenute.any((t) => (t.a - n.a).abs() < 3 && ((t.b - n.b) * lunga * .3).abs() < 4)) continue;
      tenute.add(n);
      if (tenute.length == 12) break;
    }
    return tenute..add(Linea(k.isEven ? 0 : larga.toDouble(), 0, bordo: true));
  }

  /// Lungo una linea, la somma di ogni misura dall'inizio fino a ogni punto: con quella la media di un tratto non costa
  /// niente.
  Float64List _lungo(int k, Linea n, Float32List punti) {
    final fianco = k < 2, lunga = fianco ? _h : _w, larga = fianco ? _w : _h, su = Float64List((lunga + 1) * _misure);
    for (var q = 0; q < lunga; q++) {
      final p = (n.a + n.b * (q - lunga / 2)).round(), o = q * _misure;
      final vero = !n.bordo && p >= 0 && p < larga, i = vero ? (fianco ? q * _w + p : p * _w + q) * _misure : 0;
      for (var m = 0; m < _misure; m++) {
        su[o + _misure + m] = su[o + m] + (vero && punti[i] > 0 ? punti[i + m] : 0);
      }
    }
    return su;
  }

  /// Tutti i riquadri possibili, uno alla volta, a [ognuno]: gli indizi, che valgono solo lì per lì, e i quattro lati.
  void riquadri(void Function(Float64List indizi, List<Linea> Function() lati) ognuno) {
    final punti = [for (var k = 0; k < 4; k++) _guarda(k)];
    final [sinistre, destre, cime, fondi] = [for (var k = 0; k < 4; k++) _linee(k, punti[k])];
    final somme = [
      for (final (k, linee) in [sinistre, destre, cime, fondi].indexed) [for (final n in linee) _lungo(k, n, punti[k])],
    ];

    // Per ogni fianco, quanti punti di ogni colore ha a sinistra, dall'alto fino a ogni riga; e poi quanti in tutto, e
    // il testo
    const punto = _quantiColori, testo = _quantiColori + 1, voci = _quantiColori + 2;
    final fianchi = [...sinistre, ...destre], riga = voci * fianchi.length;
    final conte = Int32List(riga * (_h + 1)), qui = Int32List(voci);
    for (var y = 0; y < _h; y++) {
      final ordine = [for (final (k, n) in fianchi.indexed) ((n.a + n.b * (y - _h / 2)).round().clamp(0, _w), k)]
        ..sort((a, b) => a.$1.compareTo(b.$1));
      qui.fillRange(0, voci, 0);
      var x = 0;
      for (final (fino, k) in ordine) {
        for (; x < fino; x++) {
          final i = y * _w + x;
          if (_colore[i] == _fuori) continue;
          qui[_colore[i]]++;
          qui[punto]++;
          qui[testo] += _testo[i];
        }
        for (var c = 0, o = y * riga + k * voci; c < voci; c++, o++) {
          conte[o + riga] = conte[o] + qui[c];
        }
      }
    }
    // L'ultimo fianco è il bordo destro della foto: a sinistra c'è tutto
    final tutto = (fianchi.length - 1) * voci, fondo = _h * riga, totale = conte[fondo + tutto + punto];

    final v = Float64List(Indizio.values.length), medie = Float64List(4 * _misure);

    /// Le medie lungo il lato [k], sulla sua linea [quale], tra [da] e [a].
    void media(int k, int quale, double da, double a) {
      final lunga = k < 2 ? _h : _w,
          q0 = da.round().clamp(0, lunga) * _misure,
          q1 = a.round().clamp(0, lunga) * _misure;
      final s = somme[k][quale], veri = q1 > q0 ? s[q1] - s[q0] : 0.0, almeno = (q1 - q0) / _misure / 2;
      for (var m = 1; m < _misure; m++) {
        medie[k * _misure + m] = veri < 1 ? 0 : (s[q1 + m] - s[q0 + m]) / max(veri, almeno);
      }
    }

    double due(int k, int m) => (medie[k * _misure + m] + medie[(k + 1) * _misure + m]) / 2;
    double fascia(int k, double da, double a) {
      double uno(int k) => ((medie[k * _misure + _visto] - da) / (a - da)).clamp(0, 1);
      return (uno(k) + uno(k + 1)) / 2;
    }

    for (final (ks, s) in sinistre.indexed) {
      for (final (kd, d) in destre.indexed) {
        if (d.a - s.a < _w * .12 || s.a > _w * .66 || d.a < _w * .34) continue;
        if (!s.bordo && !d.bordo && (s.b - d.b).abs() > .23) continue;
        final xc = (s.a + d.a) / 2 - _w / 2, os = ks * voci, od = (sinistre.length + kd) * voci;
        for (final (kc, c) in cime.indexed) {
          final yc = c.a + c.b * xc;
          if (yc > _h * .7) continue;
          for (final (kf, f) in fondi.indexed) {
            final yf = f.a + f.b * xc, tuttaLaFoto = s.bordo && d.bordo && c.bordo && f.bordo;
            if (yf - yc < _h * .15 || yf < _h * .3) continue;
            if (!c.bordo && !f.bordo && (c.b - f.b).abs() > .23) continue;
            // Senza nemmeno un bordo visto conta solo il verso delle righe scritte
            if (tuttaLaFoto && _accordo < 1) continue;
            final r0 = yc.round().clamp(0, _h) * riga, r1 = yf.round().clamp(0, _h) * riga;
            int tra(int voce, int da, int a) =>
                conte[a + od + voce] - conte[da + od + voce] - conte[a + os + voce] + conte[da + os + voce];
            final dentro = max(0, tra(punto, r0, r1)), fuori = totale - dentro;
            if (dentro < totale * .02) continue;

            // Quanto, sapendo il colore di un punto, si sa se è dentro o fuori: 0 niente, 1 tutto
            var separa = _nln[totale] - _nln[dentro] - _nln[fuori];
            final dubbio = separa;
            for (var k = 0; k < _quantiColori; k++) {
              final n = conte[fondo + tutto + k], m = tra(k, r0, r1).clamp(0, n);
              separa += _nln[m] + _nln[n - m] - _nln[n];
            }
            media(0, ks, yc, yf);
            media(1, kd, yc, yf);
            media(2, kc, s.a + s.b * (yc - _h / 2), d.a + d.b * (yc - _h / 2));
            media(3, kf, s.a + s.b * (yf - _h / 2), d.a + d.b * (yf - _h / 2));

            // Il testo fuori. Una trama è scritta tutto intorno allo stesso modo, un testo tagliato da una parte sola
            final scritto = max(0, tra(testo, r0, r1)), denso = scritto / dentro + 4;
            var piu = 0.0, meno = double.infinity, parti = 0;
            void parte(int punti, int testo) {
              if (punti < totale * .015) return;
              parti++;
              final r = min(1.0, max(0, testo) / punti / denso);
              piu = max(piu, r);
              meno = min(meno, r);
            }

            int riga1(int o, int voce) => conte[r1 + o + voce] - conte[r0 + o + voce];
            parte(riga1(os, punto), riga1(os, testo));
            parte(riga1(tutto, punto) - riga1(od, punto), riga1(tutto, testo) - riga1(od, testo));
            parte(conte[r0 + tutto + punto], conte[r0 + tutto + testo]);
            parte(totale - conte[r1 + tutto + punto], conte[fondo + tutto + testo] - conte[r1 + tutto + testo]);
            double oltre(double da, double a) {
              final q0 = da.round().clamp(0, _h) * riga, q1 = a.round().clamp(0, _h) * riga;
              if (q1 - q0 < 3 * riga) return 0;
              final n = tra(punto, q0, q1);
              return n <= 0 ? 0 : min(1, max(0, tra(testo, q0, q1)) / n / denso);
            }

            double prosegue(double da, double a) {
              final q0 = da.round().clamp(0, _h) * _misure, q1 = a.round().clamp(0, _h) * _misure;
              var meno = double.infinity;
              for (final somma in [if (!s.bordo) somme[0][ks], if (!d.bordo) somme[1][kd]]) {
                final veri = q1 > q0 ? somma[q1] - somma[q0] : 0;
                if (veri >= 4) meno = min(meno, (somma[q1 + _visto] - somma[q0 + _visto]) / veri);
              }
              return meno.isInfinite ? 0 : meno;
            }

            var peggiore = 1.0;
            for (final (k, l) in [s, d, c, f].indexed) {
              if (!l.bordo) peggiore = min(peggiore, medie[k * _misure + _netto]);
            }
            double quanti(Linea a, Linea b) => ((a.bordo ? 1 : 0) + (b.bordo ? 1 : 0)) / 2;

            v[Indizio.colore.index] = dubbio < .02 * totale ? 0 : separa / dubbio;
            v[Indizio.fianchiPoco.index] = fascia(0, 0, .3);
            v[Indizio.fianchiMedio.index] = fascia(0, .3, .6);
            v[Indizio.fianchiMolto.index] = fascia(0, .6, 1);
            v[Indizio.cortiPoco.index] = fascia(2, 0, .3);
            v[Indizio.cortiMedio.index] = fascia(2, .3, .6);
            v[Indizio.cortiMolto.index] = fascia(2, .6, 1);
            v[Indizio.luceFianchi.index] = due(0, _lucePoco);
            v[Indizio.luceCorti.index] = due(2, _lucePoco);
            v[Indizio.luceForte.index] = (due(0, _luceTanto) + due(2, _luceTanto)) / 2;
            v[Indizio.tintaForte.index] = (due(0, _tinta) + due(2, _tinta)) / 2;
            v[Indizio.filoFianchi.index] = due(0, _filo);
            v[Indizio.filoCorti.index] = due(2, _filo);
            v[Indizio.bordoFianchi.index] = quanti(s, d);
            v[Indizio.bordoCorti.index] = quanti(c, f);
            v[Indizio.grandezza.index] = dentro / totale;
            v[Indizio.grandezzaLog.index] = log(dentro / totale);
            v[Indizio.lontano.index] = sqrt(pow(xc / _w, 2) + pow((yc + yf) / 2 / _h - .5, 2));
            v[Indizio.accordo.index] = _accordo;
            v[Indizio.largo.index] = max(0, log((d.a - s.a) / (yf - yc)));
            v[Indizio.tuttaLaFoto.index] = tuttaLaFoto ? 1 : 0;
            v[Indizio.peggiore.index] = peggiore;
            // Con una parte sola non c'è un «tutto intorno»: se lì è scritto, è testo tagliato
            final intorno = parti < 2 ? 0.0 : meno;
            v[Indizio.testoDaUnaParte.index] = piu - intorno;
            v[Indizio.testoIntorno.index] = intorno;
            v[Indizio.testoFuori.index] = fuori < totale * .02
                ? 0
                : min(1, max(0, conte[fondo + tutto + testo] - scritto) / fuori / denso);
            v[Indizio.testoOltre.index] =
                ((c.bordo ? 0 : oltre(yc - 26, yc - 3)) + (f.bordo ? 0 : oltre(yf + 3, yf + 26))) / 2;
            v[Indizio.fianchiOltre.index] =
                ((c.bordo ? 0 : prosegue(yc - _h * .1, yc - 2)) + (f.bordo ? 0 : prosegue(yf + 2, yf + _h * .1))) / 2;
            ognuno(v, () => [s, d, c, f]);
          }
        }
      }
    }
  }

  /// Dove si incontrano i quattro [lati], in punti della foto grande: in alto a sinistra, e poi girando come un
  /// orologio.
  List<Offset> angoli(List<Linea> lati) {
    final [s, d, c, f] = lati;
    return [
      for (final (fianco, corto) in [(s, c), (d, c), (d, f), (s, f)])
        () {
          final x = (fianco.a + fianco.b * (corto.a - corto.b * _w / 2 - _h / 2)) / (1 - fianco.b * corto.b);
          final dx = x - _w / 2, dy = corto.a + corto.b * dx - _h / 2;
          return Offset(dx * _c - dy * _s + _foto.w / 2, dx * _s + dy * _c + _foto.h / 2) * 2;
        }(),
    ];
  }

  // ------------------------------------------------------------------ gli ultimi ritocchi

  /// Il riquadro scelto, messo a posto: ogni lato dove il salto è più netto, e un po' più in fuori se la carta fa la
  /// pancia.
  List<Linea> rifinisci(List<Linea> lati) {
    final l = [...lati];
    for (var volta = 0; volta < 2; volta++) {
      for (var k = 0; k < 4; k++) {
        if (!l[k].bordo) l[k] = _affina(k, l[k], _tra(k, l));
      }
    }
    for (var k = 0; k < 4; k++) {
      if (!l[k].bordo) l[k] = _comprendi(k, l[k], _tra(k, l));
    }
    return l;
  }

  /// Se il riquadro finisce dove finisce la foto, e lì è ancora scritto: allora manca un pezzo.
  bool scrittoFinoAlBordo(List<Linea> lati) {
    for (final (k, n) in lati.indexed) {
      if (!n.bordo) continue;
      final (da, a) = _tra(k, lati);
      final fianco = k < 2, fine = fianco ? _w : _h, lunga = fianco ? _h : _w;
      var punti = 0, scritti = 0;
      for (var q = max(0, da.round()); q < min(lunga, a.round()); q++) {
        for (var p = 0; p < fine; p++) {
          final dal = k.isEven ? p : fine - 1 - p, i = fianco ? q * _w + dal : dal * _w + q;
          if (_colore[i] == _fuori) continue;
          // Una striscia larga un trentesimo, da dove comincia la foto
          for (var u = 0; u < fine ~/ 30; u++) {
            final j = i + u * (fianco ? 1 : _w) * (k.isEven ? 1 : -1);
            if (j < 0 || j >= _colore.length || _colore[j] == _fuori) break;
            punti++;
            if (_segno[j] > 90) scritti++;
          }
          break;
        }
      }
      if (punti > 0 && scritti / punti > .02) return true;
    }
    return false;
  }

  /// Da dove a dove va il lato [k]: dove incontra i due vicini. Sono quasi perpendicolari, un passo basta.
  (double, double) _tra(int k, List<Linea> l) {
    double incontro(Linea v) => v.a + v.b * (l[k].a - (k < 2 ? _w : _h) / 2);
    return k < 2 ? (incontro(l[2]), incontro(l[3])) : (incontro(l[0]), incontro(l[1]));
  }

  /// Quanto cambiano la luce e la tinta tra dentro e fuori, nel punto [p] del lato [k] all'altezza [q].
  double _salto(int k, double p, int q) {
    final fianco = k < 2, passo = (fianco ? 1 : _w) * (k.isEven ? 1 : -1), x = p.floor();
    if (x < 4 || x >= (fianco ? _w : _h) - 5 || q < 0 || q >= (fianco ? _h : _w)) return 0;
    double qui(int x) {
      final i = fianco ? q * _w + x : x * _w + q;
      if (_colore[i - 3 * passo] == _fuori || _colore[i + 3 * passo] == _fuori) return 0;
      double d(Float32List v) => (v[i + passo] + v[i + 2 * passo] - v[i - passo] - v[i - 2 * passo]).abs() / 2;
      return d(_luce) + (d(_rosso) + d(_blu)) * .7;
    }

    return qui(x) * (1 - (p - x)) + qui(x + 1) * (p - x);
  }

  /// La stessa linea, spostata e girata di poco dove il salto è più netto.
  Linea _affina(int k, Linea n, (double, double) tra) {
    final meta = (k < 2 ? _h : _w) / 2, margine = (tra.$2 - tra.$1) * .04;
    final da = (tra.$1 + margine).round(), a = (tra.$2 - margine).round();
    if (a - da < 12) return n;
    // Un punto solo molto netto, come l'angolo di un altro oggetto, non deve tirare a sé tutta la linea
    final salti = [for (var q = da; q < a; q += 2) _salto(k, n.a + n.b * (q - meta), q)]..sort();
    final tetto = max(.02, salti[salti.length * 6 ~/ 10] * 1.5);
    var migliore = n, piu = -1.0;
    for (var db = -4; db <= 4; db++) {
      for (var d = -6; d <= 6; d++) {
        final x = Linea(n.a + d * .5, n.b + db * .008);
        var somma = 0.0;
        for (var q = da; q < a; q += 2) {
          somma += min(tetto, _salto(k, x.a + x.b * (q - meta), q));
        }
        somma *= 1 - (d.abs() + db.abs()) * .002;
        if (somma > piu) (migliore, piu) = (x, somma);
      }
    }
    return migliore;
  }

  /// La stessa linea, un po' più in fuori: finché comprende quasi tutta la pancia che fa la carta, e le scritte lì
  /// accanto.
  Linea _comprendi(int k, Linea n, (double, double) tra) {
    final fianco = k < 2, verso = k.isEven ? 1 : -1, meta = (fianco ? _h : _w) / 2, fine = fianco ? _w : _h;
    final da = max(0, tra.$1.round()), a = min(fianco ? _h : _w, tra.$2.round());

    /// Il posto nella foto a [d] punti di qua dalla linea, all'altezza [q]; o −1 se è fuori.
    int posto(int q, double d) {
      final p = (n.a + n.b * (q - meta) + d * verso).round();
      if (p < 0 || p >= fine) return -1;
      final i = fianco ? q * _w + p : p * _w + q;
      return _colore[i] == _fuori ? -1 : i;
    }

    final dove = <double>[];
    for (var q = da; q < a; q += 2) {
      var meglio = .04, qui = double.nan;
      for (var d = -3; d <= 7; d++) {
        final s = _salto(k, n.a + n.b * (q - meta) - d * verso, q) * (1 - d.abs() * .02);
        if (s > meglio) (meglio, qui) = (s, d.toDouble());
      }
      if (!qui.isNaN) dove.add(qui);
    }
    dove.sort();
    var sposta = dove.length > 8 ? max(0.0, dove[dove.length * 85 ~/ 100]) : 0.0;

    // Dove il bordo si vede appena può essere rimasta fuori una riga: si riprende, se di là è ancora carta e più in là
    // non c'è altro
    double scritta(int d) {
      var quanti = 0, segni = 0.0;
      for (var q = da + 2; q < a - 2; q++) {
        final i = posto(q, -d.toDouble());
        if (i < 0) continue;
        quanti++;
        segni += _segno[i] / 255;
      }
      return quanti < 6 ? 0 : segni / quanti;
    }

    var salto = 0.0, contati = 0;
    for (var q = da + 2; q < a - 2; q += 2) {
      final i = posto(q, 5), j = posto(q, -6);
      if (i < 0 || j < 0) continue;
      salto += (_luce[i] - _luce[j]).abs() + ((_rosso[i] - _rosso[j]).abs() + (_blu[i] - _blu[j]).abs()) * .7;
      contati++;
    }
    final lontano = [for (var d = 13; d < 20; d++) scritta(d)].reduce((x, y) => x + y) / 7;
    if (lontano < .03 && contati > 5 && salto / contati < .16) {
      for (var d = 11; d > sposta; d--) {
        if (scritta(d) > .04) {
          sposta = d + 1.5;
          break;
        }
      }
    }
    return Linea(n.a - sposta * verso, n.b);
  }
}
