import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'parti.dart';

/// Le linguette sotto il nome di due pagine sorelle: «Mese | Anno», «Progetti | Garanzie».
class Viste extends StatelessWidget {
  const Viste(this.voci, {super.key, required this.qui});

  static const mese = {'/': 'Mese', '/anno': 'Anno'};
  static const progetti = {'/progetti': 'Progetti', '/garanzie': 'Garanzie'};

  /// L'indirizzo di ognuna, e il suo nome.
  final Map<String, String> voci;

  /// Quella che si sta guardando.
  final String qui;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Linguette(
        voci,
        scelta: qui,
        onScelta: (v) {
          if (v != qui) context.go(v);
        },
      ),
    ),
  );
}
