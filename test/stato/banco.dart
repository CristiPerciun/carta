// Il banco di prova: un server finto che si comporta come API.md e che si può far andare male in tanti modi, e i
// telefoni (o le schede del browser) che gli parlano. Il tempo è quello di fakeAsync: i test durano niente.
import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:carta/accesso/sessione.dart';
import 'package:carta/comune/deposito.dart';
import 'package:carta/comune/deposito_altrove.dart';
import 'package:carta/comune/eventi.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/oggi.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/spese/avvio.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/spesa.dart';

export 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:carta/accesso/sessione.dart';
export 'package:carta/comune/deposito.dart';
export 'package:carta/comune/giorno.dart';
export 'package:carta/comune/oggi.dart';
export 'package:carta/comune/rete.dart';
export 'package:carta/mese/mese.dart';
export 'package:carta/spese/archivio.dart';
export 'package:carta/spese/avvio.dart';
export 'package:carta/spese/coda.dart';
export 'package:carta/spese/spesa.dart';

const email = 'prova@esempio.it', altraEmail = 'altra@esempio.it';

/// Un sabato, come nei disegni.
final inizio = DateTime(2027, 1, 16, 10);
const gennaio = AnnoMese(2027, 1), dicembre = AnnoMese(2026, 12), febbraio = AnnoMese(2027, 2);

const categorie = [
  {'id': 'alimentari', 'nome': 'Alimentari', 'icona': 'carrello', 'colore': 2},
  {'id': 'casa', 'nome': 'Casa e lavori', 'icona': 'martello', 'colore': 1},
  {'id': 'bollette', 'nome': 'Bollette', 'icona': 'fulmine', 'colore': 4},
  {'id': 'abbonamenti', 'nome': 'Abbonamenti', 'icona': 'ricorrente', 'colore': 3},
  {'id': 'trasporti', 'nome': 'Trasporti', 'icona': 'auto', 'colore': 5},
  {'id': 'fuori', 'nome': 'Fuori casa', 'icona': 'tazza', 'colore': 6},
  {'id': 'salute', 'nome': 'Salute', 'icona': 'cuore', 'colore': 7},
  {'id': 'persona', 'nome': 'Persona', 'icona': 'maglia', 'colore': 8},
  {'id': 'altro', 'nome': 'Altro', 'icona': 'puntini', 'colore': 0},
];

Spesa spesa(
  String id,
  int importo, {
  DateTime? data,
  String? descrizione,
  String categoria = 'alimentari',
  Ambito ambito = Ambito.personale,
  Pagamento pagamento = Pagamento.carta,
  String? progetto,
  String? rimborsoDi,
  String nota = '',
  int modificata = 1000,
}) => Spesa(
  id: id,
  importo: importo,
  data: data ?? DateTime(2027, 1, 16),
  descrizione: descrizione ?? 'Spesa $id',
  categoria: categoria,
  ambito: ambito,
  pagamento: pagamento,
  progetto: progetto,
  rimborsoDi: rimborsoDi,
  nota: nota,
  modificata: modificata,
);

/// Come viene scritto sul telefono e riletto.
Map<String, dynamic> jsonGiro(Object x) => jsonDecode(jsonEncode(x)) as Map<String, dynamic>;

/// Che cosa succede a una richiesta.
enum Guasto {
  /// Non arriva: niente rete.
  spento,

  /// Arriva e fa il suo effetto, ma la risposta si perde.
  risposta,

  /// Non risponde mai, e non si sa se è arrivata: qui no.
  muto,

  /// Arriva, fa il suo effetto e non risponde mai.
  mutoMaArrivata,

  /// Non risponde in tempo, e arriva lo stesso venti secondi dopo, quando qui la si è già data per persa.
  tardi,

  /// Il server si rompe prima di fare qualcosa.
  rotto,
}

class ServerFinto {
  ServerFinto(this.async) : adesso = async.getClock(inizio).now;

  final FakeAsync async;
  final DateTime Function() adesso;

  final spese = <String, Map<String, dynamic>>{};
  final _create = <String, int>{};
  var _contatore = 0;

  /// Gli id delle spese tolte: non tornano.
  final tolte = <String>{};
  final progetti = <String, Map<String, dynamic>>{};
  final attese = <Map<String, dynamic>>[];
  final token = <String, String>{'chiave-1': email};
  var password = 'giusta';
  var ammessi = {email};

  /// Quello che succede a tutte le richieste a Carta, finché non si toglie.
  Guasto? guasto;

  /// Come [guasto], ma solo per quelle che scrivono: le letture vanno.
  Guasto? guastoScritture;

  /// Quello che succede alle prossime, una per una; null vuol dire che va bene.
  final prossimi = <Guasto?>[];

  /// Le spese che il server non vuole, con la sua frase.
  final rifiuta = <String, String>{};

  /// Quanto ci mette ogni richiesta ad arrivare, e la sua risposta a tornare.
  var viaggio = Duration.zero;

  /// «PUT /spese/a» e il momento, in secondi dall'inizio.
  final richieste = <String>[];
  final momenti = <int>[];

  /// Quante volte una spesa è davvero cambiata sul server.
  var cambiamenti = 0;

  /// Le parti del server che stanno accanto alle loro prove, come gli scontrini (test/scontrini/server_scontrini.dart).
  /// Null: non è affar loro.
  final parti = <http.Response? Function(http.Request richiesta, String dove)>[];

  late final http.Client client = MockClient(_rispondi);

  void mettiSpesa(Spesa s) {
    spese[s.id] = s.toJson();
    _create.putIfAbsent(s.id, () => _contatore++);
  }

  void mettiProgetto(String id, String nome, {String stato = 'in_corso', int? budget}) => progetti[id] = {
    'id': id,
    'nome': nome,
    'stato': stato,
    'budget': budget,
    'inizio': null,
    'fine': null,
    'nota': '',
    'modificato': 1,
  };

  Future<http.Response> _rispondi(http.Request r) async {
    final percorso = r.url.path;
    if (percorso.startsWith('/casa/api/')) {
      if (guasto == Guasto.spento) throw http.ClientException('Failed to fetch');
      return _casa(r, percorso.substring('/casa/api'.length));
    }
    if (!percorso.startsWith('/carta/api/')) return _json({'detail': 'Not Found'}, 404);
    final dove = percorso.substring('/carta/api'.length);
    richieste.add('${r.method} $dove');
    momenti.add(async.elapsed.inSeconds);
    final capita =
        guasto ?? (r.method == 'GET' ? null : guastoScritture) ?? (prossimi.isEmpty ? null : prossimi.removeAt(0));
    if (capita == Guasto.spento) throw http.ClientException('Failed to fetch');
    if (capita == Guasto.muto) return Completer<http.Response>().future;
    if (capita == Guasto.tardi) {
      Timer(const Duration(seconds: 20), () => _carta(r, dove));
      return Completer<http.Response>().future;
    }
    if (viaggio > Duration.zero) await Future<void>.delayed(viaggio);
    if (capita == Guasto.rotto) return http.Response('<html>502 Bad Gateway</html>', 502);
    final risposta = _carta(r, dove);
    if (capita == Guasto.risposta) throw http.ClientException('Connection closed while receiving data');
    if (capita == Guasto.mutoMaArrivata) return Completer<http.Response>().future;
    if (viaggio > Duration.zero) await Future<void>.delayed(viaggio);
    return risposta;
  }

  http.Response _casa(http.Request r, String dove) {
    richieste.add('${r.method} /casa$dove');
    momenti.add(async.elapsed.inSeconds);
    if (dove == '/logout') {
      token.remove(r.headers['authorization']?.substring('Bearer '.length));
      return _json({'ok': true});
    }
    final corpo = jsonDecode(r.body) as Map<String, dynamic>;
    if (corpo['password'] != password) return _json({'detail': 'Email o password non corrette'}, 401);
    final nuovo = 'chiave-${token.length + 1}-${async.elapsed.inMicroseconds}';
    token[nuovo] = (corpo['email'] as String).toLowerCase();
    return _json({'token': nuovo, 'email': token[nuovo], 'name': 'Cristian'});
  }

  http.Response _carta(http.Request r, String dove) {
    final chi = token[r.headers['authorization']?.substring('Bearer '.length)];
    if (chi == null) return _json({'detail': 'Sessione scaduta o chiusa: entra di nuovo'}, 401);
    if (!ammessi.contains(chi)) return _json({'detail': 'Qui non hai un profilo'}, 403);
    if (dove == '/avvio') return _json(_avvio());
    if (dove == '/stato') {
      return _json({
        'versione': '0.1.0',
        'database': {'versione': 1, 'byte': 73728},
        'copia': {
          'attiva': true,
          'dove': 'cloud',
          'ultima': 1800000000,
          'byte': 20480,
          'copie': 9,
          'prova': 1799000000,
          'errore': null,
        },
      });
    }
    if (dove.startsWith('/mese/')) return _json(_mese(AnnoMese.da(dove.substring('/mese/'.length))));
    // i documenti di una spesa li dà la parte dei progetti
    if (dove.startsWith('/spese/') && !dove.endsWith('/documenti')) {
      final id = dove.substring('/spese/'.length);
      if (rifiuta[id] case final frase?) return _json({'detail': frase}, 400);
      if (r.method == 'DELETE') return _togli(id);
      return _salva(id, jsonDecode(r.body) as Map<String, dynamic>);
    }
    for (final parte in parti) {
      if (parte(r, dove) case final risposta?) return risposta;
    }
    return _json({'detail': 'Non trovato'}, 404);
  }

  http.Response _togli(String id) {
    final via = [
      for (final s in spese.values)
        if (s['id'] == id || s['rimborso_di'] == id) s['id'] as String,
    ];
    cambiamenti += via.length;
    via.forEach(spese.remove);
    tolte.addAll([id, ...via]);
    return _json({'ok': true});
  }

  http.Response _salva(String id, Map<String, dynamic> corpo) {
    http.Response no(String frase) => _json({'detail': frase}, 400);
    final gia = spese[id], origine = corpo['rimborso_di'];
    if (corpo['importo'] == 0) return no("L'importo non può essere zero");
    if ((corpo['importo'] as int) < 0 != (origine != null)) return no("Un rimborso è legato alla spesa d'origine");
    if (gia != null && (gia['modificata'] as int) >= (corpo['modificata'] as int)) return _json(gia);
    if (tolte.contains(id)) return no('Questa spesa era già stata tolta');
    if (origine != null && !spese.containsKey(origine)) return no("La spesa da rimborsare non c'è più");
    if (corpo['progetto'] != null && !progetti.containsKey(corpo['progetto'])) return no("Questo progetto non c'è più");
    spese[id] = {
      'id': id,
      'scontrino': gia?['scontrino'],
      ...corpo,
      // un rimborso sta sempre nel progetto della sua spesa
      if (origine != null) 'progetto': spese[origine]!['progetto'],
    };
    for (final s in spese.values) {
      if (s['rimborso_di'] == id) s['progetto'] = corpo['progetto'];
    }
    _create.putIfAbsent(id, () => _contatore++);
    cambiamenti++;
    return _json(spese[id]!);
  }

  Map<String, dynamic> _avvio() {
    Iterable<Map<String, dynamic>> di(String progetto) => spese.values.where((s) => s['progetto'] == progetto);
    return {
      'profilo': {'email': email, 'nome': 'Cristian'},
      'categorie': categorie,
      'progetti': [
        for (final p in progetti.values)
          {
            ...p,
            'speso': di(p['id'] as String).fold(0, (n, s) => n + (s['importo'] as int)),
            'spese': di(p['id'] as String).length,
            'ultima': di(p['id'] as String).fold<String?>(
              null,
              (u, s) => u == null || (s['data'] as String).compareTo(u) > 0 ? s['data'] as String : u,
            ),
          },
      ],
      'abitudini': <Object>[],
    };
  }

  Map<String, dynamic> _mese(AnnoMese m) {
    List<Map<String, dynamic>> del(AnnoMese m) =>
        [
          for (final s in spese.values)
            if ((s['data'] as String).startsWith('$m')) s,
        ]..sort((a, b) {
          final data = (b['data'] as String).compareTo(a['data'] as String);
          return data != 0 ? data : _create[b['id']]! - _create[a['id']]!;
        });
    return {
      'mese': '$m',
      'spese': del(m),
      'prima': [
        for (final s in del(m.prima))
          {'id': s['id'], 'data': s['data'], 'importo': s['importo'], 'ambito': s['ambito']},
      ],
      'attese': attese,
    };
  }

  http.Response _json(Object corpo, [int codice = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(corpo)), codice, headers: {'content-type': 'application/json'});
}

/// Un deposito che si può rallentare o rompere, e che conta le scritture.
class DepositoCapriccioso extends DepositoMemoria {
  var rotto = false;

  /// Le scritture non riescono, le letture sì: lo spazio è finito.
  var pieno = false;
  var lentezza = Duration.zero;
  var protezioni = 0;

  @override
  Future<Map<String, String>> leggi(String prefisso) async {
    if (lentezza > Duration.zero) await Future<void>.delayed(lentezza);
    if (rotto) throw const ErroreDeposito();
    return super.leggi(prefisso);
  }

  @override
  Future<void> cambia(Iterable<String> chiavi, Map<String, String?> Function(Map<String, String> voci) come) async {
    if (lentezza > Duration.zero) await Future<void>.delayed(lentezza);
    if (rotto || pieno) throw const ErroreDeposito();
    return super.cambia(chiavi, come);
  }

  @override
  Future<void> proteggi() async => protezioni++;
}

/// L'app aperta su un telefono, o in una scheda del browser.
class Telefono {
  Telefono(this.server, {DepositoCapriccioso? deposito, bool entrato = true, this.inoltre = const []})
    : deposito = deposito ?? DepositoCapriccioso() {
    if (entrato) {
      this.deposito.voci.putIfAbsent(
        Chiavi.sessione,
        () => jsonEncode(const Sessione(email: email, nome: 'Cristian', token: 'chiave-1')),
      );
    }
    addTearDown(chiudi);
  }

  final ServerFinto server;
  final DepositoCapriccioso deposito;
  final risveglio = StreamController<void>.broadcast();

  /// Quello che serve solo a una parte, e sta accanto alle sue prove.
  final List<Override> inoltre;
  bool _chiuso = false;

  late final c = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(server.client),
      depositoProvider.overrideWithValue(deposito),
      oraProvider.overrideWithValue(server.adesso),
      risveglioProvider.overrideWithValue(risveglio.stream),
      ...inoltre,
    ],
  );

  /// Una schermata che guarda il mese, l'avvio e la coda.
  void guarda([AnnoMese mese = gennaio]) {
    c.listen(vistaMeseProvider(mese), (_, _) {});
    c.listen(avvioProvider, (_, _) {});
    c.listen(codaProvider, (_, _) {});
  }

  CodaNotifier get coda => c.read(codaProvider.notifier);
  List<Operazione> get inCoda => c.read(codaProvider);
  Avvio? get avvio => c.read(avvioProvider).value;
  int? speso(String progetto) => avvio?.progetto(progetto)?.speso;

  /// Quello che è scritto sul telefono, senza guardare quello che l'app ha in memoria.
  List<Operazione> get scritte => [
    for (final MapEntry(:key, :value) in deposito.voci.entries)
      if (key.startsWith(Chiavi(email).coda)) Operazione.daJson(jsonDecode(value) as Map<String, dynamic>),
  ]..sort((a, b) => a.n - b.n);

  /// L'app viene chiusa di colpo: resta solo quello che c'è scritto.
  void chiudi() {
    if (_chiuso) return;
    _chiuso = true;
    c.dispose();
    risveglio.close();
  }
}

/// Un test con il tempo finto.
void prova(String nome, void Function(FakeAsync async, ServerFinto server) corpo) => test(nome, () {
  fakeAsync((async) {
    final server = ServerFinto(async);
    corpo(async, server);
  }, initialTime: inizio);
});

extension Passa on FakeAsync {
  /// Il tempo che serve a quello che è già partito, senza far scattare i tentativi successivi.
  void subito() => elapse(const Duration(milliseconds: 1));

  void secondi(int n) => elapse(Duration(seconds: n));
}

/// Aspetta un Future dentro fakeAsync, e ne dà il risultato o l'errore.
T aspetta<T>(FakeAsync async, Future<T> futuro) {
  T? esito;
  (Object, StackTrace)? errore;
  var fatto = false;
  futuro.then(
    (v) {
      esito = v;
      fatto = true;
    },
    onError: (Object e, StackTrace t) {
      errore = (e, t);
      fatto = true;
    },
  );
  for (var i = 0; !fatto && i < 1000; i++) {
    async.elapse(const Duration(milliseconds: 20));
  }
  if (errore case (final e, final t)) Error.throwWithStackTrace(e, t);
  if (!fatto) fail('non finisce mai');
  return esito as T;
}
