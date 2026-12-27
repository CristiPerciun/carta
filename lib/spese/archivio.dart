// Il cuore dell'app: tiene insieme quello che ha dato il server e quello che è stato scritto qui e non è ancora partito.
// Le schermate non lo usano: passano da codaProvider, avvioProvider e vistaMeseProvider.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/eventi.dart';
import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import '../mese/mese.dart';
import 'avvio.dart';
import 'coda.dart';
import 'spesa.dart';

/// Tutto quello che il telefono sa di un account, in un valore solo. Una spesa che parte passa dalla coda al mese e ai
/// progetti in un colpo: chi guarda non la vede mai sparire, né contata due volte.
@immutable
class Ricordo {
  const Ricordo({
    this.letto = false,
    this.coda = const [],
    this.avvio,
    this.erroreAvvio,
    this.mesi = const {},
    this.errori = const {},
  });

  /// Falso finché non si è guardato che cosa c'è sul telefono.
  final bool letto;

  /// In ordine di partenza.
  final List<Operazione> coda;

  /// Come sono sul server, senza quello che aspetta in [coda].
  final Avvio? avvio;
  final Map<AnnoMese, MeseLetto> mesi;

  /// Perché l'ultima lettura non è riuscita; niente se è riuscita.
  final ErroreRete? erroreAvvio;
  final Map<AnnoMese, ErroreRete> errori;

  /// Tutte le spese ricordate, come sono sul server.
  Iterable<Spesa> get note => mesi.values.expand((m) => m.spese);

  /// Vero se in coda c'è una spesa di quel mese.
  bool scrittoIn(AnnoMese mese) => coda.any((o) => o.dopo != null && mese.contiene(o.dopo!.data));

  /// Vero se qualcosa deve ancora partire. Le rifiutate no: aspettano chi le ha scritte.
  bool get aspetta => coda.any((o) => o.errore == null);

  Ricordo _con({
    List<Operazione>? coda,
    Avvio? avvio,
    ErroreRete? Function()? erroreAvvio,
    Map<AnnoMese, MeseLetto>? mesi,
    Map<AnnoMese, ErroreRete>? errori,
  }) => Ricordo(
    letto: true,
    coda: coda ?? this.coda,
    avvio: avvio ?? this.avvio,
    erroreAvvio: erroreAvvio == null ? this.erroreAvvio : erroreAvvio(),
    mesi: mesi ?? this.mesi,
    errori: errori ?? this.errori,
  );

  /// La coda senza le operazioni delle spese [via], e con [nuova].
  List<Operazione> _codaCon(Set<String> via, Operazione? nuova) => _inOrdine([
    for (final o in coda)
      if (!via.contains(o.id)) o,
    ?nuova,
  ]);
}

List<Operazione> _inOrdine(List<Operazione> coda) =>
    coda..sort((a, b) => a.n != b.n ? a.n - b.n : a.id.compareTo(b.id));

/// Il lavoro di un account da quando entra a quando esce: tiene il [Ricordo], manda la coda e rilegge dal server.
///
/// Perché niente si perda e niente si conti due volte:
/// - quello che si salva è prima di tutto scritto sul telefono, e ci resta finché il server non ha risposto;
/// - una spesa arrivata esce dalla coda ed entra nei dati ricordati con una scrittura sola, tutta o niente;
/// - si parla con il server una richiesta alla volta: una lettura partita prima di un invio non saprebbe della spesa
///   appena arrivata, e la farebbe sparire;
/// - se di un invio non si è saputo l'esito si rimanda uguale: l'id e il momento sono gli stessi, il server lo sa.
class Archivio {
  Archivio({
    required this._api,
    required this._deposito,
    required this._ora,
    required this._tolte,
    required Stream<void> risveglio,
  }) {
    _pronto = _inFila(() async {
      try {
        await _carica();
      } on ErroreDeposito {
        // senza deposito l'app si apre lo stesso, con i dati del server; chi salva invece saprà che non si può
        _ricorda(_ricordo._con());
      }
    });
    _ascolto = risveglio.listen((_) {
      _leggereAvvio = true;
      lavora();
    });
    lavora();
  }

  final ApiCarta _api;
  final Deposito _deposito;
  final DateTime Function() _ora;
  late final _chiavi = Chiavi(_api.email);
  late final Future<void> _pronto;
  late final StreamSubscription<void> _ascolto;

  Ricordo get ricordo => _ricordo;
  Ricordo _ricordo = const Ricordo();

  /// Chi vuole sapere quando cambia [ricordo].
  void Function(Ricordo ricordo)? quandoCambia;

  /// Vero quando chi era entrato è uscito: da qui in poi non si tocca più niente.
  bool _chiuso = false;

  void chiudi() {
    _chiuso = true;
    _sveglia?.cancel();
    _ascolto.cancel();
  }

  void _ricorda(Ricordo nuovo) {
    if (_chiuso) return;
    _ricordo = nuovo;
    quandoCambia?.call(nuovo);
  }

  // ------------------------------------------------------------------ il telefono

  Future<void> _fila = Future.value();

  /// Quello che è scritto e quello che si ricorda cambiano insieme, un passo alla volta: due passi accavallati
  /// potrebbero lasciarli diversi. Il primo è [_carica], quindi nessuno scrive prima di sapere che cosa c'è già.
  Future<T> _inFila<T>(Future<T> Function() passo) {
    final esito = _fila.then((_) => passo());
    _fila = esito.then((_) {}, onError: (_) {});
    return esito;
  }

  /// Falso se all'inizio il deposito non si è aperto: ci si riprova prima di mandare qualcosa.
  bool _caricato = false;

  Future<void> _carica() async {
    final voci = await _deposito.leggi(_chiavi.tutte);
    _caricato = true;
    final coda = _codaDa(voci), mesi = _quelle(voci, _chiavi.mesi, MeseLetto.daJson);
    // Possono essere già partite, prima di chiudere l'app, senza sapere com'è andata
    _inDubbio.addAll([
      for (final o in coda)
        if (o.errore == null) o.id,
    ]);
    _ricorda(
      _ricordo._con(
        coda: coda,
        avvio: _da(voci[_chiavi.avvio], Avvio.daJson),
        mesi: {..._ricordo.mesi, for (final m in mesi) m.mese: m},
      ),
    );
  }

  List<Operazione> _codaDa(Map<String, String> voci) => _inOrdine(_quelle(voci, _chiavi.coda, Operazione.daJson));

  static List<T> _quelle<T>(Map<String, String> voci, String prefisso, T Function(Map<String, dynamic>) leggi) => [
    for (final MapEntry(:key, :value) in voci.entries)
      if (key.startsWith(prefisso)) ?_da(value, leggi),
  ];

  /// Null se la voce non c'è o non si capisce: quello che si ricorda per comodità non deve bloccare il resto.
  static T? _da<T>(String? voce, T Function(Map<String, dynamic>) leggi) {
    if (voce == null) return null;
    try {
      return leggi(jsonDecode(voce) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ scrivere

  /// Più modifiche alla stessa spesa sono un'operazione sola, al posto della prima.
  Future<void> salva(Spesa spesa, {Spesa? prima}) => _scrivi(spesa.id, (gia) {
    // Una spesa tolta non torna: se il server può già saperlo, rimetterla vuol dire scriverne un'altra uguale
    final tolta = gia != null && gia.dopo == null && gia.errore == null && _puoEsserePartita(spesa.id);
    if (tolta || _tolte.contains(spesa.id)) {
      return Operazione(n: _numero(), dopo: Spesa.daJson({...spesa.toJson(), 'id': nuovoId(), 'scontrino': null}));
    }
    final base = gia == null ? _sulServer(spesa.id) ?? prima : gia.prima;
    final ultima = gia?.dopo ?? base;
    // Il server tiene la versione più recente: questa deve esserlo anche se l'orologio del telefono è indietro
    final nuova = ultima != null && spesa.modificata <= ultima.modificata
        ? spesa.con(modificata: ultima.modificata + 1)
        : spesa;
    return gia?.salvata(nuova) ?? Operazione(n: _numero(), prima: base, dopo: nuova);
  });

  Future<void> togli(Spesa spesa) =>
      _scrivi(spesa.id, (gia) => gia?.tolta() ?? Operazione(n: _numero(), prima: _sulServer(spesa.id) ?? spesa));

  Future<void> scarta(String id) => _inFila(() async {
    var via = false;
    await _deposito.cambia([_chiavi.inCoda(id)], (voci) {
      // solo se è ancora ferma: se intanto è stata corretta deve partire
      via = _da(voci[_chiavi.inCoda(id)], Operazione.daJson)?.errore != null;
      return via ? {_chiavi.inCoda(id): null} : const {};
    });
    if (via) _ricorda(_ricordo._con(coda: _ricordo._codaCon({id}, null)));
  });

  Future<void> _scrivi(String id, Operazione Function(Operazione? gia) come) async {
    await _inFila(() async {
      late Operazione nuova;
      final chiave = _chiavi.inCoda(id);
      // Si parte da quello che è scritto e non da quello che si ricorda: un'altra scheda può averlo cambiato
      await _deposito.cambia([chiave], (voci) {
        nuova = come(_da(voci[chiave], Operazione.daJson));
        return {_chiavi.inCoda(nuova.id): jsonEncode(nuova)};
      });
      _ricorda(_ricordo._con(coda: _ricordo._codaCon({nuova.id}, nuova)));
    });
    if (!_protetto) {
      _protetto = true;
      unawaited(_deposito.proteggi());
    }
    unawaited(lavora());
  }

  bool _protetto = false;

  /// Com'è nei dati ricordati, che sono quelli da cui si parte per i conti.
  Spesa? _sulServer(String id) => _ricordo.note.where((s) => s.id == id).firstOrNull;

  /// Vero anche se l'operazione l'ha scritta un'altra scheda, che può averla già mandata.
  bool _puoEsserePartita(String id) => _inDubbio.contains(id) || !_ricordo.coda.any((o) => o.id == id);

  int _ultimo = 0;

  /// Cresce sempre, anche tra una volta e l'altra che si apre l'app e tra due schede.
  int _numero() =>
      _ultimo = max(_ora().millisecondsSinceEpoch, max(_ultimo, _ricordo.coda.fold(0, (n, o) => max(n, o.n))) + 1);

  // ------------------------------------------------------------------ il server

  static const _primaAttesa = Duration(seconds: 10), _attesaPiuLunga = Duration(minutes: 5);
  Duration _attesa = _primaAttesa;
  Timer? _sveglia;
  Future<void>? _lavoro;
  bool _ancora = false;

  /// Che cosa c'è da rileggere: resta qui finché non riesce.
  bool _leggereAvvio = true;
  final _leggereMesi = <AnnoMese>{};

  /// I mesi che qualcuno ha guardato.
  final _aperti = <AnnoMese>{};

  /// Le spese mandate senza sapere com'è andata: il server può averle già contate, o tolte.
  final _inDubbio = <String>{};

  /// Quelle tolte anche dal server da quando si è aperta l'app: con lo stesso id non le vuole più.
  final Set<String> _tolte;

  /// Qualcuno guarda [mese]: lo si rilegge. Non cambia niente prima di aver risposto, quindi si può chiamare anche
  /// mentre un provider si costruisce.
  void apri(AnnoMese mese) {
    _aperti.add(mese);
    _leggereMesi.add(mese);
    lavora();
  }

  /// Qualcosa è cambiato sul server senza passare dalla coda: uno scontrino confermato, una scadenza scritta, un
  /// progetto. Si rilegge tutto quello che qualcuno ha guardato.
  Future<void> rileggi() {
    _leggereAvvio = true;
    _leggereMesi.addAll(_aperti);
    return lavora();
  }

  Future<void> aggiorna(AnnoMese mese) {
    _leggereAvvio = true;
    _leggereMesi.add(mese);
    // Senza dati da mostrare, chi preme «Riprova» deve vedere che si sta provando
    if (_ricordo.errori.containsKey(mese) && !_ricordo.mesi.containsKey(mese)) {
      _ricorda(_ricordo._con(errori: {..._ricordo.errori}..remove(mese)));
    }
    return lavora();
  }

  /// Manda la coda, poi rilegge quello che serve. Finisce quando ha finito o si è fermato; non lancia mai.
  Future<void> lavora() {
    _attesa = _primaAttesa; // c'è un motivo nuovo per provare: si ricomincia dalle attese brevi
    return _parti();
  }

  Future<void> _parti() {
    _sveglia?.cancel();
    if (_chiuso) return Future.value();
    _ancora = true;
    return _lavoro ??= _giri();
  }

  /// Un giro alla volta. Chi chiama a metà di un giro ne aggiunge uno, così quello che ha appena scritto parte.
  Future<void> _giri() async {
    await _pronto;
    while (_ancora && !_chiuso) {
      _ancora = false;
      try {
        final fermo = await _spedisci();
        if (!_chiuso) await _rileggi(fermo);
      } catch (e, traccia) {
        // un errore dell'app va segnalato, ma non deve fermare la coda per sempre
        Zone.current.handleUncaughtError(e, traccia);
      }
    }
    _lavoro = null; // nello stesso passo in cui si è visto che non c'è altro da fare
    if (_chiuso || !_ricordo.aspetta && !_leggereAvvio && _leggereMesi.isEmpty) return;
    _sveglia = Timer(_attesa, _parti);
    _attesa = _attesa * 2 < _attesaPiuLunga ? _attesa * 2 : _attesaPiuLunga;
  }

  /// Manda le operazioni in ordine, una alla volta. Torna l'errore che l'ha fermato, null se non aspetta più niente.
  Future<ErroreRete?> _spedisci() async {
    while (!_chiuso) {
      try {
        final prossima = await _inFila(_prossima);
        if (prossima == null || _chiuso) return null;
        final (operazione, scritta) = prossima;
        // Le nuove si aggiungono ai conti dei progetti senza sbagliare. Se invece si corregge o si toglie, o non si è
        // sicuri che il server non l'avesse già, i conti giusti sono i suoi: dopo si richiedono
        if (operazione.prima != null || _inDubbio.contains(operazione.id)) _leggereAvvio = true;
        _inDubbio.add(operazione.id);
        final Spesa? spesa;
        try {
          spesa = await _manda(operazione);
        } on ErroreRete catch (e) {
          if (_chiuso || e.tipo != TipoErrore.rifiutata) return e;
          await _inFila(() => _ferma(operazione, scritta, e.messaggio));
          continue;
        }
        _attesa = _primaAttesa;
        // Se si è usciti nel frattempo resta in coda: al rientro si rimanda, e non cambia niente
        if (!_chiuso) await _inFila(() => _arrivata(operazione, scritta, spesa));
      } on ErroreRete catch (e) {
        return e; // il deposito non risponde: si riprova come quando manca la rete
      }
    }
    return null;
  }

  /// La prima operazione che può partire, e com'è scritta sul telefono. Si rilegge ogni volta: un'altra scheda aperta
  /// può aver mandato, aggiunto o corretto qualcosa, e mandare una versione superata rifarebbe una spesa già tolta.
  Future<(Operazione, String)?> _prossima() async {
    final voci = await _deposito.leggi(_chiavi.coda);
    if (_chiuso) return null;
    // Se ne manca una l'ha mandata un'altra scheda, che l'ha già messa nei dati ricordati
    if (!_caricato || _ricordo.coda.any((o) => !voci.containsKey(_chiavi.inCoda(o.id)))) {
      await _carica();
      return _prossima();
    }
    final coda = _codaDa(voci);
    if (jsonEncode(coda) != jsonEncode(_ricordo.coda)) {
      final note = {for (final o in _ricordo.coda) o.id};
      _inDubbio.addAll([
        for (final o in coda)
          if (o.errore == null && !note.contains(o.id)) o.id,
      ]);
      _ricorda(_ricordo._con(coda: coda));
    }
    final prima = coda.where((o) => o.errore == null).firstOrNull;
    return prima == null ? null : (prima, voci[_chiavi.inCoda(prima.id)]!);
  }

  Future<Spesa?> _manda(Operazione o) async {
    final dopo = o.dopo;
    if (dopo == null) {
      await _api.chiama('DELETE', '/spese/${o.id}');
      return null;
    }
    final risposta = await _api.chiama('PUT', '/spese/${o.id}', dopo.corpo());
    return Rete.capisci(() => Spesa.daJson(risposta));
  }

  /// Il server ha [spesa], o più niente. Una scrittura sola la toglie dalla coda e la mette nei dati ricordati, così
  /// chiudendo l'app a metà resta tutto com'era e si rimanda. Se intanto è cambiata, resta in coda la nuova versione.
  Future<void> _arrivata(Operazione o, String scritta, Spesa? spesa) async {
    final fatte = effetti([Operazione(n: o.n, prima: o.prima, dopo: spesa, nuova: o.nuova)], _ricordo.note);
    final chiave = _chiavi.inCoda(o.id);
    final mesi = {
      for (final f in fatte)
        for (final s in [?f.prima, ?f.dopo]) ...{AnnoMese.di(s.data), AnnoMese.di(s.data).dopo},
      // Se non si era saputo l'esito, rileggendo può essere comparsa una versione precedente, anche in un altro mese
      for (final m in _ricordo.mesi.values)
        if (m.nomina(o.id)) m.mese,
    };
    // Un mese mai letto ma guardato mostrava la spesa dalla coda: deve continuare a mostrarla
    MeseLetto? nuovo(AnnoMese m) =>
        spesa != null && m.contiene(spesa.data) && _aperti.contains(m) ? MeseLetto(mese: m) : null;
    // Tolta la spesa, i suoi rimborsi ancora in coda non hanno più dove andare
    final inutili = {
      for (final altra in _ricordo.coda)
        if (spesa == null && (altra.dopo ?? altra.prima)!.rimborsoDi == o.id) altra.id,
    };

    Operazione? resto;
    var altrove = false;
    await _deposito.cambia([chiave, _chiavi.avvio, ...mesi.map(_chiavi.mese)], (voci) {
      final adesso = voci[chiave];
      altrove = adesso == null;
      if (altrove) return const {};
      resto = adesso == scritta ? null : _da(adesso, Operazione.daJson)?.resto(spesa);
      final avvio = _da(voci[_chiavi.avvio], Avvio.daJson);
      return {
        for (final id in inutili) _chiavi.inCoda(id): null,
        chiave: resto == null ? null : jsonEncode(resto),
        if (avvio != null) _chiavi.avvio: jsonEncode(fatte.fold<Avvio>(avvio, (a, f) => a.con(f))),
        for (final m in mesi)
          if (_da(voci[_chiavi.mese(m)], MeseLetto.daJson) ?? nuovo(m) case final letto?)
            _chiavi.mese(m): jsonEncode(fatte.fold<MeseLetto>(letto, (l, f) => l.con(f))),
      };
    });
    _inDubbio.remove(o.id);
    _tolte.addAll([
      for (final f in fatte)
        if (f.dopo == null) f.id,
    ]);
    if (altrove) return _carica();
    final avvio = _ricordo.avvio;
    _ricorda(
      _ricordo._con(
        coda: _ricordo._codaCon({o.id, ...inutili}, resto),
        avvio: avvio == null ? null : fatte.fold<Avvio>(avvio, (a, f) => a.con(f)),
        mesi: {
          ..._ricordo.mesi,
          for (final m in mesi)
            if (_ricordo.mesi[m] ?? nuovo(m) case final letto?) m: fatte.fold<MeseLetto>(letto, (l, f) => l.con(f)),
        },
      ),
    );
  }

  /// Il server l'ha rifiutata: resta sul telefono con la sua frase. Se intanto è stata corretta, partirà la correzione.
  /// Un rifiuto vuol dire che qui si sa qualcosa di vecchio, come un progetto che non c'è più: si rilegge.
  Future<void> _ferma(Operazione o, String scritta, String frase) async {
    final chiave = _chiavi.inCoda(o.id), ferma = o.rifiutata(frase);
    var uguale = false;
    await _deposito.cambia([chiave], (voci) {
      uguale = voci[chiave] == scritta;
      return uguale ? {chiave: jsonEncode(ferma)} : const {};
    });
    _inDubbio.remove(o.id);
    _leggereAvvio = true;
    _leggereMesi.addAll([
      for (final m in _ricordo.mesi.values)
        if (m.nomina(o.id)) m.mese,
    ]);
    if (uguale) _ricorda(_ricordo._con(coda: _ricordo._codaCon({o.id}, ferma)));
  }

  /// Rilegge l'avvio e i mesi che servono. [fermo] è l'errore che ha fermato la coda: se non rispondeva nessuno non
  /// serve chiedere ancora, si aspetterebbero altri dodici secondi per saperlo.
  Future<void> _rileggi(ErroreRete? fermo) async {
    final assente = fermo?.tipo == TipoErrore.assente ? fermo : null;
    // Nello speso dei progetti può esserci già una spesa mandata senza saperne l'esito, che qui si aggiungerebbe
    // un'altra volta: finché non si sa si tengono i conti di prima
    final dubbio = _ricordo.avvio != null && _ricordo.coda.any((o) => o.errore == null && _inDubbio.contains(o.id));
    final mesi = {..._leggereMesi}, avvio = _leggereAvvio && !dubbio;
    _leggereMesi.clear();
    if (avvio) _leggereAvvio = false;
    await Future.wait([if (avvio) _rileggiAvvio(assente), for (final m in mesi) _rileggiMese(m, assente)]);
  }

  Future<void> _rileggiAvvio(ErroreRete? assente) async {
    try {
      if (assente != null) throw assente;
      final risposta = await _api.chiama('GET', '/avvio');
      final avvio = Rete.capisci(() => Avvio.daJson(risposta));
      await _inFila(() async {
        await _conserva(_chiavi.avvio, avvio);
        _ricorda(_ricordo._con(avvio: avvio, erroreAvvio: () => null));
      });
    } on ErroreRete catch (e) {
      _leggereAvvio = _leggereAvvio || e.passa;
      _ricorda(_ricordo._con(erroreAvvio: () => e));
    }
  }

  Future<void> _rileggiMese(AnnoMese mese, ErroreRete? assente) async {
    try {
      if (assente != null) throw assente;
      final risposta = await _api.chiama('GET', '/mese/$mese');
      final letto = Rete.capisci(() => MeseLetto.daJson(risposta, letto: _ora()));
      await _inFila(() async {
        await _conserva(_chiavi.mese(mese), letto);
        _ricorda(_ricordo._con(mesi: {..._ricordo.mesi, mese: letto}, errori: {..._ricordo.errori}..remove(mese)));
      });
    } on ErroreRete catch (e) {
      if (e.passa) _leggereMesi.add(mese);
      _ricorda(_ricordo._con(errori: {..._ricordo.errori, mese: e}));
    }
  }

  /// Per ritrovarlo la prossima volta. Se il telefono non ci riesce si va avanti: sul server c'è.
  Future<void> _conserva(String chiave, Object dati) async {
    if (_chiuso) return; // chi è uscito non vuole lasciare niente
    try {
      await _deposito.scrivi({chiave: jsonEncode(dati)});
    } on ErroreDeposito {
      // pazienza
    }
  }
}

/// Resta anche se la sessione si chiude e si rientra: chi ci ripensa può farlo dopo.
final _tolteProvider = Provider<Set<String>>((ref) => {});

/// Un archivio per ogni accesso: uscendo si chiude, e quello dopo riparte da quello che c'è sul telefono. Va avanti anche
/// quando nessuna schermata lo guarda, perché i suoi timer e i segnali della pagina non passano da Riverpod.
final archivioProvider = Provider<Archivio?>((ref) {
  final api = ref.watch(apiProvider);
  if (api == null) return null;
  final archivio = Archivio(
    api: api,
    deposito: ref.watch(depositoProvider),
    ora: ref.watch(oraProvider),
    tolte: ref.watch(_tolteProvider),
    risveglio: ref.watch(risveglioProvider),
  );
  ref.onDispose(archivio.chiudi);
  return archivio;
});

class RicordoNotifier extends Notifier<Ricordo> {
  @override
  Ricordo build() {
    final archivio = ref.watch(archivioProvider);
    if (archivio == null) return const Ricordo();
    archivio.quandoCambia = (ricordo) => state = ricordo;
    ref.onDispose(() => archivio.quandoCambia = null);
    return archivio.ricordo;
  }
}

final ricordoProvider = NotifierProvider<RicordoNotifier, Ricordo>(RicordoNotifier.new);

/// Da chiamare dopo una modifica riuscita che non passa dalla coda. Non lancia: se il server non risponde si riprova.
final rileggiProvider = Provider<Future<void> Function()>((ref) {
  final archivio = ref.watch(archivioProvider);
  return () => archivio?.rileggi() ?? Future.value();
});
