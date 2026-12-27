import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_altrove.dart' if (dart.library.js_interop) 'file_web.dart' as qui;

/// Quanto può pesare al massimo un file: di più il server non lo prende (carta-sv/API.md).
const pesoMassimo = 10 * 1024 * 1024;

/// Una foto o un PDF scelto sul telefono. Le foto sono già JPEG, rimpicciolite e senza posizione.
class FileScelto {
  const FileScelto({required this.byte, required this.nome, required this.tipo});

  final Uint8List byte;

  /// Quello originale, con la sua estensione.
  final String nome;

  /// image/jpeg o application/pdf
  final String tipo;
}

/// Perché un file non va bene, con la frase da mostrare: non è una foto né un PDF, pesa troppo, non si apre.
class ErroreFile implements Exception {
  const ErroreFile(this.messaggio);

  final String messaggio;

  @override
  String toString() => messaggio;
}

/// Apre la fotocamera, oppure la scelta di foto e PDF. Null se si annulla; [ErroreFile] se quello scelto non va.
/// Va chiamata subito, dentro il tocco: se no iPhone non apre niente. Nei test si sostituisce.
final prendiFileProvider = Provider<Future<FileScelto?> Function({bool fotocamera})>((ref) => qui.prendiFile);
