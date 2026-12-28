// Una garanzia che si sta scrivendo: nuova, o da correggere.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/eventi.dart';
import '../comune/file.dart';
import '../comune/parti.dart';
import 'garanzia.dart';

/// Un documento scelto e non ancora mandato. L'id è sempre lo stesso, anche se si riprova: non entra due volte.
typedef Allegato = ({FileScelto file, String id});

@immutable
class BozzaGaranzia {
  const BozzaGaranzia({
    required this.pagina,
    required this.prima,
    required this.adesso,
    this.allegati = const {},
    this.nuova = true,
  });

  /// La pagina che la scrive: aprendone un'altra, questa non c'entra.
  final String pagina;

  /// Com'è sul servizio, o com'è stata proposta; e com'è adesso.
  final Garanzia prima, adesso;

  /// Al massimo uno per genere: `libretto`, `etichetta`.
  final Map<String, Allegato> allegati;

  /// Vero finché il servizio non ce l'ha.
  final bool nuova;

  /// Vero se c'è qualcosa che andrebbe perso.
  bool get cambiata => allegati.isNotEmpty || diversa;

  /// Vero se è diversa da com'era, documenti a parte.
  bool get diversa => !mapEquals(prima.corpo(), adesso.corpo());

  BozzaGaranzia con({Garanzia? prima, Garanzia? adesso, Map<String, Allegato>? allegati, bool? nuova}) => BozzaGaranzia(
    pagina: pagina,
    prima: prima ?? this.prima,
    adesso: adesso ?? this.adesso,
    allegati: allegati ?? this.allegati,
    nuova: nuova ?? this.nuova,
  );

  /// Con il documento [genere], o senza se [a] è null.
  BozzaGaranzia allega(String genere, Allegato? a) => con(
    allegati: {
      for (final MapEntry(:key, :value) in allegati.entries)
        if (key != genere) key: value,
      genere: ?a,
    },
  );
}

/// Sta qui e non nella pagina: così resta anche quando il server chiude la sessione a metà e bisogna rientrare.
class BozzaGaranziaNotifier extends Notifier<BozzaGaranzia?> {
  @override
  BozzaGaranzia? build() => null;

  /// Vero mentre si sta già chiedendo se buttarla via: un altro «indietro» non fa comparire una seconda domanda.
  bool inDomanda = false;

  void scrivi(BozzaGaranzia bozza) {
    state = bozza;
    segnaOccupato('garanzia', bozza.cambiata);
  }

  void svuota() {
    state = null;
    segnaOccupato('garanzia', false);
  }
}

final bozzaGaranziaProvider = NotifierProvider<BozzaGaranziaNotifier, BozzaGaranzia?>(BozzaGaranziaNotifier.new);

/// Chiamata prima di lasciare la pagina, comunque succeda. Vero se si può andare: quello che è scritto non si perde mai
/// senza chiederlo.
Future<bool> lasciaGaranzia(BuildContext context) async {
  final app = ProviderScope.containerOf(context, listen: false);
  final bozza = app.read(bozzaGaranziaProvider), notifier = app.read(bozzaGaranziaProvider.notifier);
  // Se è l'accesso a essere scaduto non si chiede niente: la bozza resta, e si ritrova dopo essere rientrati
  if (app.read(sessioneProvider).value != null) {
    if (notifier.inDomanda) return false;
    if (bozza != null && bozza.cambiata) {
      notifier.inDomanda = true;
      final via = await chiedi(
        context,
        domanda: bozza.nuova ? 'Butti via quello che hai scritto?' : 'Lasci perdere le modifiche?',
        spiegazione: bozza.nuova
            ? 'La garanzia non è ancora salvata.'
            : bozza.diversa
            ? "La garanzia resta com'era."
            : 'La garanzia è salvata, ma ${bozza.allegati.length == 1 ? 'un documento non è partito' : 'i documenti non sono partiti'}.',
        si: bozza.nuova ? 'Butta via' : 'Lascia perdere',
        no: 'Continua a scrivere',
      );
      notifier.inDomanda = false;
      if (!via) return false;
    }
    notifier.svuota();
  }
  // Nella storia del browser la pagina lascia il posto a quella dopo: con «indietro» non si riapre, vuota
  if (context.mounted) Router.neglect(context, () {});
  return true;
}
