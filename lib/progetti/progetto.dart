import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';

enum StatoProgetto {
  daFare('da_fare', 'Da fare'),
  inCorso('in_corso', 'In corso'),
  finito('finito', 'Finito');

  const StatoProgetto(this.codice, this.nome);

  final String codice, nome;
}

/// Un lavoro di casa. Lo speso arriva già sommato dal server, rimborsi compresi: non si scrive mai a mano.
@immutable
class Progetto {
  const Progetto({
    required this.id,
    required this.nome,
    this.stato = StatoProgetto.inCorso,
    this.budget,
    this.inizio,
    this.fine,
    this.nota = '',
    this.modificato = 0,
    this.speso = 0,
    this.spese = 0,
    this.ultima,
  });

  factory Progetto.daJson(Map<String, dynamic> j) => Progetto(
    id: j['id'] as String,
    nome: j['nome'] as String,
    stato: StatoProgetto.values.firstWhere((s) => s.codice == j['stato'], orElse: () => StatoProgetto.inCorso),
    budget: j['budget'] as int?,
    inizio: _data(j['inizio']),
    fine: _data(j['fine']),
    nota: j['nota'] as String? ?? '',
    modificato: j['modificato'] as int? ?? 0,
    speso: j['speso'] as int? ?? 0,
    spese: j['spese'] as int? ?? 0,
    ultima: _data(j['ultima']),
  );

  final String id, nome;
  final StatoProgetto stato;

  /// In centesimi, o null se non ne ha uno.
  final int? budget;
  final DateTime? inizio, fine;
  final String nota;
  final int modificato;

  /// Quanto si è speso, in centesimi, e in quante spese.
  final int speso, spese;

  /// La data dell'ultima spesa.
  final DateTime? ultima;

  /// Quanto resta del budget: negativo se è stato superato, null se non c'è un budget.
  int? get resta => budget == null ? null : budget! - speso;

  /// Quanta parte del budget è andata: 0,31 è il 31%. Può passare 1; null senza budget.
  double? get parte => budget == null ? null : speso / budget!;

  Progetto con({int? speso, int? spese, DateTime? ultima}) => Progetto(
    id: id,
    nome: nome,
    stato: stato,
    budget: budget,
    inizio: inizio,
    fine: fine,
    nota: nota,
    modificato: modificato,
    speso: speso ?? this.speso,
    spese: spese ?? this.spese,
    ultima: ultima ?? this.ultima,
  );

  /// Questo progetto corretto adesso, il giorno [oggi]. Quando finisce prende la data di oggi; riaperto, la perde.
  Progetto corretto({
    String? nome,
    StatoProgetto? stato,
    int? Function()? budget,
    String? nota,
    required DateTime oggi,
    required int adesso,
  }) {
    final nuovo = stato ?? this.stato;
    return Progetto(
      id: id,
      nome: nome ?? this.nome,
      stato: nuovo,
      budget: budget == null ? this.budget : budget(),
      inizio: inizio,
      fine: nuovo != StatoProgetto.finito ? null : (this.stato == StatoProgetto.finito ? fine : oggi),
      nota: nota ?? this.nota,
      // Il server tiene la versione più recente: questa deve esserlo anche se l'orologio del telefono è indietro
      modificato: adesso > modificato ? adesso : modificato + 1,
      speso: speso,
      spese: spese,
      ultima: ultima,
    );
  }

  /// Quello che si manda con PUT /progetti/{id}.
  Map<String, dynamic> corpo() => {
    'nome': nome,
    'stato': stato.codice,
    'budget': budget,
    'inizio': inizio == null ? null : iso(inizio!),
    'fine': fine == null ? null : iso(fine!),
    'nota': nota,
    'modificato': modificato,
  };

  /// Tutto, per ricordarlo sul telefono.
  Map<String, dynamic> toJson() => {
    'id': id,
    ...corpo(),
    'speso': speso,
    'spese': spese,
    'ultima': ultima == null ? null : iso(ultima!),
  };

  static DateTime? _data(Object? v) => v is String ? daIso(v) : null;
}
