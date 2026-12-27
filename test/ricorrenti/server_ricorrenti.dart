// La parte delle ricorrenti di un server finto, come la descrive API.md. Si aggancia a ServerFinto (test/stato/banco.dart),
// con le sue risposte perse e i suoi guasti.
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../stato/banco.dart';

typedef Json = Map<String, dynamic>;

/// Vero se [giorno] è una scadenza. È la regola detta nel modo più semplice, guardando il giorno e non contando le volte:
/// serve anche a controllare quella dell'app, che fa il conto in un altro modo.
bool cade(DateTime giorno, {required DateTime inizio, required int ogni, required String unita, DateTime? fine}) {
  if (giorno.isBefore(inizio) || fine != null && giorno.isAfter(fine)) return false;
  if (unita == 'settimana') return giorniTra(inizio, giorno) % (7 * ogni) == 0;
  final mesi = (giorno.year - inizio.year) * 12 + giorno.month - inizio.month;
  if (mesi % (unita == 'anno' ? 12 * ogni : ogni) != 0) return false;
  final ultimo = piuGiorni(giorno, 1).month != giorno.month;
  return giorno.day == inizio.day || ultimo && giorno.day < inizio.day;
}

class ServerRicorrenti {
  ServerRicorrenti(this.server) {
    server.parti.add(rispondi);
  }

  final ServerFinto server;
  final voci = <String, Json>{};

  /// Di ogni voce, le date già trattate: «da_confermare», «saltata», o l'id della spesa.
  final date = <String, Map<String, String>>{};
  final prezzi = <String, List<(String, int)>>{};
  final corpi = <Json>[];

  /// Le voci che il server non vuole, con la sua frase.
  final rifiuta = <String, String>{};

  DateTime get oggi => giorno(server.adesso());

  void metti(
    String id,
    String nome, {
    int? importo = 1000,
    int ogni = 1,
    String unita = 'mese',
    String inizio = '2027-02-05',
    String? fine,
    int? preavviso,
  }) => _salva(id, {
    'nome': nome,
    'categoria': 'bollette',
    'ambito': 'casa',
    'pagamento': 'addebito',
    'progetto': null,
    'variabile': importo == null,
    'importo': importo,
    'ogni': ogni,
    'unita': unita,
    'inizio': inizio,
    'fine': fine,
    'abbonamento': preavviso != null,
    'preavviso': preavviso,
    'modificata': 1000,
  });

  http.Response? rispondi(http.Request r, String dove) {
    final p = dove.split('/').skip(1).toList();
    if (p.first != 'ricorrenti') return null;
    if (p.length == 1) return _json(elenco());
    final id = p[1];
    if (rifiuta[id] case final frase?) return _json({'detail': frase}, 400);
    if (r.method == 'DELETE') return _json({'chiusa': _elimina(id)});
    final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as Json;
    corpi.add(corpo);
    if (p.length == 2) {
      _salva(id, corpo);
    } else if (_scadenza(id, p[3], corpo) case final frase?) {
      return _json({'detail': frase}, 400);
    }
    return _json(elenco());
  }

  Iterable<DateTime> _giorni(Json v, DateTime da, DateTime a) sync* {
    for (var g = da; !g.isAfter(a); g = piuGiorni(g, 1)) {
      final fine = v['fine'] == null ? null : daIso(v['fine'] as String);
      if (cade(
        g,
        inizio: daIso(v['inizio'] as String),
        ogni: v['ogni'] as int,
        unita: v['unita'] as String,
        fine: fine,
      )) {
        yield g;
      }
    }
  }

  String? _prossima(String id) => _giorni(voci[id]!, oggi, DateTime(oggi.year + 6)).map(iso).where((g) {
    final stato = date[id]![g];
    return stato == null || stato == 'da_confermare';
  }).firstOrNull;

  void _salva(String id, Json corpo) {
    final prima = voci[id];
    if (prima != null && (prima['modificata'] as int) >= (corpo['modificata'] as int)) return;
    registra(id);
    voci[id] = {...corpo, 'registra_dal': iso(oggi)};
    date.putIfAbsent(id, () => {});
    final storia = prezzi.putIfAbsent(id, () => []);
    if (corpo['importo'] case final int importo when storia.isEmpty || storia.last.$2 != importo) {
      storia.add((_prossima(id) ?? corpo['inizio'] as String, importo));
    }
    registra(id);
  }

  /// Porta una voce a oggi: V2, V3 e V5.
  void registra(String id) {
    final v = voci[id];
    if (v == null) return;
    final variabile = v['variabile'] as bool;
    for (final g in _giorni(v, daIso(v['registra_dal'] as String), piuGiorni(oggi, variabile ? 7 : 0)).map(iso)) {
      if (date[id]!.containsKey(g)) continue;
      if (variabile) {
        date[id]![g] = 'da_confermare';
      } else {
        _nasce(id, 'r-$id-$g', g, prezzi[id]!.last.$2, 1);
      }
    }
  }

  void _nasce(String id, String spesa, String quando, int importo, int modificata) {
    final v = voci[id]!;
    server.spese[spesa] = {
      'id': spesa,
      'importo': importo,
      'data': quando,
      'descrizione': v['nome'],
      for (final k in ['categoria', 'ambito', 'pagamento', 'progetto']) k: v[k],
      'scontrino': null,
      'rimborso_di': null,
      'detrazione': false,
      'nota': '',
      'modificata': modificata,
    };
    date[id]![quando] = spesa;
  }

  String? _scadenza(String id, String quando, Json corpo) {
    final stato = date[id]?[quando];
    if (stato == null) return "Questa scadenza non c'è più";
    if (corpo['salta'] == true) {
      date[id]![quando] = 'saltata';
      return null;
    }
    if (stato != 'da_confermare' && stato != 'saltata' && stato != corpo['spesa']) {
      return 'Questa scadenza è già registrata: correggi la sua spesa';
    }
    _nasce(id, corpo['spesa'] as String, quando, corpo['importo'] as int, corpo['modificata'] as int);
    return null;
  }

  bool _elimina(String id) {
    if (!voci.containsKey(id)) return false;
    final conSpese = date[id]!.values.any((s) => s != 'saltata' && s != 'da_confermare');
    if (conSpese) {
      voci[id]!['fine'] = iso(piuGiorni(oggi, -1));
      date[id]!.removeWhere((_, s) => s == 'da_confermare');
    } else {
      voci.remove(id);
      date.remove(id);
    }
    return conSpese;
  }

  Json elenco() {
    for (final id in voci.keys) {
      registra(id);
    }
    final tutte = [
      for (final MapEntry(key: id, value: v) in voci.entries)
        {
          'id': id,
          ...v,
          'prossima': _prossima(id),
          'disdire_entro': _disdire(id),
          'variazione': (prezzi[id]?.length ?? 0) < 2
              ? null
              : {
                  'dal': prezzi[id]!.last.$1,
                  'prima': prezzi[id]![prezzi[id]!.length - 2].$2,
                  'dopo': prezzi[id]!.last.$2,
                },
          'spese': date[id]!.values.where((s) => s != 'saltata' && s != 'da_confermare').length,
        }..remove('registra_dal'),
    ]..sort((a, b) => '${a['prossima'] ?? '9999'}'.compareTo('${b['prossima'] ?? '9999'}'));
    return {
      'voci': tutte,
      'da_scrivere': [
        for (final MapEntry(key: id, value: sue) in date.entries)
          for (final MapEntry(key: g, value: stato) in sue.entries)
            if (stato == 'da_confermare') {'ricorrente': id, 'nome': voci[id]!['nome'], 'data': g, 'ultima': null},
      ],
      'mese': 1000,
      'anno': 12000,
    };
  }

  String? _disdire(String id) {
    final preavviso = voci[id]!['preavviso'] as int?, prossima = _prossima(id);
    return preavviso == null || prossima == null ? null : iso(piuGiorni(daIso(prossima), -preavviso));
  }

  http.Response _json(Object corpo, [int codice = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(corpo)), codice, headers: {'content-type': 'application/json'});
}
