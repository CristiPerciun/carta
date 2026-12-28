// Le garanzie com'è il contratto (carta-sv/API.md): fino a quando una cosa è coperta, chi ne risponde, e i suoi documenti.
//
// Rendere quello che funziona è un'altra cosa: lo permette il negozio, per i giorni che vuole lui, e sta con lo scontrino. La
// garanzia vale solo per i difetti: per legge due anni dalla consegna, e ne risponde il negozio.
import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';
import '../ricorrenti/ricorrente.dart' show Cadenza, Unita;

/// Quelli di legge, e quelli in più dopo una riparazione.
const mesiDiLegge = 24, mesiInPiu = 12;

/// Una riparazione allunga la garanzia solo per quello che si è comprato da qui in poi (decreto legislativo 176 del 2026).
final allungabiliDal = DateTime(2026, 7, 31);

/// Le categorie di quello che si consuma o si usa subito: lì di garanzia non si parla.
const siConsuma = {'alimentari', 'fuori', 'salute', 'abbonamenti', 'bollette', 'trasporti'};

/// Il 31 di un mese corto è il suo ultimo giorno, come per il servizio.
DateTime piuMesi(DateTime d, int mesi) => mesi == 0 ? d : Cadenza(mesi, Unita.mese).data(d, 1);

/// Quanti mesi interi ci sono da [da] ad [a].
int mesiTra(DateTime da, DateTime a) {
  final mesi = (a.year - da.year) * 12 + a.month - da.month;
  return mesi > 0 && piuMesi(da, mesi).isAfter(a) ? mesi - 1 : mesi;
}

@immutable
class DocumentoGaranzia {
  const DocumentoGaranzia({
    required this.id,
    required this.genere,
    required this.nome,
    required this.tipo,
    this.byte = 0,
  });

  factory DocumentoGaranzia.daJson(Map<String, dynamic> j) => DocumentoGaranzia(
    id: j['id'] as String,
    genere: j['genere'] as String,
    nome: j['nome'] as String? ?? '',
    tipo: j['tipo'] as String,
    byte: j['byte'] as int? ?? 0,
  );

  /// [genere]: prova, libretto, etichetta, altro.
  final String id, genere, nome, tipo;
  final int byte;

  bool get pdf => tipo == 'application/pdf';
}

@immutable
class Garanzia {
  const Garanzia({
    required this.id,
    required this.nome,
    this.negozio = '',
    this.comprata,
    required this.consegnata,
    this.mesi,
    this.fine,
    this.riparata,
    this.assistenza = '',
    this.libretto = '',
    this.modello = '',
    this.matricola = '',
    this.nota = '',
    this.spesa,
    this.modificata = 0,
    required this.legge,
    required this.finoAl,
    this.allungabile = false,
    this.importo,
    this.scontrino,
    this.dataSpesa,
    this.documenti = const [],
  }) : assert((mesi == null) != (fine == null));

  factory Garanzia.daJson(Map<String, dynamic> j) {
    DateTime? data(String chiave) => j[chiave] is String ? daIso(j[chiave] as String) : null;
    String testo(String chiave) => j[chiave] as String? ?? '';
    return Garanzia(
      id: j['id'] as String,
      nome: j['nome'] as String,
      negozio: testo('negozio'),
      comprata: data('comprata'),
      consegnata: daIso(j['consegnata'] as String),
      mesi: j['mesi'] as int?,
      fine: data('fine'),
      riparata: data('riparata'),
      assistenza: testo('assistenza'),
      libretto: testo('libretto'),
      modello: testo('modello'),
      matricola: testo('matricola'),
      nota: testo('nota'),
      spesa: j['spesa'] as String?,
      modificata: j['modificata'] as int? ?? 0,
      legge: daIso(j['legge'] as String),
      finoAl: daIso(j['fino_al'] as String),
      allungabile: j['allungabile'] as bool? ?? false,
      importo: j['importo'] as int?,
      scontrino: j['scontrino'] as String?,
      dataSpesa: data('data_spesa'),
      documenti: [
        for (final d in j['documenti'] as List<dynamic>? ?? const [])
          DocumentoGaranzia.daJson(d as Map<String, dynamic>),
      ],
    );
  }

  /// Una non ancora salvata.
  factory Garanzia.nuova({
    required String id,
    String nome = '',
    String negozio = '',
    DateTime? comprata,
    required DateTime consegnata,
    String? spesa,
  }) => Garanzia(
    id: id,
    nome: nome,
    negozio: negozio,
    comprata: comprata,
    consegnata: consegnata,
    mesi: mesiDiLegge,
    spesa: spesa,
    legge: piuMesi(consegnata, mesiDiLegge),
    finoAl: piuMesi(consegnata, mesiDiLegge),
  );

  final String id;

  /// Che cos'è: «Lavastoviglie».
  final String nome;
  final String negozio;

  /// Quando la si è comprata, se si sa: conta per la regola delle riparazioni. La garanzia parte da [consegnata].
  final DateTime? comprata;
  final DateTime consegnata;

  /// Quanto dura in tutto, oppure il giorno scritto a mano: uno dei due.
  final int? mesi;
  final DateTime? fine;

  /// Il giorno della prima riparazione fatta in garanzia.
  final DateTime? riparata;

  /// Un numero, un'email o un sito, come lo si è scritto.
  final String assistenza;

  /// L'indirizzo di una pagina. Un libretto che è un file sta in [documenti].
  final String libretto;
  final String modello, matricola, nota;

  /// L'id della spesa da cui viene.
  final String? spesa;
  final int modificata;

  /// Fino a quando risponde il negozio, e fino a quando è coperta in tutto.
  final DateTime legge, finoAl;

  /// Vero se una riparazione fatta adesso la allungherebbe.
  final bool allungabile;

  /// Quanto è costata, lo scontrino e la data della sua spesa.
  final int? importo;
  final String? scontrino;
  final DateTime? dataSpesa;
  final List<DocumentoGaranzia> documenti;

  bool finita(DateTime oggi) => finoAl.isBefore(oggi);

  /// Vero se la marca dà di più dei due anni di legge.
  bool get dellaMarca => finoAl.isAfter(legge);

  /// Vero se la riparazione l'ha fatta durare di più.
  bool get allungata => finoAl.isAfter(fine ?? piuMesi(consegnata, mesi!));

  /// Quanta parte ne resta, da 0 a 1.
  double resta(DateTime oggi) {
    final tutti = giorniTra(consegnata, finoAl);
    return tutti <= 0 ? 0 : (giorniTra(oggi, finoAl) / tutti).clamp(0, 1).toDouble();
  }

  Iterable<DocumentoGaranzia> di(String genere) => documenti.where((d) => d.genere == genere);

  /// Quello che si manda con PUT /garanzie/{id}.
  Map<String, dynamic> corpo() => {
    'nome': nome,
    'negozio': negozio,
    'comprata': comprata == null ? null : iso(comprata!),
    'consegnata': iso(consegnata),
    'mesi': mesi,
    'fine': fine == null ? null : iso(fine!),
    'riparata': riparata == null ? null : iso(riparata!),
    'assistenza': assistenza,
    'libretto': libretto,
    'modello': modello,
    'matricola': matricola,
    'nota': nota,
    'spesa': spesa,
    'modificata': modificata,
  };

  /// Fino a quando dura, finché non lo ridice il servizio: con le sue stesse regole (garanzie.py).
  static ({DateTime legge, DateTime finoAl}) _fino(
    DateTime da,
    int? mesi,
    DateTime? fine,
    DateTime? comprata,
    DateTime? riparata,
  ) {
    final tutto = fine ?? piuMesi(da, mesi!), due = piuMesi(da, mesiDiLegge);
    var legge = tutto.isBefore(due) ? tutto : due;
    if (riparata != null && !riparata.isAfter(legge) && !(comprata ?? da).isBefore(allungabiliDal)) {
      legge = piuMesi(legge, mesiInPiu);
    }
    return (legge: legge, finoAl: legge.isAfter(tutto) ? legge : tutto);
  }

  /// La stessa, corretta. [durata]: i mesi, o il giorno in cui finisce. [riparata] è una funzione per poterla anche togliere.
  Garanzia con({
    String? nome,
    String? negozio,
    DateTime? consegnata,
    ({int? mesi, DateTime? fine})? durata,
    DateTime? Function()? riparata,
    String? assistenza,
    String? libretto,
    String? modello,
    String? matricola,
    String? nota,
    String? spesa,
    int? modificata,
  }) {
    final da = consegnata ?? this.consegnata, riparazione = riparata == null ? this.riparata : riparata();
    final (:mesi, :fine) = durata ?? (mesi: this.mesi, fine: this.fine);
    final (:legge, :finoAl) = _fino(da, mesi, fine, comprata, riparazione);
    return Garanzia(
      id: id,
      nome: nome ?? this.nome,
      negozio: negozio ?? this.negozio,
      comprata: comprata,
      consegnata: da,
      mesi: mesi,
      fine: fine,
      riparata: riparazione,
      assistenza: assistenza ?? this.assistenza,
      libretto: libretto ?? this.libretto,
      modello: modello ?? this.modello,
      matricola: matricola ?? this.matricola,
      nota: nota ?? this.nota,
      spesa: spesa ?? this.spesa,
      modificata: modificata ?? this.modificata,
      legge: legge,
      finoAl: finoAl,
      allungabile: allungabile,
      importo: importo,
      scontrino: scontrino,
      dataSpesa: dataSpesa,
      documenti: documenti,
    );
  }
}
