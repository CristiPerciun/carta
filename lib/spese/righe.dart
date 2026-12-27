// Una spesa in una riga, com'è nella pagina Mese e nell'elenco del mese.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import 'avvio.dart';
import 'coda.dart';
import 'spesa.dart';

/// «Alimentari», «Bagno»: il progetto al posto della categoria, quando c'è; vuoto se non si è capita.
/// [discorso]: dentro una frase, con la minuscola. Il nome di un progetto resta com'è scritto.
String doveVa(Spesa s, Avvio avvio, {bool discorso = false}) {
  final progetto = avvio.progetto(s.progetto);
  if (progetto != null) return progetto.nome;
  final categoria = s.categoria == Categoria.senza ? '' : avvio.categoria(s.categoria)?.nome ?? '';
  return discorso ? categoria.toLowerCase() : categoria;
}

/// «di casa», «personale», o quello che conta di più: un rimborso, una detrazione.
String diChe(Spesa s) => s.rimborsoDi != null
    ? 'rimborso'
    : s.detrazione
    ? 'detrazione'
    : s.ambito.nome.toLowerCase();

/// «Ieri · alimentari · di casa»
String notaConGiorno(Spesa s, Avvio avvio, DateTime oggi) => [
  maiuscola(quando(s.data, oggi)),
  doveVa(s, avvio, discorso: true),
  diChe(s),
].where((p) => p.isNotEmpty).join(' · ');

/// «Alimentari · di casa»
String nota(Spesa s, Avvio avvio) => maiuscola([doveVa(s, avvio), diChe(s)].where((p) => p.isNotEmpty).join(' · '));

/// L'importo, con la nuvoletta finché la spesa è solo sul telefono, o il segnale se il server non l'ha voluta. Un rimborso
/// ha la freccia che torna indietro: il segno meno, da solo, si vede poco.
class ImportoSpesa extends ConsumerWidget {
  const ImportoSpesa(this.spesa, {super.key});

  final Spesa spesa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inCoda = ref.watch(codaProvider.select((coda) => coda.where((o) => o.id == spesa.id).firstOrNull));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (inCoda != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: inCoda.errore == null
                ? DopoUnAttimo(
                    child: Semantics(
                      label: 'Ancora da inviare',
                      child: const Icona(Icone.daInviare, lato: 16, colore: Sistem.medio),
                    ),
                  )
                : Semantics(
                    label: 'Da sistemare',
                    child: const Icona(Icone.attenzione, lato: 16, colore: Sistem.forte),
                  ),
          ),
        if (spesa.rimborsoDi != null)
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icona(Icone.reso, lato: 14, colore: Sistem.medio),
          ),
        Text(euro(spesa.importo), style: Stile.numeri(14)),
      ],
    );
  }
}
