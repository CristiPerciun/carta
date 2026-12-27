// Quello che la lista e la pagina di un progetto hanno uguale: la barra del budget, e le frasi.
import 'dart:math';

import 'package:flutter/material.dart';

import '../comune/euro.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/spesa.dart';
import 'dettaglio.dart';
import 'progetto.dart';

/// Quanta parte del budget è andata. Se è stato superato la barra è tutta piena, e in fondo si vede di quanto.
class BarraBudget extends StatelessWidget {
  const BarraBudget(this.parte, {super.key, required this.alta, required this.fondo});

  /// Quello che c'è si vede sempre, anche se è pochissimo.
  static const _minima = 4.0;

  /// 0,31 è il 31%; più di 1 oltre il budget.
  final double parte;
  final double alta;
  final Color fondo;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    image: true,
    label: 'Speso: ${max(0, (parte * 100).round())} per cento del budget',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: ColoredBox(
        color: fondo,
        child: LayoutBuilder(
          builder: (context, c) {
            final oltre = parte > 1 ? max(_minima, c.maxWidth * (1 - 1 / parte)) : 0.0;
            final dentro = parte > 1
                ? c.maxWidth - oltre
                : parte > 0
                ? max(_minima, c.maxWidth * parte)
                : 0.0;
            return Row(
              children: [
                SizedBox(
                  width: dentro,
                  height: alta,
                  child: const ColoredBox(color: Sistem.muschio),
                ),
                SizedBox(
                  width: oltre,
                  height: alta,
                  child: const ColoredBox(color: Sistem.ruggine),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Perché i dati possono essere vecchi; null se sono quelli di adesso. Arriva quando la pagina è già sullo schermo.
class DatiDiPrima extends StatelessWidget {
  const DatiDiPrima(this.frase, {super.key});

  final String? frase;

  @override
  Widget build(BuildContext context) => FaPosto(
    child: SizedBox(
      width: double.infinity,
      child: frase == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(frase!, style: Stile.testo(13, colore: Sistem.medio)),
            ),
    ),
  );
}

/// «31%», o quanto si è speso se non c'è un budget.
String quantoSpeso(Progetto p) =>
    p.budget == null ? euro(p.speso, simbolo: true) : '${max(0, (p.parte! * 100).round())}%';

/// «restano € 3.107,40 di 4.500», «budget € 800», «€ 240,50 oltre i 6.000», «senza budget»
String fraseBudget(Progetto p) {
  final budget = p.budget;
  if (budget == null) return 'senza budget';
  final tondo = budget % 100 == 0 ? euroTondi(budget) : euro(budget);
  if (p.speso == 0) return 'budget €\u00A0$tondo';
  return switch (p.resta!) {
    0 => 'budget finito',
    final r when r < 0 => '${euro(-r, simbolo: true)} oltre ${_conArticolo(tondo)}',
    final r => '${p.stato == StatoProgetto.finito ? 'avanzati' : 'restano'} ${euro(r, simbolo: true)} di $tondo',
  };
}

/// «i 6.000», «gli 800», «gli 11.000»: come si legge.
String _conArticolo(String numero) => '${numero.startsWith(RegExp(r'8|11(?!\d)')) ? 'gli' : 'i'} $numero';

/// «In corso», «Finito a ottobre»
String fraseStato(Progetto p, DateTime oggi) =>
    p.stato == StatoProgetto.finito && p.fine != null ? 'Finito ${aMese(p.fine!, oggi)}' : p.stato.nome;

// ---------------------------------------------------------------------- i documenti

/// «fattura», «bonifico», «ricevuta della carta»: che cosa serve per la detrazione, detto secondo come si è pagato.
String nomeDocumento(String genere, Pagamento pagamento) => switch ((genere, pagamento)) {
  ('fattura', _) => 'fattura',
  ('bonifico', Pagamento.carta) => 'ricevuta della carta',
  ('bonifico', Pagamento.addebito) => "ricevuta dell'addebito",
  ('bonifico', _) => 'bonifico',
  ('foto', _) => 'foto dello scontrino',
  _ => 'altro documento',
};

/// «Fattura e bonifico ci sono», «Manca la ricevuta della carta», «Mancano la fattura e il bonifico»
String fraseDocumenti(SpesaDetraibile d) {
  if (d.pagamento == Pagamento.contanti) return 'Pagata in contanti: la detrazione non vale';
  String nome(String genere) => nomeDocumento(genere, d.pagamento);
  if (d.mancano.isNotEmpty) {
    final nomi = [for (final m in d.mancano) '${nome(m) == 'bonifico' ? 'il' : 'la'} ${nome(m)}'];
    return '${nomi.length == 1 ? 'Manca' : 'Mancano'} ${nomi.join(' e ')}';
  }
  // Al posto della fattura vale uno scontrino con la sua foto
  final prima = d.presenti.any((p) => p.genere == 'fattura') ? 'Fattura' : 'Scontrino';
  return '$prima e ${nome('bonifico')} ci sono';
}

/// «1 spesa, 2 documenti»: che cosa finisce nella cartella.
String fraseCartella(List<SpesaDetraibile> documenti) {
  final quanti = documenti.fold(0, (n, d) => n + d.presenti.length);
  return '${quanteSpese(documenti.length)}, ${quanti == 1 ? '1 documento' : '$quanti documenti'}';
}
