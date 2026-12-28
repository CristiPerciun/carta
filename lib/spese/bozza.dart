import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/eventi.dart';
import 'frase.dart';
import 'spesa.dart';

/// Le righe toccate e corrette a mano. Null vuol dire non toccata: vale quello che dice la frase, o la spesa.
@immutable
class Correzioni {
  const Correzioni({
    this.importo,
    this.descrizione,
    this.data,
    this.categoria,
    this.progetto,
    this.pagamento,
    this.ambito,
    this.detrazione,
    this.nota,
  });

  final int? importo;
  final String? descrizione, categoria, nota;
  final DateTime? data;

  /// In un record, per distinguere «nessun progetto» da «non toccato».
  final (String?,)? progetto;
  final Pagamento? pagamento;
  final Ambito? ambito;
  final bool? detrazione;

  bool get nessuna =>
      importo == null &&
      descrizione == null &&
      data == null &&
      categoria == null &&
      progetto == null &&
      pagamento == null &&
      ambito == null &&
      detrazione == null &&
      nota == null;

  /// Queste, più quelle di [nuove].
  Correzioni piu(Correzioni nuove) => Correzioni(
    importo: nuove.importo ?? importo,
    descrizione: nuove.descrizione ?? descrizione,
    data: nuove.data ?? data,
    categoria: nuove.categoria ?? categoria,
    progetto: nuove.progetto ?? progetto,
    pagamento: nuove.pagamento ?? pagamento,
    ambito: nuove.ambito ?? ambito,
    detrazione: nuove.detrazione ?? detrazione,
    nota: nuove.nota ?? nota,
  );

  FraseLetta su(FraseLetta f) => FraseLetta(
    importo: importo ?? f.importo,
    descrizione: descrizione ?? f.descrizione,
    data: data ?? f.data,
    categoria: categoria ?? f.categoria,
    progetto: progetto == null ? f.progetto : progetto!.$1,
    pagamento: pagamento ?? f.pagamento,
    ambito: ambito ?? f.ambito,
  );

  Spesa suSpesa(Spesa s) => s.con(
    importo: importo,
    descrizione: descrizione,
    data: data,
    categoria: categoria,
    progetto: progetto == null ? null : () => progetto!.$1,
    pagamento: pagamento,
    ambito: ambito,
    detrazione: detrazione,
    nota: nota,
  );
}

/// Quello che si sta scrivendo e non è ancora salvato.
@immutable
class Bozza {
  const Bozza({this.spesa, this.frase = '', this.correzioni = const Correzioni(), this.piena = false});

  /// L'id della spesa che si corregge, null se è nuova.
  final String? spesa;
  final String frase;
  final Correzioni correzioni;

  /// C'è qualcosa che andrebbe perso.
  final bool piena;
}

/// Sta qui e non nella pagina: così resta anche quando il server chiude la sessione a metà frase e bisogna
/// rientrare, e chi cambia pagina può sapere se c'è qualcosa da perdere (app.dart).
class BozzaNotifier extends Notifier<Bozza> {
  @override
  Bozza build() => const Bozza();

  /// Vero mentre si sta già chiedendo se buttarla via: un altro «indietro» non fa comparire una seconda domanda.
  bool inDomanda = false;

  void scrivi(Bozza bozza) {
    state = bozza;
    segnaOccupato('spesa', bozza.piena);
  }

  void svuota() => scrivi(const Bozza());
}

final bozzaProvider = NotifierProvider<BozzaNotifier, Bozza>(BozzaNotifier.new);
