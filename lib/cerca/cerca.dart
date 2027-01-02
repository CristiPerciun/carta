// La ricerca: si chiede al Raspberry a ogni lettera, e una risposta non ne copre mai una più nuova.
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
    this.righe = const [],
    this.perche,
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
    righe: [for (final r in j['righe'] as List<dynamic>? ?? const []) r as int],
    perche: j['perche'] as String?,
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

  /// Gli articoli dello scontrino che si cercavano: lo si apre lì.
  final List<int> righe;

  /// Per che cosa si è trovato, se dal resto non si capisce: «Contanti», «Nota: …».
  final String? perche;
}

/// Uno scontrino già letto, che nessuno ha ancora controllato.
@immutable
class DaControllare {
  const DaControllare({required this.id, required this.titolo, required this.negozio, this.data, this.importo});

  factory DaControllare.daJson(Map<String, dynamic> j) => DaControllare(
    id: j['scontrino'] as String,
    titolo: j['titolo'] as String,
    negozio: j['negozio'] as String,
    data: j['data'] is String ? daIso(j['data'] as String) : null,
    importo: j['importo'] as int?,
  );

  final String id;

  /// L'articolo che si cercava, o il negozio.
  final String titolo;
  final String negozio;
  final DateTime? data;
  final int? importo;
}

/// A che punto è la ricerca.
@immutable
class Ricerca {
  const Ricerca({
    this.testo = '',
    this.trovati,
    this.altri = 0,
    this.garanzie = const [],
    this.daControllare = const [],
    this.risposta = '',
    this.corretto,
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

  /// Gli scontrini trovati, tra quelli che aspettano di essere controllati.
  final List<DaControllare> daControllare;

  /// La domanda a cui rispondono [trovati].
  final String risposta;

  /// Le parole con cui si è trovato qualcosa, se quelle di [risposta] erano scritte male.
  final String? corretto;

  /// Perché non si è riusciti a cercare [testo].
  final Object? errore;

  /// Vero finché non si sa la risposta a [testo].
  bool get cerco => errore == null && risposta != testo;

  bool get niente => (trovati ?? const []).isEmpty && garanzie.isEmpty && daControllare.isEmpty;

  /// Vero se [risposta] è il codice a barre di un prodotto.
  bool get diUnCodice => RegExp(r'^[\d ]{8,20}$').hasMatch(risposta);

  /// Il solo articolo con quel codice, se ce n'è uno solo ed è di uno scontrino: allora si vede lui, con quello che si può farci.
  Trovato? get prodotto => switch (trovati) {
    [final uno] when diUnCodice && uno.articolo && uno.scontrino != null && garanzie.isEmpty && daControllare.isEmpty =>
      uno,
    _ => null,
  };

  /// Le stesse risposte, mentre si cerca [testo].
  Ricerca per(String testo) => Ricerca(
    testo: testo,
    trovati: trovati,
    altri: altri,
    garanzie: garanzie,
    daControllare: daControllare,
    risposta: risposta,
    corretto: corretto,
  );
}

class RicercaNotifier extends Notifier<Ricerca> {
  /// Si chiede a ogni lettera, ma una domanda per volta: quando torna la risposta si chiede quello che intanto si è scritto. Se
  /// però tarda più di così, si chiede lo stesso.
  static const _pazienza = Duration(milliseconds: 400);

  Timer? _attesa;

  /// Quante domande si sono fatte, e l'ultima che ha avuto risposta. Quelle prima non interessano più.
  int _domande = 0, _risposte = 0;

  /// Il testo dell'ultima domanda.
  String _chiesto = '';

  @override
  Ricerca build() {
    ref.watch(apiProvider); // se esce qualcuno, quello che aveva trovato non resta qui
    _basta();
    ref.onDispose(() => _attesa?.cancel());
    // Tornando da una spesa corretta o resa i risultati possono essere cambiati; e se non rispondeva nessuno, adesso sì
    ref.listen(ricordoProvider.select((r) => r.avvio), (_, _) {
      if (state.testo.isNotEmpty && !state.cerco) _cerca(dinuovo: state.errore == null);
    });
    return const Ricerca();
  }

  /// Toccando il campo: il Raspberry intanto rilegge quello che è cambiato, e la prima lettera non lo aspetta.
  void prepara() {
    if (state.testo.isEmpty) ref.read(apiProvider)?.chiama('GET', '/cerca?q=').ignore();
  }

  void scrivi(String scritto) {
    var testo = scritto.trim().replaceAll(RegExp(r'\s+'), ' ');
    // Una lettera sola c'è dappertutto: si aspetta la seconda. Una cifra invece è già un importo
    if (testo.length == 1 && int.tryParse(testo) == null) testo = '';
    if (testo == state.testo) return;
    if (testo.isEmpty) {
      _basta();
      state = const Ricerca();
      return;
    }
    state = state.per(testo);
    if (_risposte == _domande) {
      _cerca();
    } else {
      _attesa ??= Timer(_pazienza, _cerca);
    }
  }

  /// Le cifre del codice a barre di un prodotto, dalla sua [foto]: le legge il Raspberry, che la foto non la tiene.
  Future<String> codiceDa(Uint8List foto) async {
    final api = ref.read(apiProvider);
    if (api == null) throw const ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");
    final j = await api.mandaFile('/cerca/codice', foto, metodo: 'POST');
    return Rete.capisci(() => j['codice'] as String);
  }

  /// Con «cerca» della tastiera, o con «Riprova».
  void subito() {
    if (state.testo.isEmpty || state.errore == null && _chiesto == state.testo) return;
    if (state.errore != null) state = Ricerca(testo: state.testo);
    _cerca();
  }

  /// Le risposte ancora in viaggio non servono più.
  void _basta() {
    _attesa?.cancel();
    _attesa = null;
    _risposte = _domande;
    _chiesto = '';
  }

  /// [dinuovo]: la stessa domanda di prima. Se non riesce resta quello che si vede.
  Future<void> _cerca({bool dinuovo = false}) async {
    _attesa?.cancel();
    _attesa = null;
    final ref = this.ref, api = ref.read(apiProvider), testo = state.testo;
    if (api == null) return;
    final domanda = ++_domande;
    _chiesto = testo;
    Ricerca esito;
    try {
      final j = await api.chiama('GET', '/cerca?q=${Uri.encodeQueryComponent(testo)}');
      List<T> tutti<T>(String chiave, T Function(Map<String, dynamic>) come) => [
        for (final x in j[chiave] as List<dynamic>? ?? const []) come(x as Map<String, dynamic>),
      ];
      esito = Rete.capisci(
        () => Ricerca(
          testo: testo,
          trovati: tutti('risultati', Trovato.daJson),
          altri: j['altri'] as int? ?? 0,
          garanzie: [for (final id in j['garanzie'] as List<dynamic>? ?? const []) id as String],
          daControllare: tutti('da_controllare', DaControllare.daJson),
          risposta: testo,
          corretto: j['corretto'] as String?,
        ),
      );
    } catch (e) {
      esito = Ricerca(testo: testo, errore: e);
    }
    // Arrivata dopo una più nuova; o non riuscita, mentre ne arriva una più nuova
    if (!ref.mounted || domanda <= _risposte || esito.errore != null && domanda < _domande) return;
    _risposte = domanda;
    final altro = state.testo != testo; // intanto si è scritto ancora
    if (esito.errore == null) {
      state = esito.per(state.testo);
    } else if (!altro && !dinuovo) {
      state = esito;
    }
    if (altro && domanda == _domande) await _cerca();
  }
}

final ricercaProvider = NotifierProvider.autoDispose<RicercaNotifier, Ricerca>(RicercaNotifier.new);
