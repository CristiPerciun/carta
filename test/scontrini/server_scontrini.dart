// La parte degli scontrini di un server finto, come la descrive API.md. Da sola serve alle prove delle pagine; agganciata a
// ServerFinto (test/stato/banco.dart) anche a quelle della coda, con le sue risposte perse e i suoi guasti.
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Json = Map<String, dynamic>;

class ServerScontrini {
  ServerScontrini({Map<String, Json>? spese, this.tolte}) : spese = spese ?? {};

  /// Le spese, in comune con il resto del server.
  final Map<String, Json> spese;
  final Set<String>? tolte;
  final scontrini = <String, Json>{};

  /// I pezzi arrivati, per scontrino e per numero.
  final pezzi = <String, Map<int, Uint8List>>{};
  final file = <String, (Uint8List, String)>{};

  /// Quante volte ogni pezzo è arrivato: «a/1».
  final arrivi = <String, int>{};

  /// Che cosa si legge in uno scontrino quando ci sono tutti i pezzi. Null: la lettura resta in attesa.
  Json? Function(String id)? legge;

  /// Quelli che il server non vuole, con la sua frase.
  final rifiuta = <String, String>{};

  /// I progetti che ci sono, o null se non importa.
  Set<String>? progetti;

  /// «PUT /scontrini/a/conferma», e il corpo delle richieste in JSON.
  final richieste = <String>[];
  final corpi = <Json>[];

  /// Se uno scontrino con questi dati è già registrato, chiesto prima di confermare.
  Json Function(Json documento)? doppione = (_) => mai;
  static const mai = {'chiave': 'doppione', 'esito': 'bene', 'frase': 'Mai registrato prima', 'altro': null};

  /// Che cosa trova «Cerca», e le cifre che si leggono nella foto di un codice a barre. Null: non si legge.
  Json Function(String q)? cerca;
  String? codice;

  /// Le garanzie tenute. Null: non risponde.
  List<Json>? garanzie;

  /// Se c'è, ogni richiesta fallisce così: 400 con la frase, 500, o niente (0).
  (int, String)? guasto;

  /// Un client che parla solo con questo server.
  late final client = MockClient((r) async {
    if (guasto?.$1 == 0) throw http.ClientException('Failed to fetch');
    if (guasto case (final codice, final frase)) return _json({'detail': frase}, codice);
    return rispondi(r, r.url.path.replaceFirst('/carta/api', '')) ?? _json({'detail': 'Non trovato'}, 404);
  });

  http.Response? rispondi(http.Request r, String dove) {
    final p = dove.split('/').skip(1).toList();
    if (p.first == 'file' && r.method == 'GET') {
      final f = file[p[1]];
      return f == null
          ? _json({'detail': 'Non trovato'}, 404)
          : http.Response.bytes(f.$1, 200, headers: {'content-type': f.$2});
    }
    if (p.first == 'spese' && r.method == 'DELETE' && tolte == null) {
      richieste.add('${r.method} $dove');
      _togliSpesa(p[1]);
      return _json({'ok': true});
    }
    if (p.first == 'cerca') {
      richieste.add('${r.method} $dove${r.url.hasQuery ? '?${r.url.query}' : ''}');
      if (r.method == 'GET') {
        const niente = {'risultati': <Json>[], 'altri': 0, 'garanzie': <Json>[], 'da_controllare': <Json>[]};
        return _json({...niente, ...?cerca?.call(r.url.queryParameters['q'] ?? '')});
      }
      return codice == null
          ? _no('Il codice a barre non si legge: fotografalo da vicino e a fuoco, o scrivi i numeri')
          : _json({'codice': codice!});
    }
    if (dove == '/garanzie' && garanzie != null) return _json({'garanzie': garanzie!});
    if (p.first != 'scontrini') return null;
    richieste.add('${r.method} $dove');
    final id = p[1];
    if (r.method == 'PUT' && p.length == 4 && p[2] == 'pezzi') return _pezzo(id, int.parse(p[3]), r.bodyBytes);
    final corpo = r.bodyBytes.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(r.bodyBytes)) as Json;
    if (corpo.isNotEmpty) corpi.add(corpo);
    if (rifiuta[id] case final frase?) return _no(frase);
    final s = scontrini[id];
    return switch ((r.method, p.length > 2 ? p[2] : null)) {
      ('PUT', null) => _crea(id, corpo),
      ('DELETE', null) => _scarta(id),
      _ when s == null => _json({'detail': "Questo scontrino non c'è"}, 404),
      ('GET', null) => _json(s),
      ('PUT', 'conferma') => _conferma(id, corpo),
      ('POST', 'doppione') => switch (doppione) {
        null => _json({'detail': 'Non trovato'}, 404), // un server di prima
        final dice => _json({'controllo': dice(corpo)}),
      },
      ('POST', 'leggi') => _leggi(id),
      ('PUT', 'reso') when p.length > 3 => _resoDiUnaSpesa(id, p[3], corpo),
      ('PUT', 'reso') => _json(s..['reso_chiuso'] = corpo['chiuso']),
      ('PUT', 'rimborsi') => _rimborsa(id, p[3], corpo),
      _ => null,
    };
  }

  http.Response _crea(String id, Json corpo) {
    if (scontrini[id] case final gia?) return _json(gia);
    // Un progetto eliminato mentre la foto era in viaggio non la ferma: se ne sceglie un altro controllando
    final progetto = corpo['progetto'] as String?, cE = progetto != null && (progetti?.contains(progetto) ?? true);
    pezzi[id] = {};
    return _json(
      scontrini[id] = scontrino(id, {
        'stato': 'da_leggere',
        'lettura': 'attesa',
        'progetto': cE ? progetto : null,
        'modificato': corpo['modificato'],
        'attesi': corpo['pezzi'],
        'originale': ?corpo['originale'],
      }),
    );
  }

  http.Response _pezzo(String id, int n, Uint8List byte) {
    final s = scontrini[id];
    if (rifiuta['$id/$n'] ?? rifiuta[id] case final frase?) return _no(frase);
    if (s == null) return _no("Questo scontrino non c'è");
    if (byte.isEmpty) return _no('Il file è vuoto');
    final suoi = pezzi[id]!, attesi = s['attesi'] as int;
    if (n < 1 || n > attesi) return _no('Questo pezzo non è previsto');
    arrivi.update('$id/$n', (volte) => volte + 1, ifAbsent: () => 1);
    if (!suoi.containsKey(n)) {
      suoi[n] = byte;
      final tipo = byte.length > 4 && ascii.decode(byte.sublist(0, 4), allowInvalid: true) == '%PDF'
          ? 'application/pdf'
          : 'image/jpeg';
      file['$id-$n'] = (byte, tipo);
      s['foto'] = [
        for (final n in suoi.keys.toList()..sort()) {'id': '$id-$n', 'tipo': file['$id-$n']!.$2},
      ];
      if (suoi.length == attesi) _leggi(id);
    }
    return _json({'arrivati': suoi.keys.toList()..sort(), 'pezzi': attesi});
  }

  http.Response _leggi(String id) {
    final s = scontrini[id]!, letto = legge?.call(id);
    if (letto != null) s.addAll({'stato': 'letto', 'lettura': 'ai', ...letto});
    return _json(s);
  }

  http.Response _scarta(String id) {
    // Anche uno mai arrivato si ricorda: la sua richiesta può essere solo in ritardo, e non deve farlo nascere
    final s = scontrini[id] ??= scontrino(id);
    for (final spesa in s['spese'] as List<dynamic>) {
      _togliSpesa((spesa as Json)['id'] as String);
    }
    s.addAll({'stato': 'scartato', 'spese': <Json>[]});
    return _json({'ok': true});
  }

  void _togliSpesa(String id) {
    final via = {
      for (final s in spese.values)
        if (s['id'] == id || s['rimborso_di'] == id) s['id'] as String,
    };
    via.forEach(spese.remove);
    tolte?.addAll(via);
    for (final s in scontrini.values) {
      final reso = {
        for (final r in (s['resi_segnati'] as Json? ?? const {}).entries)
          if (via.contains(r.key)) r.key: r.value as Map<int, int>,
      };
      for (final MapEntry(:key, value: righe) in reso.entries) {
        for (final a in _articoli(s)) {
          a['resi'] = (a['resi'] as int) - (righe[a['riga']] ?? 0);
        }
        (s['resi_segnati'] as Json).remove(key);
      }
      s['spese'] = [
        for (final x in s['spese'] as List<dynamic>)
          if (!via.contains((x as Json)['id'])) x,
      ];
      _raccontaResi(s);
    }
    // Il foglio del reso torna ad aspettare
    for (final foglio in scontrini.values) {
      if (via.contains(foglio['rimborso'])) {
        foglio
          ..addAll({'stato': 'illeggibile', 'reso': foglio['reso_prima']})
          ..remove('rimborso');
      }
    }
  }

  /// Ogni reso con i suoi articoli e la sua foto: di uno scontrino diviso i rimborsi sono due, e il reso è uno.
  void _raccontaResi(Json s) {
    final resi = <String, Json>{};
    for (final x in s['spese'] as List<dynamic>) {
      final rimborso = x as Json;
      if (rimborso['rimborso_di'] == null) continue;
      final id = rimborso['id'] as String, di = id.replaceFirst(RegExp(r'-2$'), '');
      final reso = resi.putIfAbsent(
        di,
        () => {
          'data': rimborso['data'],
          'importo': 0,
          'spese': <String>[],
          'righe': <Json>[],
          'foto': [
            for (final f in scontrini.values)
              if (f['rimborso'] == di)
                for (final x in f['foto'] as List<dynamic>) (x as Json)['id'],
          ],
        },
      );
      reso['importo'] = (reso['importo'] as int) - (rimborso['importo'] as int);
      (reso['spese'] as List<String>).add(id);
      (reso['righe'] as List<Json>).addAll([
        for (final r in ((s['resi_segnati'] as Json? ?? const {})[id] as Map<int, int>? ?? const <int, int>{}).entries)
          {'riga': r.key, 'quantita': r.value},
      ]);
    }
    s['resi'] = resi.values.toList();
  }

  http.Response _resoDiUnaSpesa(String id, String rimborso, Json corpo) {
    final foglio = scontrini[id]!, origine = spese[corpo['spesa']];
    if (origine == null) return _no("La spesa da rimborsare non c'è più");
    spese[rimborso] = {...origine, 'id': rimborso, 'importo': -(corpo['importo'] as int), 'rimborso_di': origine['id']};
    _segna(foglio, rimborso, null);
    return _json({
      'spese': [spese[rimborso], origine],
    });
  }

  void _segna(Json foglio, String rimborso, String? dove) => foglio.addAll({
    'stato': 'scartato',
    'rimborso': rimborso,
    'reso_prima': foglio['reso'],
    'reso': {'segnato': dove, 'acquisti': <Json>[]},
  });

  static List<Json> _articoli(Json s) => [for (final a in s['articoli'] as List<dynamic>) a as Json];

  http.Response _conferma(String id, Json corpo) {
    final s = scontrini[id]!;
    if (s['stato'] == 'scartato') return _no('Questo scontrino è stato scartato');
    for (final (campo, frase) in const [('nome', 'il negozio'), ('data', 'la data'), ('totale', 'il totale')]) {
      if (corpo[campo] == null) return _no('Manca $frase');
    }
    for (final altro in scontrini.values) {
      final uguale = ['matricola', 'data', 'numero'].every((k) => altro[k] != null && altro[k] == corpo[k]);
      if (altro['id'] != id && altro['stato'] == 'confermato' && uguale) {
        return _no('Questo scontrino è già registrato, ${altro['data']}');
      }
    }
    final parti = [for (final p in corpo['parti'] as List<dynamic>) p as Json];
    // Una può essere stata scritta a mano prima di fotografare lo scontrino: diventa la sua, e si tiene il suo nome
    final scritte = [for (final p in parti) spese[p['spesa']]];
    if (scritte.any((x) => x != null && x['scontrino'] != id && (x['scontrino'] != null || x['rimborso_di'] != null))) {
      return _no('Questa spesa ha già il suo scontrino, o è un rimborso');
    }
    final articoli = [for (final a in corpo['articoli'] as List<dynamic>) a as Json];
    final resi = {for (final a in _articoli(s)) a['riga']: a['resi'] as int};
    if (resi.entries.any((r) => r.value > 0 && !articoli.any((a) => a['riga'] == r.key))) {
      return _no('Un articolo già reso non si può togliere');
    }
    final importi = [
      for (var i = 0; i < parti.length; i++)
        articoli.where((a) => a['parte'] == i).fold(0, (n, a) => n + (a['importo'] as int)),
    ];
    if (parti.length > 1 && [0, 1].any((i) => !articoli.any((a) => a['parte'] == i))) {
      return _no('Una delle due parti è senza articoli');
    }
    final grande = importi.length > 1 && importi[1] > importi[0] ? 1 : 0;
    importi[grande] += (corpo['totale'] as int) - importi.fold(0, (n, i) => n + i);

    final prima = [
      for (final x in s['spese'] as List<dynamic>)
        if ((x as Json)['rimborso_di'] == null) x,
    ];
    for (final x in prima.skip(parti.length)) {
      _togliSpesa(x['id'] as String);
    }
    final nuove = <Json>[
      for (final (i, p) in parti.indexed)
        {
          'id': i < prima.length ? prima[i]['id'] : p['spesa'],
          'importo': importi[i],
          'data': corpo['data'],
          'descrizione': scritte[i]?['descrizione'] ?? corpo['nome'],
          'categoria': corpo['categoria'],
          'ambito': corpo['ambito'],
          'pagamento': corpo['pagamento'],
          'progetto': p['progetto'],
          'scontrino': id,
          'rimborso_di': null,
          'detrazione': corpo['detrazione'],
          'nota': corpo['nota'],
          'modificata': corpo['modificato'],
        },
    ];
    for (final x in nuove) {
      spese[x['id'] as String] = x;
    }
    // Chi lo aspettava per segnare il suo reso adesso può farlo
    for (final foglio in scontrini.values) {
      for (final a in (foglio['reso'] as Json?)?['acquisti'] as List<dynamic>? ?? const []) {
        if ((a as Json)['id'] == id) a['stato'] = 'confermato';
      }
    }
    final giorni = corpo['giorni_reso'] as int?, data = DateTime.parse(corpo['data'] as String);
    s
      ..addAll({
        for (final MapEntry(:key, :value) in corpo.entries)
          if (key != 'parti') key: value,
      })
      ..addAll({
        'stato': 'confermato',
        'reso_entro': giorni == null
            ? null
            : DateTime(data.year, data.month, data.day + giorni).toIso8601String().substring(0, 10),
        'articoli': <Json>[
          for (final a in articoli)
            {...a, 'spesa': nuove[a['parte'] as int]['id'], 'resi': resi[a['riga']] ?? 0, 'dubbio': null},
        ],
        'controlli': <Json>[],
        'spese': [
          ...nuove,
          for (final x in s['spese'] as List<dynamic>)
            if ((x as Json)['rimborso_di'] != null) x,
        ],
      });
    return _json({'scontrino': s, 'spese': s['spese']});
  }

  http.Response _rimborsa(String id, String rimborso, Json corpo) {
    final s = scontrini[id]!, articoli = _articoli(s);
    final righe = {for (final r in corpo['righe'] as List<dynamic>) (r as Json)['riga'] as int: r['quantita'] as int};
    for (final MapEntry(key: riga, value: quanti) in righe.entries) {
      final a = articoli.firstWhere((a) => a['riga'] == riga);
      if ((a['resi'] as int) + quanti > (a['quantita'] as int)) {
        return _no('Ne stai rendendo più di quanti ne hai comprati');
      }
    }
    if (spese.containsKey(rimborso)) return _json({'scontrino': s, 'spese': s['spese']});
    if ((corpo['data'] as String).compareTo(s['data'] as String) < 0) {
      return _no("Il reso non può essere prima dell'acquisto");
    }
    final piene = [
      for (final x in s['spese'] as List<dynamic>)
        if ((x as Json)['rimborso_di'] == null) x,
    ];
    final di = {
      for (final x in piene)
        x['id'] as String: [
          for (final a in articoli)
            if (righe.containsKey(a['riga']) && a['spesa'] == x['id']) a,
        ],
    }..removeWhere((_, suoi) => suoi.isEmpty);
    final spesePrese = di.isEmpty ? [piene.first['id'] as String] : di.keys.toList();
    var resta = corpo['importo'] as int;
    for (final (i, spesa) in spesePrese.indexed) {
      final suo = i == spesePrese.length - 1
          ? resta
          : di[spesa]!.fold(
              0,
              (n, a) => n + ((a['importo'] as int) * righe[a['riga']]! / (a['quantita'] as int)).round(),
            );
      resta -= suo;
      final origine = spese[spesa] ?? piene.firstWhere((x) => x['id'] == spesa);
      final nuova = {
        ...origine,
        'id': i == 0 ? rimborso : '$rimborso-2',
        'importo': -suo,
        'data': corpo['data'],
        'rimborso_di': spesa,
        'scontrino': id,
        'modificata': corpo['modificata'],
      };
      spese[nuova['id'] as String] = nuova;
      (s['spese'] as List<dynamic>).add(nuova);
      (s.putIfAbsent('resi_segnati', () => <String, dynamic>{}) as Json)[nuova['id'] as String] = {
        for (final a in di[spesa] ?? const <Json>[]) a['riga'] as int: righe[a['riga']]!,
      };
    }
    for (final a in articoli) {
      a['resi'] = (a['resi'] as int) + (righe[a['riga']] ?? 0);
    }
    if (scontrini[corpo['da']] case final foglio?) _segna(foglio, rimborso, id);
    _raccontaResi(s);
    return _json({'scontrino': s, 'spese': s['spese']});
  }

  static http.Response _no(String frase) => _json({'detail': frase}, 400);

  static http.Response _json(Object corpo, [int codice = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(corpo, toEncodable: _chiaviTesto)), codice);

  /// Solo per i conti di questo server, che non escono: le mappe con le righe come chiavi.
  static Object _chiaviTesto(Object? x) => {for (final e in (x! as Map<Object?, Object?>).entries) '${e.key}': e.value};
}

/// Uno scontrino vuoto, con sopra [campi].
Json scontrino(String id, [Json campi = const {}]) => {
  'id': id,
  'stato': 'letto',
  'lettura': 'ai',
  'errore': null,
  'modificato': 1800000000000,
  for (final k in const [
    'nome',
    'indirizzo',
    'partita_iva',
    'matricola',
    'data',
    'ora',
    'numero',
    'totale',
    'pagamento',
    'codice_fiscale', //
    'codice_lotteria', 'transazione', 'progetto', 'categoria', 'ambito', 'giorni_reso', 'reso_entro',
  ])
    k: null,
  'detrazione': false,
  'nota': '',
  'reso_chiuso': false,
  'iva': <Json>[],
  'articoli': <Json>[],
  'foto': <Json>[],
  'controlli': <Json>[],
  'resi': <Json>[],
  'spese': <Json>[],
  ...campi,
};

Json articolo(
  int riga,
  String descrizione,
  int importo, {
  int quantita = 1000,
  int? prezzo,
  String? dubbio,
  String? codice,
  int resi = 0,
}) => {
  'riga': riga,
  'descrizione': descrizione,
  'quantita': quantita,
  'prezzo': prezzo ?? (importo * 1000 / quantita).round(),
  'sconto': 0,
  'importo': importo,
  'iva': '22',
  'codice': codice,
  'spesa': null,
  'resi': resi,
  'dubbio': dubbio,
};

/// Lo scontrino dei disegni, appena letto: del silicone si è capito un pezzo invece di due.
Json tecnomat([String id = 'tecnomat', Json campi = const {}]) => scontrino(id, {
  'nome': 'Tecnomat',
  'indirizzo': 'Via dei Mestieri 12, 40100 Bologna',
  'partita_iva': '01234567897',
  'matricola': '99ABC012345',
  'data': '2027-01-16',
  'ora': '11:42',
  'numero': '0412-0087',
  'totale': 8430,
  'pagamento': 'carta',
  'iva': [
    {'aliquota': '22', 'imponibile': 6910, 'imposta': 1520},
  ],
  'progetto': 'bagno',
  'categoria': 'casa',
  'ambito': 'casa',
  'giorni_reso': 30,
  'reso_entro': '2027-02-15',
  'articoli': [
    articolo(1, 'Colla piastrelle C2, 25 kg', 2980, quantita: 2000),
    articolo(2, 'Profilo acciaio 2,7 m', 2200),
    articolo(3, 'Fugante grigio, 5 kg', 1150),
    articolo(4, 'Secchio 12 l', 490),
    articolo(5, 'Crocette 2 mm', 320),
    articolo(6, 'Silicone sanitario', 645, dubbio: 'Quantità poco leggibile, è giusta?'),
  ],
  'foto': [
    {'id': '$id-1', 'tipo': 'image/jpeg'},
  ],
  'controlli': [
    {'chiave': 'somma', 'esito': 'male', 'frase': 'Mancano € 6,45 negli articoli', 'altro': null},
    {'chiave': 'codice', 'esito': 'bene', 'frase': 'Totale, data e numero uguali al codice 2D', 'altro': null},
    {'chiave': 'doppione', 'esito': 'bene', 'frase': 'Mai registrato prima', 'altro': null},
    {'chiave': 'partita_iva', 'esito': 'bene', 'frase': 'La partita IVA è valida', 'altro': null},
    {'chiave': 'data', 'esito': 'bene', 'frase': 'La data è plausibile', 'altro': null},
  ],
  ...campi,
});
