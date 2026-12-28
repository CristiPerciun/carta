import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../comune/parti.dart';

/// «Mese | Anno», sotto il nome delle due pagine: la stessa cosa, vista da vicino e da lontano.
class Viste extends StatelessWidget {
  const Viste({super.key, required this.anno});

  /// Vero se si sta guardando l'anno.
  final bool anno;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Linguette(
        const {false: 'Mese', true: 'Anno'},
        scelta: anno,
        onScelta: (v) {
          if (v != anno) context.go(v ? '/anno' : '/');
        },
      ),
    ),
  );
}
