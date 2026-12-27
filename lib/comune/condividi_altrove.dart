import 'dart:typed_data';

/// Fuori dal web lo farà l'app nativa, con il «Condividi» del telefono.
Future<void> condividi(Uint8List byte, String nome, String tipo) =>
    throw UnsupportedError('qui non si può ancora condividere');
