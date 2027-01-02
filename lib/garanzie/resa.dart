// Quando si rende una cosa di cui si era tenuta la garanzia.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/parti.dart';
import '../scontrini/scontrino.dart';
import '../spese/dizionario.dart';
import 'garanzia.dart';
import 'garanzie.dart';

/// Vero se [g] è la garanzia dell'articolo [descrizione]: il nome può essere stato accorciato, «Lavastoviglie» per
/// «Lavastoviglie LV-600».
bool eDi(Garanzia g, String descrizione) {
  final nome = liscia(g.nome), articolo = liscia(descrizione);
  return articolo.contains(nome) || nome.contains(articolo);
}

/// Le garanzie tenute di quello che, di questo scontrino, è tornato tutto indietro.
List<Garanzia> garanzieRese(WidgetRef ref, Scontrino s) {
  final resi = [
    for (final a in s.articoli)
      if (a.resi > 0 && a.restano == 0) a.descrizione,
  ];
  final tutto = s.netto <= 0 || s.articoli.isNotEmpty && s.articoli.every((a) => a.restano == 0);
  return [
    for (final g in ref.read(garanzieDiProvider((scontrino: s.id, spesa: null))))
      if (tutto || resi.any((descrizione) => eDi(g, descrizione))) g,
  ];
}

/// Una cosa resa non è più in garanzia: si chiede se togliere anche quella, con i suoi documenti. [rese] può essere vuota.
Future<void> chiediSeToglierle(BuildContext context, WidgetRef ref, List<Garanzia> rese) async {
  if (rese.isEmpty) return;
  // Presi adesso: intanto la pagina si può chiudere
  final garanzie = ref.read(garanzieProvider), messaggero = ScaffoldMessenger.of(context);
  final una = rese.length == 1, nomi = [for (final g in rese) '«${g.nome}»'].join(' e ');
  final si = await chiedi(
    context,
    domanda: una ? 'Togli anche la garanzia?' : 'Togli anche le garanzie?',
    spiegazione: 'Hai reso $nomi: ${una ? 'la sua garanzia non serve' : 'le garanzie non servono'} più.',
    si: una ? 'Toglila' : 'Toglile',
    no: una ? 'Lasciala' : 'Lasciale',
  );
  if (!si) return;
  try {
    for (final g in rese) {
      await garanzie.togli(g.id);
    }
    avvisa(messaggero, una ? 'Tolta la garanzia: ${rese.single.nome}' : 'Tolte ${rese.length} garanzie');
  } catch (e) {
    avvisa(messaggero, 'La garanzia è rimasta. ${fraseErrore(e)}');
  }
}
