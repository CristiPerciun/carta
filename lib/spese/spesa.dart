// Le cose che il server tiene e l'app mostra: spese, categorie, abitudini. I nomi dei campi sono quelli di
// quaderno-sv/API.md, nel repository sv_home.
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';

enum Ambito {
  personale('Personale'),
  casa('Di casa');

  const Ambito(this.nome);

  final String nome;
}

enum Pagamento {
  carta('Carta'),
  contanti('Contanti'),
  bonifico('Bonifico'),
  addebito('Addebito');

  const Pagamento(this.nome);

  final String nome;
}

/// Un id nuovo, fatto qui e non dal server: così una spesa rimandata non diventa doppia.
String nuovoId() {
  final caso = Random.secure();
  return List.generate(16, (_) => caso.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

@immutable
class Spesa {
  const Spesa({
    required this.id,
    required this.importo,
    required this.data,
    required this.descrizione,
    required this.categoria,
    required this.ambito,
    this.pagamento = Pagamento.carta,
    this.progetto,
    this.scontrino,
    this.rimborsoDi,
    this.detrazione = false,
    this.nota = '',
    required this.modificata,
  });

  factory Spesa.daJson(Map<String, dynamic> j) => Spesa(
    id: j['id'] as String,
    importo: j['importo'] as int,
    data: daIso(j['data'] as String),
    descrizione: j['descrizione'] as String,
    categoria: j['categoria'] as String,
    ambito: Ambito.values.byName(j['ambito'] as String),
    pagamento: Pagamento.values.byName(j['pagamento'] as String),
    progetto: j['progetto'] as String?,
    scontrino: j['scontrino'] as String?,
    rimborsoDi: j['rimborso_di'] as String?,
    detrazione: j['detrazione'] as bool? ?? false,
    nota: j['nota'] as String? ?? '',
    modificata: j['modificata'] as int,
  );

  final String id;

  /// In centesimi; negativo solo per un rimborso.
  final int importo;
  final DateTime data;

  /// Dove o che cosa: «Conad», «Vernice».
  final String descrizione;

  /// L'id della categoria.
  final String categoria;
  final Ambito ambito;
  final Pagamento pagamento;

  /// L'id del progetto, o null.
  final String? progetto;
  final String? scontrino;
  final String? rimborsoDi;
  final bool detrazione;
  final String nota;

  /// Millisecondi: quando è stata scritta. Tra due versioni vince la più recente.
  final int modificata;

  /// Tutta, per ricordarla sul telefono.
  Map<String, dynamic> toJson() => {'id': id, 'scontrino': scontrino, ...corpo()};

  /// Quello che si manda con PUT /spese/{id}.
  Map<String, dynamic> corpo() => {
    'importo': importo,
    'data': iso(data),
    'descrizione': descrizione,
    'categoria': categoria,
    'ambito': ambito.name,
    'pagamento': pagamento.name,
    'progetto': progetto,
    'rimborso_di': rimborsoDi,
    'detrazione': detrazione,
    'nota': nota,
    'modificata': modificata,
  };

  /// La stessa spesa corretta. [progetto] è una funzione per poterlo anche togliere: `progetto: () => null`.
  Spesa con({
    int? importo,
    DateTime? data,
    String? descrizione,
    String? categoria,
    Ambito? ambito,
    Pagamento? pagamento,
    String? Function()? progetto,
    bool? detrazione,
    String? nota,
    int? modificata,
  }) => Spesa(
    id: id,
    importo: importo ?? this.importo,
    data: data ?? this.data,
    descrizione: descrizione ?? this.descrizione,
    categoria: categoria ?? this.categoria,
    ambito: ambito ?? this.ambito,
    pagamento: pagamento ?? this.pagamento,
    progetto: progetto == null ? this.progetto : progetto(),
    scontrino: scontrino,
    rimborsoDi: rimborsoDi,
    detrazione: detrazione ?? this.detrazione,
    nota: nota ?? this.nota,
    modificata: modificata ?? this.modificata,
  );
}

@immutable
class Categoria {
  const Categoria({required this.id, required this.nome, this.icona = '', this.colore = 0});

  factory Categoria.daJson(Map<String, dynamic> j) => Categoria(
    id: j['id'] as String,
    nome: j['nome'] as String,
    icona: j['icona'] as String? ?? '',
    colore: j['colore'] as int? ?? 0,
  );

  /// Dove finisce una spesa quando la categoria non si è capita e non si è scelta.
  static const senza = 'altro';

  final String id, nome, icona;

  /// Il posto nella tavolozza dell'app; 0 è il neutro.
  final int colore;

  Map<String, dynamic> toJson() => {'id': id, 'nome': nome, 'icona': icona, 'colore': colore};
}

/// Come è stata segnata l'ultima volta una descrizione: la prossima si propone uguale.
@immutable
class Abitudine {
  const Abitudine({required this.descrizione, required this.categoria, required this.ambito, required this.pagamento});

  factory Abitudine.daJson(Map<String, dynamic> j) => Abitudine(
    descrizione: j['descrizione'] as String,
    categoria: j['categoria'] as String,
    ambito: Ambito.values.byName(j['ambito'] as String),
    pagamento: Pagamento.values.byName(j['pagamento'] as String),
  );

  final String descrizione, categoria;
  final Ambito ambito;
  final Pagamento pagamento;

  Map<String, dynamic> toJson() => {
    'descrizione': descrizione,
    'categoria': categoria,
    'ambito': ambito.name,
    'pagamento': pagamento.name,
  };
}
