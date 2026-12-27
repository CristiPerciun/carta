import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/eventi.dart';
import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../spese/avvio.dart';
import '../spese/dizionario.dart';
import '../spese/spesa.dart';
import 'ricorrente.dart';

/// Quello che si sta scrivendo di una voce e non è ancora salvato. Null vuol dire non toccato: vale quello che c'era o,
/// se la voce è nuova, quello che si propone.
@immutable
class BozzaVoce {
  const BozzaVoce({
    this.voce,
    this.nome,
    this.importo,
    this.variabile,
    this.cadenza,
    this.inizio,
    this.fine,
    this.abbonamento,
    this.categoria,
    this.progetto,
    this.pagamento,
    this.ambito,
    this.piena = false,
  });

  /// L'id della voce che si cambia, null se è nuova.
  final String? voce;

  /// Come sono scritti nei campi.
  final String? nome, importo;
  final bool? variabile;
  final Cadenza? cadenza;
  final DateTime? inizio;

  /// In un record, per distinguere «nessuna» da «non toccato».
  final (DateTime?,)? fine;

  /// Se è un abbonamento, e quanti giorni prima va disdetto.
  final (bool, int?)? abbonamento;
  final String? categoria;
  final (String?,)? progetto;
  final Pagamento? pagamento;
  final Ambito? ambito;

  /// C'è qualcosa che andrebbe perso.
  final bool piena;

  BozzaVoce con({
    String? nome,
    String? importo,
    bool? variabile,
    Cadenza? cadenza,
    DateTime? inizio,
    (DateTime?,)? fine,
    (bool, int?)? abbonamento,
    String? categoria,
    (String?,)? progetto,
    Pagamento? pagamento,
    Ambito? ambito,
    bool? piena,
  }) => BozzaVoce(
    voce: voce,
    nome: nome ?? this.nome,
    importo: importo ?? this.importo,
    variabile: variabile ?? this.variabile,
    cadenza: cadenza ?? this.cadenza,
    inizio: inizio ?? this.inizio,
    fine: fine ?? this.fine,
    abbonamento: abbonamento ?? this.abbonamento,
    categoria: categoria ?? this.categoria,
    progetto: progetto ?? this.progetto,
    pagamento: pagamento ?? this.pagamento,
    ambito: ambito ?? this.ambito,
    piena: piena ?? this.piena,
  );

  /// La voce come sarebbe salvandola adesso. [prima] è com'è sul server, se c'è già.
  Ricorrente su(
    Ricorrente? prima, {
    required String id,
    required Avvio avvio,
    required DateTime oggi,
    int modificata = 0,
  }) {
    final scritto = (nome ?? prima?.nome ?? '').trim(), chiave = liscia(scritto);
    final cambia = variabile ?? prima?.variabile ?? false;
    final (abbonata, preavviso) = abbonamento ?? (prima?.abbonamento ?? false, prima?.preavviso);
    final suo = progetto == null ? prima?.progetto : progetto!.$1;

    // Come si è segnata una spesa con lo stesso nome; se no, le bollette cambiano e gli abbonamenti no
    final abitudine = avvio.abitudini.where((a) => liscia(a.descrizione) == chiave).firstOrNull;
    final proposta = abitudine?.categoria ?? categoriaDi(chiave) ?? (cambia ? 'bollette' : 'abbonamenti');
    final conosciuta = avvio.categorie.isEmpty || avvio.categoria(proposta) != null ? proposta : Categoria.senza;
    final sua = categoria ?? prima?.categoria ?? conosciuta;
    return Ricorrente(
      id: id,
      // «palestra» diventa «Palestra», ma «iCloud» sa già come si scrive
      nome: scritto.split(' ').first.contains(RegExp('[A-Z]')) ? scritto : maiuscola(scritto),
      categoria: sua,
      ambito:
          ambito ??
          prima?.ambito ??
          (suo == null ? abitudine?.ambito : Ambito.casa) ??
          (const {'alimentari', 'casa', 'bollette'}.contains(sua) ? Ambito.casa : Ambito.personale),
      pagamento:
          pagamento ??
          prima?.pagamento ??
          abitudine?.pagamento ??
          (sua == 'bollette' ? Pagamento.addebito : Pagamento.carta),
      progetto: suo,
      variabile: cambia,
      importo: cambia ? null : _importo(prima),
      cadenza: cadenza ?? prima?.cadenza ?? Cadenza.mensile,
      inizio: inizio ?? prima?.inizio ?? oggi,
      fine: fine == null ? prima?.fine : fine!.$1,
      abbonamento: abbonata,
      preavviso: preavviso,
      modificata: modificata,
    );
  }

  /// Null se manca, o se quello che è scritto non è un importo.
  int? _importo(Ricorrente? prima) {
    final c = importo == null ? prima?.importo : centesimi(importo!);
    // il server si ferma prima del milione di euro
    return c == null || c == 0 || c >= 100000000 ? null : c;
  }

  /// Vero se non c'è scritto né scelto niente.
  bool get vuota =>
      (nome ?? '').trim().isEmpty &&
      (importo ?? '').trim().isEmpty &&
      variabile == null &&
      cadenza == null &&
      inizio == null &&
      fine == null &&
      abbonamento == null &&
      categoria == null &&
      progetto == null &&
      pagamento == null &&
      ambito == null;
}

/// Sta qui e non nella pagina: così resta anche quando il server chiude la sessione a metà e bisogna rientrare.
class BozzaVoceNotifier extends Notifier<BozzaVoce> {
  @override
  BozzaVoce build() => const BozzaVoce();

  /// Vero mentre si sta già chiedendo se buttarla via: un altro «indietro» non fa comparire una seconda domanda.
  bool inDomanda = false;

  void scrivi(BozzaVoce bozza) {
    state = bozza;
    segnaOccupato('voce', bozza.piena);
  }

  void svuota() => scrivi(const BozzaVoce());
}

final bozzaVoceProvider = NotifierProvider<BozzaVoceNotifier, BozzaVoce>(BozzaVoceNotifier.new);
