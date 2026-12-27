// Le voci ricorrenti com'è il contratto (carta-sv/API.md), e il conto delle loro date.
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';
import '../spese/spesa.dart';

enum Unita {
  settimana('settimana', 'settimane'),
  mese('mese', 'mesi'),
  anno('anno', 'anni');

  const Unita(this.una, this.tante);

  final String una, tante;
}

/// Ogni quanto torna: ogni mese, ogni 2 settimane.
///
/// La regola è la stessa del servizio: ogni data si conta da quella d'inizio e mai dalla precedente. Così il 31, dopo
/// un mese corto in cui cade l'ultimo giorno, torna il 31.
@immutable
class Cadenza {
  const Cadenza(this.ogni, this.unita) : assert(ogni >= 1);

  static const mensile = Cadenza(1, Unita.mese);

  final int ogni;
  final Unita unita;

  /// La data numero [n], contando da zero.
  DateTime data(DateTime inizio, int n) {
    if (unita == Unita.settimana) return piuGiorni(inizio, 7 * ogni * n);
    final mese = inizio.month + _mesi * n;
    final ultimo = DateTime(inizio.year, mese + 1, 0).day;
    return DateTime(inizio.year, mese, min(inizio.day, ultimo));
  }

  /// Le date da [dal] in poi, compreso, fino a [fine], compresa anche lei. Senza una fine non finiscono mai.
  Iterable<DateTime> date(DateTime inizio, {required DateTime dal, DateTime? fine}) sync* {
    // Si salta vicino: al massimo se ne prova una di troppo, quella del periodo in cui cade [dal]
    var n = !inizio.isBefore(dal)
        ? 0
        : unita == Unita.settimana
        ? giorniTra(inizio, dal) ~/ (7 * ogni)
        : ((dal.year - inizio.year) * 12 + dal.month - inizio.month) ~/ _mesi;
    for (; ; n++) {
      final d = data(inizio, n);
      if (fine != null && d.isAfter(fine)) return;
      if (!d.isBefore(dal)) yield d;
    }
  }

  int get _mesi => unita == Unita.anno ? 12 * ogni : ogni;

  @override
  bool operator ==(Object other) => other is Cadenza && other.ogni == ogni && other.unita == unita;

  @override
  int get hashCode => Object.hash(ogni, unita);
}

/// Un cambio di prezzo: da quando, com'era e com'è.
typedef Variazione = ({DateTime dal, int prima, int dopo});

@immutable
class Ricorrente {
  const Ricorrente({
    required this.id,
    required this.nome,
    required this.categoria,
    required this.ambito,
    this.pagamento = Pagamento.carta,
    this.progetto,
    this.variabile = false,
    this.importo,
    this.cadenza = Cadenza.mensile,
    required this.inizio,
    this.fine,
    this.abbonamento = false,
    this.preavviso,
    this.modificata = 0,
    this.prossima,
    this.disdireEntro,
    this.variazione,
    this.spese = 0,
  });

  factory Ricorrente.daJson(Map<String, dynamic> j) => Ricorrente(
    id: j['id'] as String,
    nome: j['nome'] as String,
    categoria: j['categoria'] as String,
    ambito: Ambito.values.byName(j['ambito'] as String),
    pagamento: Pagamento.values.byName(j['pagamento'] as String),
    progetto: j['progetto'] as String?,
    variabile: j['variabile'] as bool,
    importo: j['importo'] as int?,
    cadenza: Cadenza(j['ogni'] as int, Unita.values.byName(j['unita'] as String)),
    inizio: daIso(j['inizio'] as String),
    fine: _data(j['fine']),
    abbonamento: j['abbonamento'] as bool? ?? false,
    preavviso: j['preavviso'] as int?,
    modificata: j['modificata'] as int? ?? 0,
    prossima: _data(j['prossima']),
    disdireEntro: _data(j['disdire_entro']),
    variazione: switch (j['variazione']) {
      final Map<String, dynamic> v => (
        dal: daIso(v['dal'] as String),
        prima: v['prima'] as int,
        dopo: v['dopo'] as int,
      ),
      _ => null,
    },
    spese: j['spese'] as int? ?? 0,
  );

  final String id, nome;

  /// L'id della categoria.
  final String categoria;
  final Ambito ambito;
  final Pagamento pagamento;

  /// L'id del progetto, o null.
  final String? progetto;

  /// Vero se l'importo cambia ogni volta, e allora [importo] è null.
  final bool variabile;
  final int? importo;
  final Cadenza cadenza;

  /// La prima data; l'ultimo giorno buono, o null se non finisce.
  final DateTime inizio;
  final DateTime? fine;
  final bool abbonamento;

  /// Quanti giorni prima del rinnovo si deve disdire, o null se non serve o non si sa.
  final int? preavviso;
  final int modificata;

  /// La prossima data, o null se è finita. Questa e le tre qui sotto le calcola il server.
  final DateTime? prossima;
  final DateTime? disdireEntro;

  /// L'ultimo cambio di prezzo, se è recente.
  final Variazione? variazione;

  /// Quante spese ha già registrato.
  final int spese;

  bool get finita => prossima == null;

  /// Quello che si manda con PUT /ricorrenti/{id}.
  Map<String, dynamic> corpo() => {
    'nome': nome,
    'categoria': categoria,
    'ambito': ambito.name,
    'pagamento': pagamento.name,
    'progetto': progetto,
    'variabile': variabile,
    'importo': variabile ? null : importo,
    'ogni': cadenza.ogni,
    'unita': cadenza.unita.name,
    'inizio': iso(inizio),
    'fine': fine == null ? null : iso(fine!),
    'abbonamento': abbonamento,
    'preavviso': abbonamento ? preavviso : null,
    'modificata': modificata,
  };

  /// Tutta, per ricordarla sul telefono.
  Map<String, dynamic> toJson() => {
    'id': id,
    ...corpo(),
    'prossima': prossima == null ? null : iso(prossima!),
    'disdire_entro': disdireEntro == null ? null : iso(disdireEntro!),
    'variazione': switch (variazione) {
      null => null,
      final v => {'dal': iso(v.dal), 'prima': v.prima, 'dopo': v.dopo},
    },
    'spese': spese,
  };

  static DateTime? _data(Object? v) => v is String ? daIso(v) : null;
}

/// Una scadenza che aspetta l'importo.
@immutable
class DaScrivere {
  const DaScrivere({required this.ricorrente, required this.nome, required this.data, this.ultima});

  factory DaScrivere.daJson(Map<String, dynamic> j) => DaScrivere(
    ricorrente: j['ricorrente'] as String,
    nome: j['nome'] as String,
    data: daIso(j['data'] as String),
    ultima: j['ultima'] as int?,
  );

  /// L'id della voce.
  final String ricorrente;
  final String nome;
  final DateTime data;

  /// Quanto è stato l'ultima volta, se c'è stata.
  final int? ultima;

  /// La stessa scadenza, anche dopo aver riletto dal server.
  String get chiave => chiaveDi(ricorrente, data);

  static String chiaveDi(String ricorrente, DateTime data) => '$ricorrente ${iso(data)}';

  Map<String, dynamic> toJson() => {'ricorrente': ricorrente, 'nome': nome, 'data': iso(data), 'ultima': ultima};
}

/// Tutto quello che serve alla pagina, in una risposta sola.
@immutable
class Ricorrenti {
  const Ricorrenti({this.voci = const [], this.daScrivere = const [], this.mese = 0, this.anno = 0});

  factory Ricorrenti.daJson(Map<String, dynamic> j) => Ricorrenti(
    voci: [for (final v in j['voci'] as List<dynamic>) Ricorrente.daJson(v as Map<String, dynamic>)],
    daScrivere: [for (final d in j['da_scrivere'] as List<dynamic>) DaScrivere.daJson(d as Map<String, dynamic>)],
    mese: j['mese'] as int,
    anno: j['anno'] as int,
  );

  /// Dalla prossima data; quelle finite in fondo.
  final List<Ricorrente> voci;
  final List<DaScrivere> daScrivere;

  /// Quanto costano le voci fisse in corso, in centesimi.
  final int mese, anno;

  Ricorrente? voce(String id) => voci.where((v) => v.id == id).firstOrNull;

  Map<String, dynamic> toJson() => {'voci': voci, 'da_scrivere': daScrivere, 'mese': mese, 'anno': anno};
}
