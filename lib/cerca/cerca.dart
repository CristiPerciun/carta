// La ricerca: si chiede al Raspberry mentre si scrive, e si mostrano solo le risposte all'ultima domanda.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/giorno.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';

/// Un articolo di uno scontrino, o una spesa intera.
@immutable
class Trovato {
  const Trovato({
    required this.articolo,
    required this.titolo,
    this.quantita,
    this.negozio,
    required this.data,
    this.progetto,
    required this.importo,
    this.resoEntro,
    required this.spesa,
    this.scontrino,
  });

  factory Trovato.daJson(Map<String, dynamic> j) => Trovato(
    articolo: j['tipo'] == 'articolo',
    titolo: j['titolo'] as String,
    quantita: j['quantita'] as int?,
    negozio: j['negozio'] as String?,
    data: daIso(j['data'] as String),
    progetto: j['progetto'] as String?,
    importo: j['importo'] as int,
    resoEntro: j['reso_entro'] is String ? daIso(j['reso_entro'] as String) : null,
    spesa: j['spesa'] as String,
    scontrino: j['scontrino'] as String?,
  );

  /// Vero per un articolo, falso per una spesa.
  final bool articolo;
  final String titolo;

  /// Quanti pezzi, in millesimi.
  final int? quantita;

  /// Il nome del negozio e quello del progetto, se ci sono.
  final String? negozio, progetto;
  final DateTime data;
  final int importo;

  /// L'ultimo giorno per renderlo, se si può ancora.
  final DateTime? resoEntro;

  /// L'id della spesa, e dello scontrino da cui viene.
  final String spesa;
  final String? scontrino;
}

/// A che punto è la ricerca.
@immutable
class Ricerca {
  const Ricerca({
    this.testo = '',
    this.trovati,
    this.altri = 0,
    this.garanzie = const [],
    this.risposta = '',
    this.errore,
  });

  /// Quello che si cerca adesso; vuoto se non c'è scritto niente che si possa cercare.
  final String testo;

  /// Le ultime risposte arrivate: restano mentre si cerca di nuovo. Null se non ce n'è ancora.
  final List<Trovato>? trovati;

  /// Quanti ne restano fuori: il server ne dà al massimo sessanta.
  final int altri;

  /// Gli id delle garanzie trovate.
  final List<String> garanzie;

  /// La domanda a cui rispondono [trovati].
  final String risposta;

  /// Perché non si è riusciti a cercare [testo].
  final Object? errore;

  /// Vero finché non si sa la risposta a [testo].
  bool get cerco => errore == null && risposta != testo;
}

class RicercaNotifier extends Notifier<Ricerca> {
  /// Si cerca quando chi scrive si ferma un attimo: a ogni lettera il Raspberry lavorerebbe per niente.
  static const _pausa = Duration(milliseconds: 300);

  Timer? _attesa;

  /// Quante domande si sono fatte: una risposta che arriva dopo una domanda più nuova si butta.
  int _domande = 0;

  @override
  Ricerca build() {
    ref.watch(apiProvider); // se esce qualcuno, quello che aveva trovato non resta qui
    ref.onDispose(() => _attesa?.cancel());
    // Tornando da una spesa corretta o resa i risultati possono essere cambiati; e se non rispondeva nessuno, adesso sì
    ref.listen(ricordoProvider.select((r) => r.avvio), (_, _) {
      if (state.testo.isNotEmpty && !state.cerco) _cerca(dinuovo: state.errore == null);
    });
    return const Ricerca();
  }

  void scrivi(String scritto) {
    var testo = scritto.trim().replaceAll(RegExp(r'\s+'), ' ');
    // Una lettera sola c'è dappertutto: si aspetta la seconda. Una cifra invece è già un importo
    if (testo.length == 1 && int.tryParse(testo) == null) testo = '';
    if (testo == state.testo) return;
    _attesa?.cancel();
    _domande++;
    if (testo.isEmpty) {
      state = const Ricerca();
      return;
    }
    state = Ricerca(
      testo: testo,
      trovati: state.trovati,
      altri: state.altri,
      garanzie: state.garanzie,
      risposta: state.risposta,
    );
    _attesa = Timer(_pausa, _cerca);
  }

  /// Senza aspettare la pausa: con «cerca» della tastiera, o con «Riprova».
  void subito() {
    if (state.testo.isEmpty) return;
    _attesa?.cancel();
    if (state.errore != null) state = Ricerca(testo: state.testo);
    _cerca();
  }

  /// [dinuovo]: la stessa domanda di prima. Se non riesce resta quello che si vede.
  Future<void> _cerca({bool dinuovo = false}) async {
    final ref = this.ref, api = ref.read(apiProvider), testo = state.testo, domanda = ++_domande;
    if (api == null) return;
    Ricerca esito;
    try {
      final j = await api.chiama('GET', '/cerca?q=${Uri.encodeQueryComponent(testo)}');
      esito = Rete.capisci(
        () => Ricerca(
          testo: testo,
          trovati: [for (final t in j['risultati'] as List<dynamic>) Trovato.daJson(t as Map<String, dynamic>)],
          altri: j['altri'] as int? ?? 0,
          garanzie: [for (final id in j['garanzie'] as List<dynamic>? ?? const []) id as String],
          risposta: testo,
        ),
      );
    } catch (e) {
      if (dinuovo) return;
      esito = Ricerca(testo: testo, errore: e);
    }
    if (ref.mounted && domanda == _domande) state = esito;
  }
}

final ricercaProvider = NotifierProvider.autoDispose<RicercaNotifier, Ricerca>(RicercaNotifier.new);
