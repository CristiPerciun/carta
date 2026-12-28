// La parte del server finto (test/stato/banco.dart) che somma gli anni, come dice API.md.
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:http/http.dart' as http;

import '../stato/banco.dart';

export '../progetti/server_progetti.dart' show AppVera;
export '../schermate/attrezzi.dart' show assesta, foto, inOgniMisura, indietroDelBrowser, indirizzoDi, schermo, tocca;
export '../stato/banco.dart';

/// I numeri dei disegni, da giugno 2023 al 16 gennaio 2027: ogni categoria di ogni anno è una spesa sola.
const anniDeiDisegni = {
  2023: (0, [2420, 1150, 1960, 1015, 890, 402, 178, 140, 135]),
  2024: (1250, [4395, 2240, 3715, 1690, 1655, 812, 352, 288, 233]),
  2025: (42300, [4610, 5120, 2960, 2034, 1386, 905, 388, 324, 178]),
  2026: (6480, [4902, 3655, 3480, 1815, 1190, 742, 418, 396, 142]),
};
const _categorie = [
  'alimentari', 'casa', 'trasporti', 'bollette', 'fuori', 'persona', 'salute', 'abbonamenti', 'altro', //
];

ServerFinto serverVuoto([FakeAsync? async]) {
  final server = ServerFinto(async ?? FakeAsync());
  server.parti.add((r, dove) => _anni(server, r, dove));
  return server;
}

/// Quelli finiti sono pieni; nel 2027 ci sono tre spese, e nel 2026 due dello stesso periodo.
ServerFinto serverDeiDisegni([FakeAsync? async]) {
  final server = serverVuoto(async)..mettiProgetto('casa', 'Casa nuova', stato: 'finito');
  for (final MapEntry(key: anno, value: (progetti, categorie)) in anniDeiDisegni.entries) {
    if (progetti > 0) {
      server.mettiSpesa(spesa('p$anno', progetti * 100, data: DateTime(anno, 7), categoria: 'casa', progetto: 'casa'));
    }
    for (final (i, n) in categorie.indexed) {
      server.mettiSpesa(
        spesa(
          '${_categorie[i]}$anno',
          n * 100,
          data: DateTime(anno, anno == 2023 ? 6 : 8, i + 1),
          categoria: _categorie[i],
        ),
      );
    }
  }
  return server
    ..mettiSpesa(spesa('prima', 6000, data: DateTime(2026, 1, 16), descrizione: 'Conad'))
    ..mettiSpesa(spesa('dopo', 9900, data: DateTime(2026, 1, 17), descrizione: 'Conad'))
    ..mettiSpesa(spesa('conad', 4250, data: DateTime(2027, 1, 15), descrizione: 'Conad', ambito: Ambito.casa))
    ..mettiSpesa(spesa('lidl', 3200, data: DateTime(2027, 1, 4), descrizione: 'Lidl', ambito: Ambito.casa))
    ..mettiSpesa(spesa('benzina', 5500, data: DateTime(2027, 1, 14), descrizione: 'Benzina', categoria: 'trasporti'));
}

http.Response? _anni(ServerFinto server, http.Request r, String dove) {
  final pezzi = dove.substring(1).split('/');
  return switch ((r.method, pezzi)) {
    ('GET', ['anni']) => _json(_elenco(server)),
    ('GET', ['anni', final anno, final id]) => _json({
      'anno': int.parse(anno),
      'categoria': id,
      'spese': [
        for (final s in server.spese.values)
          if ((s['data'] as String).startsWith(anno) && s['categoria'] == id && s['progetto'] == null) s,
      ]..sort((a, b) => (b['data'] as String).compareTo(a['data'] as String)),
    }),
    _ => null,
  };
}

Map<String, dynamic> _elenco(ServerFinto server) {
  final oggi = server.adesso(), scorso = '${oggi.year - 1}';
  final date = [for (final s in server.spese.values) s['data'] as String]..sort();
  final al = '$scorso${iso(oggi).substring(4)}';
  return {
    'dal': date.firstOrNull,
    'anni': [
      for (final anno in {for (final d in date) d.substring(0, 4)}) _somma(server, anno, (d) => d.startsWith(anno)),
    ],
    'finora': {
      ..._somma(server, scorso, (d) => d.startsWith(scorso) && d.compareTo(al) <= 0),
      'mese': oggi.month,
      'giorno': oggi.day,
    },
  };
}

Map<String, dynamic> _somma(ServerFinto server, String anno, bool Function(String data) vale) {
  final categorie = <String, int>{};
  var progetti = 0;
  for (final s in server.spese.values.where((s) => vale(s['data'] as String))) {
    final n = s['importo'] as int;
    if (s['progetto'] != null) {
      progetti += n;
    } else {
      categorie.update(s['categoria'] as String, (m) => m + n, ifAbsent: () => n);
    }
  }
  return {'anno': int.parse(anno), 'progetti': progetti, 'categorie': categorie};
}

http.Response _json(Object corpo) => http.Response.bytes(utf8.encode(jsonEncode(corpo)), 200);
