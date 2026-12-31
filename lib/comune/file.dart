import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_altrove.dart' if (dart.library.js_interop) 'file_web.dart' as qui;
import 'ritaglio.dart';

/// Quanto può pesare al massimo un file, e quanto il libretto di una garanzia, pieno di figure: di più il server non lo
/// prende (carta-sv/API.md).
const pesoMassimo = 10 * 1024 * 1024, pesoLibretto = 25 * 1024 * 1024;

/// Una foto o un PDF scelto sul telefono. Le foto sono già JPEG, rimpicciolite e senza posizione.
class FileScelto {
  const FileScelto({required this.byte, required this.nome, required this.tipo, this.taglio});

  final Uint8List byte;

  /// Quello originale, con la sua estensione.
  final String nome;

  /// image/jpeg o application/pdf
  final String tipo;

  /// Per la foto di uno scontrino: com'è stata tagliata, e come tagliarla in un altro modo. Null per tutto il resto.
  final Taglio? taglio;
}

/// Com'è andata a cercare lo scontrino nella foto.
enum EsitoTaglio {
  /// I quattro lati si vedono bene, o lo scontrino riempie già la foto.
  bene,

  /// Può non essere giusto: conviene guardarlo.
  forse,

  /// Lo scontrino arriva al bordo della foto: può mancarne un pezzo.
  alBordo,

  /// Non si trova: la foto è rimasta intera.
  intera,

  /// L'ha sistemato chi lo guardava.
  aMano,
}

/// Di una foto già pronta: dove è stata tagliata, e la foto da cui viene.
@immutable
class Taglio {
  const Taglio({
    required this.esito,
    required this.angoli,
    required this.intera,
    required this.forma,
    required this.rifai,
  });

  final EsitoTaglio esito;

  /// Gli angoli dello scontrino nella foto intera. Se è rimasta intera, dove sembra che siano: da lì si comincia a
  /// sistemarli.
  final Angoli angoli;

  /// La foto intera, piccola quanto basta a guardarla, e quanto è larga rispetto all'altezza.
  final Uint8List intera;
  final double forma;

  /// La stessa foto tagliata in questi altri angoli, sempre dall'originale. [ErroreFile] se non si riesce più ad
  /// aprirla.
  final Future<FileScelto> Function(Angoli angoli) rifai;
}

/// Perché un file non va bene, con la frase da mostrare: non è una foto né un PDF, pesa troppo, non si apre.
class ErroreFile implements Exception {
  const ErroreFile(this.messaggio);

  final String messaggio;

  @override
  String toString() => messaggio;
}

/// Apre la fotocamera, oppure la scelta di foto e PDF. Null se si annulla; [ErroreFile] se quello scelto non va, o pesa
/// più di [massimo]. Se è uno [scontrino] della foto resta solo lui, dritto. Va chiamata subito, dentro il tocco: se no
/// iPhone non apre niente. Nei test si sostituisce.
typedef PrendiFile = Future<FileScelto?> Function({bool fotocamera, int massimo, bool scontrino});
final prendiFileProvider = Provider<PrendiFile>((ref) => qui.prendiFile);
