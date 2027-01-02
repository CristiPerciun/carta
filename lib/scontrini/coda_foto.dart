// Gli scontrini fotografati qui che il server non ha ancora per intero. Fanno le stesse promesse delle spese scritte
// (spese/archivio.dart): prima di tutto sono scritti sul telefono, partono da soli appena si può, e rimandarli non crea
// doppioni. Hanno però una fila loro: una foto pesa mille volte una spesa, e non deve farla aspettare.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/eventi.dart';
import '../comune/file.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';

/// Quanti pezzi può avere al massimo uno scontrino lungo.
const pezziMassimi = 4;

/// Uno scontrino che aspetta di partire. I suoi pezzi stanno nel deposito, uno per voce: qui c'è solo il resto.
@immutable
class FotoInCoda {
  const FotoInCoda({
    required this.n,
    required this.id,
    required this.tipi,
    this.progetto,
    required this.modificato,
    this.alPostoDi,
    this.originale,
    this.arrivati = const {},
    this.partito = false,
    this.tolto = false,
    this.errore,
    this.inViaggio = false,
  });

  factory FotoInCoda.daJson(Map<String, dynamic> j) => FotoInCoda(
    n: j['n'] as int,
    id: j['id'] as String,
    tipi: [for (final t in j['tipi'] as List<dynamic>) t as String],
    progetto: j['progetto'] as String?,
    modificato: j['modificato'] as int,
    alPostoDi: j['al_posto_di'] as String?,
    originale: j['originale'] as String?,
    arrivati: {for (final n in j['arrivati'] as List<dynamic>) n as int},
    partito: j['partito'] as bool,
    tolto: j['tolto'] as bool,
    errore: j['errore'] as String?,
  );

  /// L'ordine in cui sono nati: partono così.
  final int n;
  final String id;

  /// Di ogni pezzo: image/jpeg o application/pdf.
  final List<String> tipi;

  /// L'id del progetto scelto prima di leggerlo, o null.
  final String? progetto;
  final int modificato;

  /// L'id di uno scontrino illeggibile rifatto con questo: si scarta quando questo è al sicuro, e non prima.
  final String? alPostoDi;

  /// L'id dello scontrino di cui questo è il reso, se si è partiti da lì.
  final String? originale;

  /// I pezzi che il server ha già, contando da uno.
  final Set<int> arrivati;

  /// Vero da quando si è provato a mandarlo: il server può saperne qualcosa anche se non ha risposto.
  final bool partito;

  /// Buttato via dopo averlo mandato in parte: resta da dirlo al server.
  final bool tolto;

  /// La frase con cui il server l'ha rifiutato: da solo non riparte più.
  final String? errore;

  /// Vero mentre lo si sta mandando. Non si scrive sul telefono.
  final bool inViaggio;

  int get pezzi => tipi.length;

  /// Il primo pezzo che manca al server, o null se li ha tutti.
  int? get manca => [
    for (var n = 1; n <= pezzi; n++)
      if (!arrivati.contains(n)) n,
  ].firstOrNull;

  FotoInCoda con({Set<int>? arrivati, bool? partito, bool? tolto, String? Function()? errore, bool? inViaggio}) =>
      FotoInCoda(
        n: n,
        id: id,
        tipi: tipi,
        progetto: progetto,
        modificato: modificato,
        alPostoDi: alPostoDi,
        originale: originale,
        arrivati: arrivati ?? this.arrivati,
        partito: partito ?? this.partito,
        tolto: tolto ?? this.tolto,
        errore: errore == null ? this.errore : errore(),
        inViaggio: inViaggio ?? this.inViaggio,
      );

  Map<String, dynamic> toJson() => {
    'n': n,
    'id': id,
    'tipi': tipi,
    'progetto': progetto,
    'modificato': modificato,
    'al_posto_di': alPostoDi,
    if (originale != null) 'originale': originale,
    'arrivati': arrivati.toList()..sort(),
    'partito': partito,
    'tolto': tolto,
    'errore': errore,
  };
}

/// Dove stanno sul telefono. Fuori dalle chiavi dell'account (comune/deposito.dart): quelle si leggono tutte insieme a ogni
/// apertura, e si tolgono uscendo. Le foto si leggono una alla volta, e uscendo restano: partono quando rientra lui.
class ChiaviFoto {
  ChiaviFoto(String email) : _tutte = 'foto/${Uri.encodeComponent(email)}/';

  final String _tutte;

  /// Una voce piccola per ogni scontrino, e una per ognuno dei suoi pezzi.
  String get teste => '${_tutte}coda/';
  String testa(String id) => '$teste$id';
  String pezzo(String id, int n) => '${_tutte}pezzo/$id/$n';
  Iterable<String> pezzi(FotoInCoda f) => [for (var n = 1; n <= f.pezzi; n++) pezzo(f.id, n)];
}

/// Porta al server gli scontrini di un account, da quando entra a quando esce. Un passo alla volta, e ogni passo riparte
/// da quello che è scritto sul telefono: così non importa se nel frattempo l'app si è chiusa, se un'altra scheda ne ha
/// mandato un pezzo, o se chi l'ha scattato l'ha buttato via.
class Corriere {
  Corriere({
    required this._api,
    required this._deposito,
    required this._ora,
    required this._consegnato,
    required Stream<void> risveglio,
  }) {
    _ascolto = risveglio.listen((_) => lavora());
    lavora();
  }

  final ApiCarta _api;
  final Deposito _deposito;
  final DateTime Function() _ora;

  /// Il server ha uno scontrino nuovo, o uno di meno.
  final void Function() _consegnato;
  late final _chiavi = ChiaviFoto(_api.email);
  late final StreamSubscription<void> _ascolto;

  /// In ordine di partenza.
  List<FotoInCoda> get coda => _coda;
  List<FotoInCoda> _coda = const [];

  /// Chi vuole sapere quando cambia [coda].
  void Function(List<FotoInCoda> coda)? quandoCambia;

  /// Vero quando chi era entrato è uscito: da qui in poi non si tocca più niente.
  bool _chiuso = false;

  void chiudi() {
    _chiuso = true;
    _sveglia?.cancel();
    _ascolto.cancel();
  }

  // ------------------------------------------------------------------ il telefono

  Future<void> _fila = Future.value();

  /// Quello che è scritto e quello che si ricorda cambiano insieme, un passo alla volta: due passi accavallati
  /// potrebbero lasciarli diversi. Qui non si aspetta mai il server.
  Future<T> _inFila<T>(Future<T> Function() passo) {
    final esito = _fila.then((_) => passo());
    _fila = esito.then((_) {}, onError: (_) {});
    return esito;
  }

  void _ricorda(Iterable<FotoInCoda> coda) {
    if (_chiuso) return;
    _coda = List.unmodifiable(coda.toList()..sort((a, b) => a.n != b.n ? a.n - b.n : a.id.compareTo(b.id)));
    quandoCambia?.call(_coda);
  }

  static FotoInCoda? _da(String? voce) {
    if (voce == null) return null;
    try {
      return FotoInCoda.daJson(jsonDecode(voce) as Map<String, dynamic>);
    } catch (_) {
      return null; // di una versione più nuova dell'app: la prenderà lei
    }
  }

  /// Che cosa c'è adesso sul telefono. Un'altra scheda può aver aggiunto, mandato o tolto qualcosa.
  Future<void> _rileggi() => _inFila(() async {
    final voci = await _deposito.leggi(_chiavi.teste);
    final scritte = [for (final v in voci.values) ?_da(v)];
    final viste = {for (final f in _coda) f.id: f};
    final uguali = scritte.length == _coda.length && scritte.every((f) => jsonEncode(f) == jsonEncode(viste[f.id]));
    if (!uguali) _ricorda([for (final f in scritte) f.con(inViaggio: viste[f.id]?.inViaggio)]);
  });

  /// Cambia la voce di uno scontrino, se c'è ancora: torna falso se non c'è più. [come] torna null per toglierlo, con i
  /// suoi pezzi.
  Future<bool> _cambia(String id, FotoInCoda? Function(FotoInCoda adesso) come) => _inFila(() async {
    var cera = false;
    FotoInCoda? dopo;
    await _deposito.cambia([_chiavi.testa(id)], (voci) {
      final adesso = _da(voci[_chiavi.testa(id)]);
      cera = adesso != null;
      if (adesso == null) return const {};
      dopo = come(adesso);
      return {
        _chiavi.testa(id): dopo == null ? null : jsonEncode(dopo),
        // Buttato via, o arrivato: i pezzi non servono più a nessuno
        if (dopo == null || dopo!.tolto)
          for (final pezzo in _chiavi.pezzi(adesso)) pezzo: null,
      };
    });
    _ricorda([
      for (final f in _coda)
        if (f.id != id) f,
      ?dopo?.con(inViaggio: _coda.any((f) => f.id == id && f.inViaggio)),
    ]);
    return cera;
  });

  /// Torna quando è al sicuro sul telefono, tutto o niente. Con lo stesso [id] si può riprovare: è sempre lo stesso.
  Future<void> aggiungi(
    String id,
    List<FileScelto> pezzi, {
    String? progetto,
    String? alPostoDi,
    String? originale,
  }) async {
    await _inFila(() async {
      final adesso = _ora().millisecondsSinceEpoch;
      final foto = FotoInCoda(
        n: max(adesso, _coda.fold(0, (n, f) => max(n, f.n)) + 1),
        id: id,
        tipi: [for (final p in pezzi) p.tipo],
        progetto: progetto,
        modificato: adesso,
        alPostoDi: alPostoDi,
        originale: originale,
      );
      await _deposito.scrivi({
        _chiavi.testa(id): jsonEncode(foto),
        for (final (i, p) in pezzi.indexed) _chiavi.pezzo(id, i + 1): base64Encode(p.byte),
      });
      _ricorda([
        for (final f in _coda)
          if (f.id != id) f,
        foto,
      ]);
    });
    if (!_protetto) {
      _protetto = true;
      unawaited(_deposito.proteggi());
    }
    unawaited(lavora());
  }

  bool _protetto = false;

  /// Uno rifiutato riparte, dall'inizio.
  Future<void> riprova(String id) async {
    _presentati.remove(id);
    await _cambia(id, (f) => f.con(errore: () => null));
    unawaited(lavora());
  }

  /// Lo butta via. Se il server può averne già un pezzo resta da dirlo a lui, e parte appena si può. Se lo si è già detto e
  /// lui non ha voluto, si lascia perdere. Lancia se intanto era arrivato: da lì in poi si butta dalla sua pagina.
  Future<void> scarta(String id) async {
    final cera = await _cambia(id, (f) {
      final inutile = !f.partito || f.tolto && f.errore != null;
      return inutile ? null : f.con(tolto: true, errore: () => null);
    });
    if (!cera) throw const ErroreRete(TipoErrore.rifiutata, 'Era già arrivata: la trovi in «Ti aspettano».');
    unawaited(lavora());
  }

  /// La foto di un pezzo ancora sul telefono, o null se non c'è più o si è rovinata.
  Future<Uint8List?> pezzo(String id, int n) async {
    final chiave = _chiavi.pezzo(id, n);
    final voce = (await _deposito.leggi(chiave))[chiave];
    try {
      return voce == null ? null : base64Decode(voce);
    } on FormatException {
      return null;
    }
  }

  // ------------------------------------------------------------------ il server

  static const _primaAttesa = Duration(seconds: 10), _attesaPiuLunga = Duration(minutes: 5);
  Duration _attesa = _primaAttesa;
  Timer? _sveglia;
  Future<void>? _lavoro;
  bool _ancora = false;

  /// Quelli che il server conosce già, da quando si è aperta l'app. Agli altri si comincia sempre dal presentarli: se la
  /// volta scorsa la risposta si è persa, è lui a dire se ha già tutto.
  final _presentati = <String>{};

  /// Manda quello che aspetta. Finisce quando ha finito o si è fermato; non lancia mai.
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

  Future<void> _giri() async {
    ErroreRete? fermo;
    // Il primo passo parte dopo chi l'ha chiesto: un provider che si sta costruendo non può cambiarne un altro
    await null;
    while (_ancora && !_chiuso) {
      _ancora = false;
      try {
        fermo = await _spedisci();
      } catch (e, traccia) {
        // un errore dell'app va segnalato, ma non deve fermare la coda per sempre
        Zone.current.handleUncaughtError(e, traccia);
      }
    }
    _lavoro = null; // nello stesso passo in cui si è visto che non c'è altro da fare
    if (fermo?.tipo == TipoErrore.sessione) chiudi(); // con un accesso finito non si insiste: si riparte rientrando
    if (_chiuso || fermo == null) return;
    _sveglia = Timer(_attesa, _parti);
    _attesa = _attesa * 2 < _attesaPiuLunga ? _attesa * 2 : _attesaPiuLunga;
  }

  /// Un passo dopo l'altro finché c'è qualcosa da mandare. Torna l'errore che l'ha fermato, null se non aspetta più niente.
  Future<ErroreRete?> _spedisci() async {
    ErroreRete? guasto;
    final saltati = <String>{};
    while (!_chiuso) {
      FotoInCoda? foto;
      try {
        await _rileggi();
        foto = _coda.where((f) => f.errore == null && !saltati.contains(f.id)).firstOrNull;
        if (foto == null || _chiuso) return guasto;
        await _passo(foto);
        _attesa = _primaAttesa;
      } on ErroreRete catch (e) {
        if (foto != null) _segnaViaggio(foto.id, false);
        if (_chiuso || foto == null || !const {TipoErrore.guasto, TipoErrore.rifiutata}.contains(e.tipo)) return e;
        if (e.tipo == TipoErrore.guasto) {
          // Se il server si rompe proprio con questo, gli altri non devono aspettarlo per sempre
          saltati.add(foto.id);
          guasto = e;
          continue;
        }
        try {
          // Se intanto lo si è buttato via, quello che non ha voluto non importa più: adesso c'è da dirgli quello
          await _cambia(foto.id, (f) => f.tolto && !foto!.tolto ? f : f.con(errore: () => e.messaggio));
        } on ErroreRete catch (e) {
          return e; // il deposito non risponde: si riprova come quando manca la rete
        }
      }
    }
    return guasto;
  }

  /// La prossima cosa da fare per [foto]: dirlo al server, mandare il primo pezzo che manca, o finire.
  Future<void> _passo(FotoInCoda foto) async {
    final id = foto.id;
    if (foto.tolto) {
      await _api.chiama('DELETE', '/scontrini/$id');
      if (!_chiuso) await _cambia(id, (_) => null);
      if (!_chiuso) _consegnato();
      return;
    }
    if (!foto.partito) {
      // Prima di mandare qualsiasi cosa, scritto: chi lo butta via dopo deve sapere che va detto anche al server
      await _cambia(id, (f) => f.con(partito: true));
      return;
    }
    if (!_presentati.contains(id)) {
      _segnaViaggio(id, true);
      final risposta = await _api.chiama('PUT', '/scontrini/$id', {
        'pezzi': foto.pezzi,
        'progetto': foto.progetto,
        if (foto.originale != null) 'originale': foto.originale,
        'modificato': foto.modificato,
      });
      // Se li ha già tutti la volta scorsa si era persa solo la risposta. Può anche averlo già letto, o confermato
      final tutti = Rete.capisci(
        () => (risposta['foto'] as List<dynamic>).length >= foto.pezzi || risposta['stato'] as String != 'da_leggere',
      );
      _presentati.add(id);
      if (tutti && !_chiuso) await _cambia(id, (f) => f.con(arrivati: {for (var n = 1; n <= f.pezzi; n++) n}));
      return;
    }
    if (foto.manca case final n?) {
      _segnaViaggio(id, true);
      final byte = await pezzo(id, n);
      if (_chiuso) return;
      if (byte == null) {
        // O lo si è buttato via proprio adesso, o il telefono aveva bisogno di spazio e se l'è preso
        const sparita = 'La foto non è più su questo telefono: scartala e rifalla.';
        await _cambia(id, (f) => f.tolto ? f : f.con(errore: () => sparita));
        return;
      }
      final risposta = await _api.mandaFile('/scontrini/$id/pezzi/$n', byte);
      final arrivati = Rete.capisci(() => {for (final n in risposta['arrivati'] as List<dynamic>) n as int});
      // Mandato, e lui dice di non averlo: rimandarglielo subito sarebbe un giro senza fine
      Rete.capisci(() => arrivati.contains(n) ? null : throw StateError('il pezzo $n non risulta'));
      if (!_chiuso) await _cambia(id, (f) => f.con(arrivati: arrivati));
      return;
    }
    if (foto.alPostoDi case final vecchio?) {
      try {
        await _api.chiama('DELETE', '/scontrini/$vecchio');
      } on ErroreRete catch (e) {
        if (e.tipo != TipoErrore.rifiutata) rethrow;
        // non c'è più, o non si può: questo intanto è al sicuro
      }
    }
    if (_chiuso) return;
    // Se lo si è buttato via proprio adesso, resta da dirlo al server
    await _cambia(id, (f) => f.tolto ? f : null);
    if (!_chiuso) _consegnato();
  }

  void _segnaViaggio(String id, bool inViaggio) {
    if (!_coda.any((f) => f.id == id && f.inViaggio != inViaggio)) return;
    _ricorda([for (final f in _coda) f.id == id ? f.con(inViaggio: inViaggio) : f]);
  }
}

/// Un corriere per ogni accesso, come l'archivio delle spese.
final corriereProvider = Provider<Corriere?>((ref) {
  final api = ref.watch(apiProvider);
  if (api == null) return null;
  final corriere = Corriere(
    api: api,
    deposito: ref.watch(depositoProvider),
    ora: ref.watch(oraProvider),
    risveglio: ref.watch(risveglioProvider),
    // «Ti aspettano» lo dà il server insieme al mese
    consegnato: () => ref.read(rileggiProvider)(),
  );
  ref.onDispose(corriere.chiudi);
  return corriere;
});

/// Gli scontrini che aspettano di partire. Restano sul telefono anche chiudendo l'app, e partono da soli appena si può.
class CodaFotoNotifier extends Notifier<List<FotoInCoda>> {
  @override
  List<FotoInCoda> build() {
    final corriere = ref.watch(corriereProvider);
    if (corriere == null) return const [];
    corriere.quandoCambia = (coda) => state = coda;
    ref.onDispose(() => corriere.quandoCambia = null);
    return corriere.coda;
  }

  /// Mette al sicuro uno scontrino, con i suoi pezzi. Se il telefono non ci riesce lancia, e non resta scritto niente.
  Future<void> aggiungi(
    String id,
    List<FileScelto> pezzi, {
    String? progetto,
    String? alPostoDi,
    String? originale,
  }) async => (await _corriere).aggiungi(id, pezzi, progetto: progetto, alPostoDi: alPostoDi, originale: originale);

  Future<void> riprova(String id) async => (await _corriere).riprova(id);

  Future<void> scarta(String id) async => (await _corriere).scarta(id);

  /// Prova adesso. Lo fa già da sola quando torna la rete, quando si torna sull'app e ogni tanto.
  Future<void> invia() async {
    await ref.read(sessioneProvider.future);
    await ref.read(corriereProvider)?.lavora();
  }

  Future<Corriere> get _corriere async {
    await ref.read(sessioneProvider.future); // appena aperta l'app non si sa ancora chi è entrato
    final corriere = ref.read(corriereProvider);
    if (corriere == null) {
      throw const ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");
    }
    return corriere;
  }
}

final codaFotoProvider = NotifierProvider<CodaFotoNotifier, List<FotoInCoda>>(CodaFotoNotifier.new);

/// Un pezzo ancora sul telefono, per farlo vedere mentre aspetta.
final pezzoInCodaProvider = FutureProvider.autoDispose.family<Uint8List?, (String, int)>((ref, quale) async {
  final (id, n) = quale;
  return ref.watch(corriereProvider)?.pezzo(id, n);
});
