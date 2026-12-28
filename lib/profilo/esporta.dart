import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/condividi_pulsante.dart';
import '../comune/giorno.dart';
import '../comune/oggi.dart';

/// Nel foglio del Profilo: «Esporta tutto».
class Esporta extends ConsumerWidget {
  const Esporta({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: PulsanteRaccogli(
      'Esporta tutto',
      che: const (percorso: '/esporta.zip', contenuto: ''),
      nome: 'Carta ${iso(ref.watch(oggiProvider))}.zip',
      dentro: 'Spese, progetti, ricorrenti, articoli e garanzie in tabelle, più tutti i documenti.',
    ),
  );
}
