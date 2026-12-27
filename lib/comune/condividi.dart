import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'condividi_altrove.dart' if (dart.library.js_interop) 'condividi_web.dart' as qui;

/// Dà un file a chi lo ha chiesto: sul telefono il foglio «Condividi» (Salva su File, Mail, …), sul PC lo scarica.
/// Va chiamata dentro un tocco. Nei test si sostituisce.
final condividiProvider = Provider<Future<void> Function(Uint8List byte, String nome, String tipo)>(
  (ref) => qui.condividi,
);
