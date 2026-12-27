import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../progetti/progetto.dart';
import 'archivio.dart';
import 'coda.dart';
import 'spesa.dart';

/// Quello che serve per scrivere una spesa: categorie, progetti e come sono state segnate le altre.
@immutable
class Avvio {
  const Avvio({this.categorie = const [], this.progetti = const [], this.abitudini = const []});

  factory Avvio.daJson(Map<String, dynamic> j) => Avvio(
    categorie: [for (final c in j['categorie'] as List<dynamic>) Categoria.daJson(c as Map<String, dynamic>)],
    progetti: [for (final p in j['progetti'] as List<dynamic>) Progetto.daJson(p as Map<String, dynamic>)],
    abitudini: [for (final a in j['abitudini'] as List<dynamic>) Abitudine.daJson(a as Map<String, dynamic>)],
  );

  final List<Categoria> categorie;
  final List<Progetto> progetti;
  final List<Abitudine> abitudini;

  Categoria? categoria(String? id) => categorie.where((c) => c.id == id).firstOrNull;
  Progetto? progetto(String? id) => progetti.where((p) => p.id == id).firstOrNull;

  /// Questo avvio dopo [o]. A differenza del mese qui ci sono solo somme, quindi va applicata una volta sola.
  Avvio con(Operazione o) {
    if (!o.vale) return this;
    final tolta = o.nuova ? null : o.prima, messa = o.dopo;
    return Avvio(
      categorie: categorie,
      progetti: tolta?.progetto == null && messa?.progetto == null
          ? progetti
          : [for (final p in progetti) _progettoCon(p, tolta, messa)],
      abitudini: messa == null || !_insegna(tolta, messa) ? abitudini : _abitudiniCon(messa),
    );
  }

  static Progetto _progettoCon(Progetto p, Spesa? tolta, Spesa? messa) {
    var Progetto(:speso, :spese, :ultima) = p;
    if (tolta?.progetto == p.id) {
      speso -= tolta!.importo;
      spese -= 1;
      if (spese == 0) ultima = null;
    }
    if (messa?.progetto == p.id) {
      speso += messa!.importo;
      spese += 1;
      if (ultima == null || messa.data.isAfter(ultima)) ultima = messa.data;
    }
    return Progetto(
      id: p.id,
      nome: p.nome,
      stato: p.stato,
      budget: p.budget,
      inizio: p.inizio,
      fine: p.fine,
      nota: p.nota,
      modificato: p.modificato,
      speso: speso,
      spese: spese,
      ultima: ultima,
    );
  }

  /// Correggere la nota di una spesa vecchia non dice come si segnano le prossime.
  static bool _insegna(Spesa? prima, Spesa dopo) =>
      dopo.importo > 0 &&
      (prima == null ||
          prima.descrizione != dopo.descrizione ||
          prima.categoria != dopo.categoria ||
          prima.ambito != dopo.ambito ||
          prima.pagamento != dopo.pagamento);

  List<Abitudine> _abitudiniCon(Spesa s) {
    final nome = s.descrizione.toLowerCase();
    return [
      Abitudine(descrizione: s.descrizione, categoria: s.categoria, ambito: s.ambito, pagamento: s.pagamento),
      for (final a in abitudini)
        if (a.descrizione.toLowerCase() != nome) a,
    ];
  }

  Map<String, dynamic> toJson() => {'categorie': categorie, 'progetti': progetti, 'abitudini': abitudini};
}

/// Subito quello ricordato sul telefono, poi quello del server. Lo speso dei progetti e le abitudini
/// contano già le spese non ancora partite.
final avvioProvider = Provider<AsyncValue<Avvio>>((ref) {
  final ricordo = ref.watch(ricordoProvider);
  if (ricordo.avvio case final avvio?) {
    return AsyncData(effetti(ricordo.coda, ricordo.note).fold(avvio, (a, o) => a.con(o)));
  }
  if (ricordo.erroreAvvio case final errore?) return AsyncError(errore, StackTrace.empty);
  return const AsyncLoading();
});
