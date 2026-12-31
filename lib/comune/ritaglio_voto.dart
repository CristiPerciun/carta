// Quanto può essere giusto un riquadro, dagli indizi che ha raccolto ritaglio_ricerca.dart.
//
// I pesi non li ha scelti nessuno a mano: li ha imparati un programma da cento foto di scontrini veri (la raccolta
// CORD, con gli angoli segnati a mano), dalle loro varianti e dalle foto finte di test/scontrini/fotografie.dart,
// facendo costare perdere una scritta molto più che tenere un po' di tavolo. Cambiarne uno da solo non ha senso: vanno
// imparati di nuovo tutti, e test/scontrini/ritaglio_test.dart dice se il taglio regge ancora.
import 'dart:typed_data';

/// Gli indizi su un riquadro, ognuno di solito da 0 a 1. L'ordine è quello dei pesi.
enum Indizio {
  /// Quanto, sapendo il colore di un punto, si sa se è dentro o fuori.
  colore,

  /// Quanto si vedono i due fianchi: tre fasce, dal bordo appena accennato a quello netto. E lo stesso per i due lati
  /// corti.
  fianchiPoco,
  fianchiMedio,
  fianchiMolto,
  cortiPoco,
  cortiMedio,
  cortiMolto,

  /// Quanto cambia la luce passando i fianchi, e passando i lati corti.
  luceFianchi,
  luceCorti,

  /// Quanto cambiano tanto la luce, e la tinta, passando i quattro lati.
  luceForte,
  tintaForte,

  /// Quanto lungo i lati corre un filo d'ombra, come quello che fa la carta su un tavolo bianco.
  filoFianchi,
  filoCorti,

  /// Quanti dei fianchi, e dei lati corti, sono il bordo della foto.
  bordoFianchi,
  bordoCorti,

  /// Quanta foto prende, com'è e in logaritmo.
  grandezza,
  grandezzaLog,

  /// Quanto è lontano dal mezzo della foto.
  lontano,

  /// Quanto le righe scritte sono d'accordo con la sua pendenza.
  accordo,

  /// Quanto è più largo che alto: di solito uno scontrino non lo è.
  largo,

  /// È tutta la foto.
  tuttaLaFoto,

  /// Quanto è netto il lato che si vede meno, tra quelli che non sono il bordo della foto.
  peggiore,

  /// Il testo che resta fuori: quanto da una parte più che dalle altre, quanto tutto intorno, quanto in media, e quanto
  /// appena sopra e appena sotto.
  testoDaUnaParte,
  testoIntorno,
  testoFuori,
  testoOltre,

  /// Quanto i fianchi proseguono oltre i lati corti: se il foglio finisse lì, finirebbero anche loro. Una piega, o una
  /// fascia nera stampata, no.
  fianchiOltre,
}

/// Il voto: più è alto, meglio è. Una somma pesata, più quello che aggiungono pochi neuroni, che colgono gli indizi che
/// contano solo insieme: un lato debole va bene se fuori non c'è scritto niente, e insospettisce se c'è una riga che
/// continua.
double voto(Float64List indizi) {
  final n = indizi.length;
  var v = 0.0;
  for (var i = 0; i < n; i++) {
    v += _pesi[i] * indizi[i];
  }
  for (var p = n; p < _pesi.length; p += n + 2) {
    var a = _pesi[p + n];
    for (var i = 0; i < n; i++) {
      a += _pesi[p + i] * indizi[i];
    }
    v += _pesi[p + n + 1] * a / (1 + a.abs());
  }
  return v;
}

/// Prima un peso per ogni indizio; poi, per ogni neurone, un peso per ogni indizio, la sua soglia e quanto conta lui.
final _pesi = Float64List.fromList([for (final x in _numeri.trim().split(RegExp(r'\s+'))) double.parse(x)]);
const _numeri = '''
0.31 0.052 0.134 0.267 0.099 0.149 0.23 0.066 0.085 0.059 0.103 -0.036 0.053 -0.022 -0.068 -0.013 -0.043 -0.137
0.289 -0.121 -0.111 0.128 -0.019 0.026 -0.032 -0.039 0.002

-0.124 0.126 -0.153 -0.259 0.101 -0.059 -0.354 0.064 0.006 -0.082 -0.2 0.07 -0.051 -0.071 -0.049 -0.002 -0.148 0.508
-0.016 0.385 0.173 -0.412 0.279 0.057 0.437 0.231 0.121 0.065 -4.111

0.293 0.148 -0.192 -0.464 0.072 -0.119 -0.258 -0.228 -0.059 -0.164 -0.448 0.079 0.17 -0.084 -0.021 -0.046 -0.252
0.657 -0.045 0.303 0.23 -0.53 0.315 -0.037 0.412 0.032 0.264 0.064 -5.458

-0.524 0.25 -0.127 -0.316 0.204 0 -0.421 0.289 0.08 -0.258 -0.264 -0.187 -0.175 0.023 0.055 -0.013 -0.232 0.673
-0.343 0.442 0.133 -0.517 0.458 0.117 0.558 0.528 0.008 0.239 -6.142

-1.209 0.301 -0.008 -0.171 0.314 0.248 -0.525 0.18 0.249 -0.3 0.093 -0.072 -0.145 0.394 0.396 0.659 -0.053 1.163
0.194 0.911 0.114 -0.716 -0.433 -0.271 -0.438 -0.103 -0.015 0.688 -10.113

0.254 0.158 -0.099 -0.366 0.015 -0.178 -0.164 -0.008 -0.007 -0.019 -0.202 -0.146 -0.249 -0.049 0.091 0.038 0.123
0.569 -0.116 0.223 0.186 -0.426 0.381 0.046 0.491 -0.161 0.009 0.125 -4.668

-0.02 -0.187 0.267 0.542 -0.136 0.061 0.297 -0.149 -0.141 -0.234 0.026 0.147 -0.084 0.055 0.025 -0.075 0.034 -0.55
0.396 -0.146 -0.213 -0.011 -0.48 -0.419 -0.802 -0.834 -0.499 -0.119 6.512
''';
