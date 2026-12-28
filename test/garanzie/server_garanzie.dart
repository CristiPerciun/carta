// La parte del server finto che tiene le garanzie e i loro documenti, come dice API.md; e l'app vera che gli parla. Le
// scadenze si contano qui, senza passare dall'app: se una delle due sbaglia si vede.
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:http/http.dart' as http;

import '../progetti/server_progetti.dart';
import '../scontrini/server_scontrini.dart';

export '../progetti/server_progetti.dart';

/// Le garanzie dei disegni, il 16 gennaio 2027: sette in corso, dalla prima che finisce, e due finite.
ServerGaranzie serverDelleGaranzie([FakeAsync? async]) {
  final s = ServerGaranzie(ServerFinto(async ?? FakeAsync()));
  s
    ..metti('trapano', 'Trapano avvitatore', '2025-02-10', negozio: 'Tecnomat')
    ..metti('aspirapolvere', 'Aspirapolvere', '2025-09-02', negozio: 'Amazon')
    ..metti('televisore', 'Televisore', '2025-11-28', negozio: 'Euronics')
    ..metti('caldaia', 'Caldaia', '2023-10-20', mesi: 60, altro: {'assistenza': 'assistenza@esempio.it'})
    ..metti(
      'lavastoviglie',
      'Lavastoviglie',
      '2026-12-04',
      negozio: 'Euronics',
      altro: {
        'comprata': '2026-11-28',
        'modello': 'LV-600',
        'matricola': '0324 118 552',
        'assistenza': '800 123 456',
        'spesa': 'spesa-lavastoviglie',
      },
    )
    ..metti('frigorifero', 'Frigorifero', '2026-12-04', negozio: 'Euronics')
    ..metti('forno', 'Forno', '2024-06-14', negozio: 'Euronics', mesi: 60)
    ..metti('stampante', 'Stampante', '2024-09-20')
    ..metti('microonde', 'Microonde', '2024-03-08')
    ..mettiFile('scontrino-trapano', 'prova', 'scontrino Tecnomat.pdf', 'trapano')
    ..mettiFile('libretto-lv', 'libretto', 'libretto LV-600.pdf', 'lavastoviglie')
    ..mettiFile('etichetta-lv', 'etichetta', 'etichetta.jpg', 'lavastoviglie')
    ..mettiFile('libretto-st', 'libretto', 'libretto stampante.pdf', 'stampante')
    ..mettiFile('libretto-mi', 'libretto', 'istruzioni.pdf', 'microonde');
  s.compra('lavastoviglie', 'Euronics', '2026-11-28', [('Lavastoviglie LV-600', 54900)]);
  return s;
}

/// Senza niente, come il primo giorno.
ServerGaranzie senzaGaranzie() => ServerGaranzie(ServerFinto(FakeAsync()));

class ServerGaranzie {
  ServerGaranzie(this.server) : scontrini = ServerScontrini(spese: server.spese, tolte: server.tolte) {
    server.parti
      ..add(_rispondi)
      ..add(scontrini.rispondi);
  }

  final ServerFinto server;
  final ServerScontrini scontrini;

  /// I campi mandati, per id.
  final garanzie = <String, Json>{};

  /// id → `{id, genere, nome, tipo, byte, garanzia}`
  final file = <String, Json>{};

  /// Le frasi con cui si rifiuta un documento, per genere.
  final rifiuta = <String, String>{};

  /// I generi dei documenti che non arrivano: il server si rompe.
  final rotti = <String>{};

  /// Il corpo dell'ultima garanzia mandata.
  Json? ultima;

  void metti(
    String id,
    String nome,
    String consegnata, {
    String negozio = '',
    int? mesi = 24,
    String? fine,
    Json altro = const {},
  }) => garanzie[id] = {
    'nome': nome,
    'negozio': negozio,
    'comprata': null,
    'consegnata': consegnata,
    'mesi': fine == null ? mesi : null,
    'fine': fine,
    'riparata': null,
    'assistenza': '',
    'libretto': '',
    'modello': '',
    'matricola': '',
    'nota': '',
    'spesa': null,
    'modificata': 1000,
    ...altro,
  };

  void mettiFile(String id, String genere, String nome, String garanzia, {int byte = 1258291}) => file[id] = {
    'id': id,
    'genere': genere,
    'nome': nome,
    'tipo': nome.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg',
    'byte': byte,
    'garanzia': garanzia,
  };

  /// Uno scontrino confermato, con la sua spesa «spesa-[id]».
  Json compra(
    String id,
    String negozio,
    String data,
    List<(String, int)> articoli, {
    String categoria = 'casa',
    int? giorniReso,
    Json altro = const {},
  }) {
    final totale = articoli.fold(0, (n, a) => n + a.$2),
        entro = giorniReso == null ? null : piuGiorni(daIso(data), giorniReso);
    final suaSpesa = {
      'id': 'spesa-$id',
      'importo': totale,
      'data': data,
      'descrizione': negozio,
      'categoria': categoria,
      'ambito': 'casa',
      'pagamento': 'carta',
      'progetto': null,
      'scontrino': id,
      'rimborso_di': null,
      'detrazione': false,
      'nota': '',
      'modificata': 1000,
    };
    server.spese['spesa-$id'] = suaSpesa;
    return scontrini.scontrini[id] = scontrino(id, {
      'stato': 'confermato',
      'lettura': 'ai',
      'nome': negozio,
      'data': data,
      'totale': totale,
      'pagamento': 'carta',
      'categoria': categoria,
      'ambito': 'casa',
      'giorni_reso': giorniReso,
      'reso_entro': entro == null ? null : iso(entro),
      'legge': iso(_mesiDopo(daIso(data), 24)),
      'articoli': [
        for (final (i, a) in articoli.indexed) {...articolo(i + 1, a.$1, a.$2), 'spesa': 'spesa-$id'},
      ],
      'spese': [suaSpesa],
      ...altro,
    });
  }

  http.Response? _rispondi(http.Request r, String dove) {
    final pezzi = dove.substring(1).split('/'), q = r.url.queryParameters;
    return switch ((r.method, pezzi)) {
      ('GET', ['garanzie']) => _json({'garanzie': elenco()}),
      ('PUT', ['garanzie', final id]) => _salva(id, jsonDecode(r.body) as Json),
      ('DELETE', ['garanzie', final id]) => _togli(id),
      ('PUT', ['file', final id]) when q['garanzia'] != null => _mandato(id, r),
      ('DELETE', ['file', final id]) when file.containsKey(id) => _tolto(file.remove(id)),
      ('GET', ['file', final id]) when file.containsKey(id) => http.Response.bytes(
        utf8.encode('contenuto di $id'),
        200,
        headers: {'content-type': file[id]!['tipo'] as String},
      ),
      ('GET', ['cerca']) => _json({'risultati': <Object>[], 'altri': 0, 'garanzie': _cerca(q['q']!)}),
      _ => null,
    };
  }

  /// Come lo dà il servizio: prima quelle che finiscono prima, in fondo le finite dall'ultima.
  List<Json> elenco() {
    final oggi = iso(server.adesso()), tutte = [for (final e in garanzie.entries) _una(e.key, e.value)];
    int fine(Json a, Json b) => (a['fino_al'] as String).compareTo(b['fino_al'] as String);
    int prima(Json a, Json b) => fine(a, b) != 0 ? fine(a, b) : (a['nome'] as String).compareTo(b['nome'] as String);
    bool finita(Json g) => (g['fino_al'] as String).compareTo(oggi) < 0;
    return [
      ...tutte.where((g) => !finita(g)).toList()..sort(prima),
      ...tutte.where(finita).toList()..sort((a, b) => fine(b, a)),
    ];
  }

  Json _una(String id, Json g) {
    final da = daIso(g['consegnata'] as String), due = _mesiDopo(da, 24);
    final tutto = g['fine'] != null ? daIso(g['fine'] as String) : _mesiDopo(da, g['mesi'] as int);
    var legge = tutto.isBefore(due) ? tutto : due;
    final allunga = ((g['comprata'] ?? g['consegnata']) as String).compareTo('2026-07-31') >= 0;
    final riparata = g['riparata'] as String?;
    if (allunga && riparata != null && !daIso(riparata).isAfter(legge)) legge = _mesiDopo(legge, 12);
    final sua = server.spese[g['spesa']];
    return {
      'id': id,
      ...g,
      'legge': iso(legge),
      'fino_al': iso(legge.isAfter(tutto) ? legge : tutto),
      'allungabile': allunga && riparata == null && iso(server.adesso()).compareTo(iso(legge)) <= 0,
      'importo': sua?['importo'],
      'scontrino': sua?['scontrino'],
      'data_spesa': sua?['data'],
      'documenti': [
        for (final f in file.values)
          if (f['garanzia'] == id) {...f}..remove('garanzia'),
      ],
    };
  }

  http.Response _salva(String id, Json corpo) {
    ultima = corpo;
    final gia = garanzie[id];
    if ((corpo['mesi'] == null) == (corpo['fine'] == null)) {
      return _no('Scegli quanto dura, oppure il giorno in cui finisce');
    }
    if (corpo['spesa'] != null && !server.spese.containsKey(corpo['spesa'])) {
      return _no("La spesa di questa garanzia non c'è più");
    }
    if (gia == null || (gia['modificata'] as int) < (corpo['modificata'] as int)) {
      final libretto = corpo['libretto'] as String;
      garanzie[id] = {
        ...corpo,
        'libretto': libretto.isEmpty || libretto.startsWith('http') ? libretto : 'https://$libretto',
      };
    }
    return _json(_una(id, garanzie[id]!));
  }

  http.Response _togli(String id) {
    garanzie.remove(id);
    file.removeWhere((_, f) => f['garanzia'] == id);
    return _json({'ok': true});
  }

  http.Response _mandato(String id, http.Request r) {
    final q = r.url.queryParameters, genere = q['genere']!;
    if (rotti.contains(genere)) return http.Response('<html>502 Bad Gateway</html>', 502);
    if (rifiuta[genere] case final frase?) return _no(frase);
    if (!garanzie.containsKey(q['garanzia'])) return _no("La garanzia di questo documento non c'è più");
    mettiFile(id, genere, q['nome']!, q['garanzia']!, byte: r.bodyBytes.length);
    return _json({...file[id]!}..remove('garanzia'));
  }

  List<String> _cerca(String q) => [
    for (final e in garanzie.entries)
      if ('${e.value['nome']} ${e.value['modello']} ${e.value['matricola']}'.toLowerCase().contains(q.toLowerCase()))
        e.key,
  ];

  /// Il 31 di un mese corto è il suo ultimo giorno.
  static DateTime _mesiDopo(DateTime d, int mesi) {
    final primo = DateTime(d.year, d.month + mesi), ultimo = DateTime(primo.year, primo.month + 1, 0).day;
    return DateTime(primo.year, primo.month, d.day > ultimo ? ultimo : d.day);
  }

  http.Response _tolto(Object? _) => _json({'ok': true});
  http.Response _no(String frase) => _json({'detail': frase}, 400);
  http.Response _json(Object corpo, [int codice = 200]) => http.Response.bytes(utf8.encode(jsonEncode(corpo)), codice);
}
