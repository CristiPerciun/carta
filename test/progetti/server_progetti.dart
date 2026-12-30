// La parte del server finto (test/stato/banco.dart) che tiene progetti, documenti, ricerca e zip, come dice API.md; e l'app
// vera che gli parla. Così una prova passa da tutto: la coda, i dati ricordati sul telefono, le pagine.
import 'dart:convert';
import 'dart:typed_data';

import 'package:carta/app.dart';
import 'package:carta/comune/condividi.dart';
import 'package:carta/comune/euro.dart';
import 'package:carta/comune/eventi.dart';
import 'package:carta/comune/file.dart';
import 'package:carta/comune/fuori.dart';
import 'package:carta/spese/dizionario.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../schermate/attrezzi.dart' show assesta;
import '../stato/banco.dart';

export '../schermate/attrezzi.dart' show assesta, foto, inOgniMisura, indirizzoDi, schermo, sulComputer, tocca;
export '../stato/banco.dart';

/// Senza progetti né spese, come il primo giorno.
ServerProgetti serverVuoto() => ServerProgetti(ServerFinto(FakeAsync()));

/// I progetti dei disegni, con le loro spese: nel 2026 7.282,70, nel 2027 669,00.
ServerProgetti serverDeiDisegni([FakeAsync? async]) {
  final s = ServerProgetti(ServerFinto(async ?? FakeAsync()));
  s.server
    ..mettiProgetto('cucina', 'Cucina', stato: 'finito', budget: 600000)
    ..mettiProgetto('terrazzo', 'Terrazzo', stato: 'da_fare', budget: 80000)
    ..mettiProgetto('garage', 'Garage', budget: 200000)
    ..mettiProgetto('bagno', 'Bagno', budget: 450000);
  s.server.progetti['cucina']!['fine'] = '2026-10-31';
  void mette(
    String id,
    String nome,
    int importo,
    DateTime data,
    String progetto, {
    Pagamento pagamento = Pagamento.carta,
    String? rimborsoDi,
    bool detrazione = false,
  }) => s.server.mettiSpesa(
    spesa(
      id,
      importo,
      data: data,
      descrizione: nome,
      categoria: 'casa',
      ambito: Ambito.casa,
      pagamento: pagamento,
      progetto: progetto,
      rimborsoDi: rimborsoDi,
    ).con(detrazione: detrazione),
  );
  mette('mobili', 'Mobili della cucina', 420000, DateTime(2026, 8, 9), 'cucina', pagamento: Pagamento.bonifico);
  mette('forno', 'Forno e piano cottura', 164050, DateTime(2026, 8, 29), 'cucina');
  mette('elettricista', 'Elettricista', 40000, DateTime(2026, 9, 8), 'cucina', pagamento: Pagamento.bonifico);
  mette('luci', 'Luci LED', 12960, DateTime(2026, 11, 2), 'garage');
  mette('scaffali', 'Scaffali', 18900, DateTime(2026, 12, 10), 'garage');
  mette('piastrelle', 'Piastrelle', 61240, DateTime(2026, 12, 23), 'bagno');
  mette('rubinetteria', 'Rubinetteria', 14800, DateTime(2026, 12, 28), 'bagno');
  mette('raccordi', 'Reso raccordi', -3680, DateTime(2026, 12, 29), 'bagno', rimborsoDi: 'rubinetteria');
  mette(
    'idraulico',
    'Idraulico',
    48000,
    DateTime(2027, 1, 7),
    'bagno',
    pagamento: Pagamento.bonifico,
    detrazione: true,
  );
  mette('lavabo', 'Mobile lavabo', 18900, DateTime(2027, 1, 13), 'bagno', detrazione: true);
  s.server.spese['piastrelle']!['scontrino'] = 'sc-piastrelle';
  s.resi.add({
    'progetto': 'bagno',
    'scontrino': 'sc-piastrelle',
    'titolo': 'Piastrelle',
    'negozio': 'Tecnomat',
    'entro': '2027-01-22',
  });
  s
    ..mettiFile('f1', 'fattura', 'fattura 12.pdf', 'idraulico')
    ..mettiFile('f2', 'bonifico', 'bonifico 7 gennaio.pdf', 'idraulico')
    ..mettiFile('f3', 'fattura', 'mobile.pdf', 'lavabo');
  return s;
}

class ServerProgetti {
  ServerProgetti(this.server) {
    server.parti.add(_rispondi);
  }

  final ServerFinto server;

  /// `{progetto, scontrino, titolo, negozio, entro}`
  final resi = <Map<String, dynamic>>[];

  /// id → `{id, genere, nome, tipo, byte, spesa}`
  final file = <String, Map<String, dynamic>>{};

  /// Gli articoli degli scontrini, per la ricerca: come nella risposta.
  final articoli = <Map<String, dynamic>>[];

  /// Le domande fatte alla ricerca, e quante volte si è chiesto solo di prepararsi.
  final domande = <String>[];
  int preparata = 0;

  /// Gli scontrini da controllare che la ricerca trova, se la domanda è nel titolo; e le parole che corregge.
  final daControllare = <Map<String, dynamic>>[];
  final correzioni = <String, String>{};

  void mettiFile(String id, String genere, String nome, String spesa) =>
      file[id] = {'id': id, 'genere': genere, 'nome': nome, 'tipo': 'application/pdf', 'byte': 81234, 'spesa': spesa};

  Iterable<Map<String, dynamic>> _di(String progetto) => server.spese.values.where((s) => s['progetto'] == progetto);

  Map<String, dynamic> _progetto(String id) {
    final sue = _di(id).toList();
    return {
      ...server.progetti[id]!,
      'speso': sue.fold(0, (n, s) => n + (s['importo'] as int)),
      'spese': sue.length,
      'ultima': sue.isEmpty ? null : sue.map((s) => s['data'] as String).reduce((a, b) => a.compareTo(b) > 0 ? a : b),
    };
  }

  http.Response? _rispondi(http.Request r, String dove) {
    final pezzi = dove.substring(1).split('/');
    return switch ((r.method, pezzi)) {
      ('GET', ['progetti']) => _json({'progetti': server.progetti.keys.map(_progetto).toList(), 'anni': _anni()}),
      ('GET', ['progetti', final id, 'documenti.zip']) => _zip('documenti di $id'),
      ('GET', ['esporta.zip']) => _zip('tutto'),
      ('GET', ['cerca']) => _json(_cerca(r.url.queryParameters['q']!)),
      ('PUT', ['progetti', final id]) => _salva(id, jsonDecode(r.body) as Map<String, dynamic>),
      (_, ['progetti', final id]) when !server.progetti.containsKey(id) => _no("Questo progetto non c'è più"),
      ('GET', ['progetti', final id]) => _json(_dettaglio(id)),
      ('DELETE', ['progetti', final id]) when _di(id).isNotEmpty => _no(
        'Questo progetto ha delle spese: segnalo come finito',
      ),
      ('DELETE', ['progetti', final id]) => _tolto(server.progetti.remove(id)),
      ('GET', ['spese', final id, 'documenti']) => _json({
        'documenti': [
          for (final f in file.values)
            if (f['spesa'] == id) {...f}..remove('spesa'),
        ],
      }),
      ('PUT', ['file', final id]) => _mandato(id, r),
      ('DELETE', ['file', final id]) => _tolto(file.remove(id)),
      _ => null,
    };
  }

  List<Map<String, int>> _anni() {
    final somme = <int, int>{};
    for (final s in server.spese.values.where((s) => server.progetti.containsKey(s['progetto']))) {
      somme.update(
        int.parse((s['data'] as String).substring(0, 4)),
        (n) => n + (s['importo'] as int),
        ifAbsent: () => s['importo'] as int,
      );
    }
    return [
      for (final anno in somme.keys.toList()..sort()) {'anno': anno, 'speso': somme[anno]!},
    ];
  }

  Map<String, dynamic> _dettaglio(String id) {
    final sue = _di(id).toList()..sort((a, b) => (b['data'] as String).compareTo(a['data'] as String));
    return {
      'progetto': _progetto(id),
      'spese': sue,
      'resi': [
        for (final r in resi)
          if (r['progetto'] == id) {...r}..remove('progetto'),
      ],
      'documenti': [
        for (final s in sue.reversed)
          if (s['detrazione'] == true && s['rimborso_di'] == null) _documenti(s),
      ],
    };
  }

  Map<String, dynamic> _documenti(Map<String, dynamic> s) {
    final suoi = [
      for (final f in file.values)
        if (f['spesa'] == s['id']) {...f}..remove('spesa'),
    ];
    bool ha(String genere) => suoi.any((f) => f['genere'] == genere);
    return {
      'spesa': s['id'],
      for (final campo in ['descrizione', 'data', 'importo', 'pagamento']) campo: s[campo],
      'presenti': suoi,
      'mancano': [
        if (!ha('fattura') && s['scontrino'] == null) 'fattura',
        if (!ha('bonifico') || s['pagamento'] == 'contanti') 'bonifico',
      ],
    };
  }

  http.Response _salva(String id, Map<String, dynamic> corpo) {
    final gia = server.progetti[id];
    if (gia == null || (gia['modificato'] as int) < (corpo['modificato'] as int)) {
      server.progetti[id] = {'id': id, ...corpo};
    }
    return _json(_progetto(id));
  }

  http.Response _mandato(String id, http.Request r) {
    final q = r.url.queryParameters, gif = utf8.decode(r.bodyBytes, allowMalformed: true).startsWith('GIF');
    if (gif) return _no('Questo file non è una foto né un PDF');
    file[id] = {
      'id': id,
      'genere': q['genere'],
      'nome': q['nome'],
      'tipo': 'application/pdf',
      'byte': r.bodyBytes.length,
      'spesa': q['spesa'],
    };
    return _json({...file[id]!}..remove('spesa'));
  }

  /// Tutte le parole devono esserci; un importo, un mese e un anno si riconoscono.
  Map<String, dynamic> _cerca(String q) {
    if (q.isEmpty) {
      preparata++;
      return {
        'risultati': <Object>[],
        'altri': 0,
        'garanzie': <Object>[],
        'da_controllare': <Object>[],
        'corretto': null,
      };
    }
    domande.add(q);
    if (correzioni[q] case final giusta?) return {..._trova(giusta), 'corretto': giusta};
    return _trova(q);
  }

  Map<String, dynamic> _trova(String q) {
    final voci = [
      ...articoli,
      for (final s in server.spese.values)
        {
          'tipo': 'spesa',
          'titolo': s['descrizione'],
          'quantita': null,
          'negozio': null,
          'data': s['data'],
          'progetto': server.progetti[s['progetto']]?['nome'],
          'importo': s['importo'],
          'reso_entro': null,
          'spesa': s['id'],
          'scontrino': s['scontrino'],
        },
    ]..sort((a, b) => (b['data'] as String).compareTo(a['data'] as String));
    bool ha(Map<String, dynamic> v, String parola) {
      final data = daIso(v['data'] as String), parole = '${v['titolo']} ${v['negozio']} ${v['progetto']}';
      return liscia(parole).contains(parola) ||
          centesimi(parola) == v['importo'] ||
          mesi[data.month - 1] == parola ||
          '${data.year}' == parola;
    }

    final parole = liscia(q).split(' '), trovati = voci.where((v) => parole.every((p) => ha(v, p))).toList();
    return {
      'risultati': trovati.take(60).toList(),
      'altri': trovati.length > 60 ? trovati.length - 60 : 0,
      'garanzie': <Object>[],
      'da_controllare': [
        for (final s in daControllare)
          if (liscia(s['titolo'] as String).contains(liscia(q))) s,
      ],
      'corretto': null,
    };
  }

  http.Response _tolto(Object? _) => _json({'ok': true});
  http.Response _no(String frase) => _json({'detail': frase}, 400);
  http.Response _zip(String che) => http.Response.bytes(utf8.encode('PK $che'), 200);
  http.Response _json(Object corpo, [int codice = 200]) => http.Response.bytes(utf8.encode(jsonEncode(corpo)), codice);
}

/// L'app aperta su un telefono che parla con [server], e quello che succede intorno.
class AppVera {
  AppVera(this.server, {DepositoCapriccioso? deposito, this.scelta}) : telefono = Telefono(server, deposito: deposito);

  final ServerFinto server;
  final Telefono telefono;

  /// Il file che si sceglie quando l'app lo chiede; null se si annulla.
  final Future<FileScelto?> Function()? scelta;

  /// I file dati al foglio «Condividi»: il nome e il contenuto.
  final condivisi = <(String, String)>[];

  /// Se c'è, condividere non riesce.
  Object? guastoCondividi;

  /// Quante volte si è aperta la scelta di un file, e con la fotocamera o no.
  final scelte = <bool>[];

  /// Quanto poteva pesare al massimo l'ultimo file da scegliere.
  int? massimo;

  /// Gli indirizzi aperti fuori dall'app.
  final fuori = <String>[];

  late final List<Override> _finti = [
    apriFuoriProvider.overrideWithValue((indirizzo) => fuori.add('$indirizzo')),
    clientProvider.overrideWithValue(server.client),
    depositoProvider.overrideWithValue(telefono.deposito),
    oraProvider.overrideWithValue(server.adesso),
    risveglioProvider.overrideWithValue(telefono.risveglio.stream),
    condividiProvider.overrideWithValue((byte, nome, tipo) async {
      if (guastoCondividi != null) throw guastoCondividi!;
      expect(tipo, nome.endsWith('.pdf') ? 'application/pdf' : 'application/zip');
      condivisi.add((nome, utf8.decode(byte)));
    }),
    prendiFileProvider.overrideWithValue(({
      bool fotocamera = false,
      int massimo = pesoMassimo,
      bool scontrino = false,
    }) {
      scelte.add(fotocamera);
      this.massimo = massimo;
      return scelta?.call() ?? Future.value();
    }),
  ];

  Future<ProviderContainer> apri(WidgetTester tester, String indirizzo, {bool aspetta = true}) async {
    tester.platformDispatcher.defaultRouteNameTestValue = indirizzo;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(ProviderScope(retry: (_, _) => null, overrides: _finti, child: const App()));
    if (aspetta) await assesta(tester);
    return ProviderScope.containerOf(tester.element(find.byType(App)), listen: false);
  }
}

FileScelto unFile(String nome, {String contenuto = '%PDF finto'}) =>
    FileScelto(byte: Uint8List.fromList(utf8.encode(contenuto)), nome: nome, tipo: 'application/pdf');
