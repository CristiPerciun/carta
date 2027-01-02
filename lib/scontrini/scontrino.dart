// Uno scontrino com'è sul server. I nomi dei campi sono quelli di carta-sv/API.md, nel repository sv_home.
import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';
import '../spese/documenti.dart';
import '../spese/spesa.dart';

enum StatoScontrino {
  daLeggere('da_leggere'),
  letto('letto'),
  confermato('confermato'),
  illeggibile('illeggibile'),
  scartato('scartato');

  const StatoScontrino(this.codice);

  final String codice;

  static StatoScontrino? da(Object? codice) => values.where((s) => s.codice == codice).firstOrNull;
}

/// Chi l'ha letto: ancora nessuno, l'AI, o nessuno perché va compilato a mano.
enum Lettura { attesa, ai, mano }

/// Come è andato un controllo. [manca]: non si può dire.
enum Esito { bene, male, manca }

@immutable
class Controllo {
  const Controllo(this.chiave, this.esito, this.frase, {this.altro});

  factory Controllo.daJson(Map<String, dynamic> j) => Controllo(
    j['chiave'] as String,
    Esito.values.asNameMap()[j['esito']] ?? Esito.manca,
    j['frase'] as String,
    altro: j['altro'] as String?,
  );

  /// somma, codice, doppione, partita_iva, data
  final String chiave;
  final Esito esito;
  final String frase;

  /// Per un doppione, l'id di quello già registrato. Con [Esito.male] è proprio lui; con [Esito.manca] può darsi, e si chiede.
  final String? altro;
}

/// Come si sa di quale scontrino è un reso: lo si è fotografato partendo da lui, il suo numero è stampato sul reso, o è il solo
/// con quegli articoli quel giorno.
enum PerChe { scelto, numero, articoli }

/// Un articolo di uno scontrino che è scritto anche su quello del reso.
@immutable
class RigaResa {
  const RigaResa({
    required this.riga,
    required this.descrizione,
    required this.quantita,
    required this.di,
    required this.importo,
  });

  factory RigaResa.daJson(Map<String, dynamic> j) => RigaResa(
    riga: j['riga'] as int,
    descrizione: j['descrizione'] as String,
    quantita: j['quantita'] as int,
    di: j['di'] as int,
    importo: j['importo'] as int,
  );

  final int riga;
  final String descrizione;

  /// Quanti se ne sono resi, e di quanti che erano, in millesimi.
  final int quantita, di;

  /// Quanto è tornato indietro.
  final int importo;
}

/// Uno scontrino d'acquisto da cui può venire un reso, e che cosa di lui è tornato indietro.
@immutable
class Acquisto {
  const Acquisto({
    required this.id,
    this.confermato = true,
    this.nome,
    this.data,
    this.ora,
    this.numero,
    this.totale,
    this.sicuro = false,
    this.perChe,
    this.progetto,
    this.rese = const [],
    this.nonCiSono = const [],
    this.giaResi = const [],
  });

  factory Acquisto.daJson(Map<String, dynamic> j) {
    final mancano = [for (final m in j['mancano'] as List<dynamic>? ?? const []) m as Map<String, dynamic>];
    List<String> quali(bool resi) => [
      for (final m in mancano)
        if ((m['gia_reso'] as bool? ?? false) == resi) m['descrizione'] as String,
    ];
    return Acquisto(
      id: j['id'] as String,
      confermato: j['stato'] == StatoScontrino.confermato.codice,
      nome: Scontrino._testo(j['nome']),
      data: Scontrino._data(j['data']),
      ora: Scontrino._testo(j['ora']),
      numero: Scontrino._testo(j['numero']),
      totale: j['totale'] as int?,
      sicuro: j['sicuro'] as bool? ?? false,
      perChe: PerChe.values.asNameMap()[j['perche']],
      progetto: j['progetto'] as String?,
      rese: [for (final r in j['righe'] as List<dynamic>? ?? const []) RigaResa.daJson(r as Map<String, dynamic>)],
      nonCiSono: quali(false),
      giaResi: quali(true),
    );
  }

  final String id;

  /// Falso se aspetta ancora di essere controllato: prima va confermato.
  final bool confermato;
  final String? nome, ora, numero;
  final DateTime? data;
  final int? totale;

  /// Vero se è proprio lui, e come si sa.
  final bool sicuro;
  final PerChe? perChe;

  /// L'id del progetto dove sta quello che si è reso. Null se non ce l'ha, o se sono due.
  final String? progetto;

  /// I suoi articoli scritti sul reso.
  final List<RigaResa> rese;

  /// Quanti pezzi di ognuno, in millesimi.
  Map<int, int> get righe => {for (final r in rese) r.riga: r.quantita};

  /// Quello che c'è scritto sul reso e qui no, o risulta già reso.
  final List<String> nonCiSono, giaResi;
}

/// Una spesa dello stesso negozio dove può stare quello che si è reso, se il suo scontrino non si trova.
@immutable
class SpesaPossibile {
  const SpesaPossibile({
    required this.id,
    required this.data,
    required this.descrizione,
    required this.importo,
    this.progetto,
    this.scontrino,
  });

  factory SpesaPossibile.daJson(Map<String, dynamic> j) => SpesaPossibile(
    id: j['id'] as String,
    data: daIso(j['data'] as String),
    descrizione: j['descrizione'] as String,
    importo: j['importo'] as int,
    progetto: j['progetto'] as String?,
    scontrino: j['scontrino'] as String?,
  );

  final String id, descrizione;
  final DateTime data;
  final int importo;

  /// L'id del progetto, e quello dello scontrino se ne ha uno.
  final String? progetto, scontrino;
}

/// Quello che si sa dello scontrino che il negozio dà quando si rende qualcosa.
@immutable
class Reso {
  const Reso({
    this.segnato,
    this.acquisti = const [],
    this.spese = const [],
    this.dataOriginale,
    this.cassaOriginale,
    this.numeroOriginale,
  });

  factory Reso.daJson(Map<String, dynamic> j) {
    final stampato = j['stampato'] as Map<String, dynamic>? ?? const {};
    List<T> elenco<T>(String chiave, T Function(Map<String, dynamic>) leggi) => [
      for (final x in j[chiave] as List<dynamic>? ?? const []) leggi(x as Map<String, dynamic>),
    ];
    return Reso(
      segnato: j['segnato'] as String?,
      acquisti: elenco('acquisti', Acquisto.daJson),
      spese: elenco('spese', SpesaPossibile.daJson),
      dataOriginale: Scontrino._data(stampato['data']),
      cassaOriginale: Scontrino._testo(stampato['cassa']),
      numeroOriginale: Scontrino._testo(stampato['numero']),
    );
  }

  /// L'id dello scontrino d'acquisto dove è già segnato.
  final String? segnato;

  /// Quelli da cui può venire, dal più probabile.
  final List<Acquisto> acquisti;

  /// Le spese dello stesso negozio dove può stare, se non è nessuno di quelli.
  final List<SpesaPossibile> spese;

  /// Che cosa dice il reso del suo scontrino originale: il giorno, la cassa e il numero, se sono stampati.
  final DateTime? dataOriginale;
  final String? cassaOriginale, numeroOriginale;
}

/// Una volta che si è reso qualcosa di uno scontrino.
@immutable
class ResoFatto {
  const ResoFatto({
    required this.data,
    required this.importo,
    required this.spese,
    this.righe = const {},
    this.foto = const [],
  });

  factory ResoFatto.daJson(Map<String, dynamic> j) => ResoFatto(
    data: daIso(j['data'] as String),
    importo: j['importo'] as int,
    spese: [for (final s in j['spese'] as List<dynamic>) s as String],
    righe: {
      for (final r in j['righe'] as List<dynamic>? ?? const [])
        (r as Map<String, dynamic>)['riga'] as int: r['quantita'] as int,
    },
    foto: [for (final f in j['foto'] as List<dynamic>? ?? const []) f as String],
  );

  final DateTime data;

  /// Quanto è tornato indietro, senza il meno.
  final int importo;

  /// Gli id dei rimborsi che ne sono nati: due, se lo scontrino è diviso tra due progetti.
  final List<String> spese;

  /// Quanti pezzi di ogni articolo, in millesimi. Vuoto se non si è detto quali.
  final Map<int, int> righe;

  /// Gli id delle foto dello scontrino del reso, che sono anche tra i documenti.
  final List<String> foto;
}

/// Il codice a barre stampato in fondo allo scontrino, da ridisegnare per la cassa.
@immutable
class InFondo {
  const InFondo({required this.moduli, required this.testo});

  factory InFondo.daJson(Map<String, dynamic> j) => InFondo(moduli: j['moduli'] as String, testo: j['testo'] as String);

  /// Le sue righe da sinistra, larghe uguali: 1 nera, 0 bianca.
  final String moduli;

  /// Quello che si scrive sotto.
  final String testo;
}

@immutable
class VoceIva {
  const VoceIva({required this.aliquota, this.imponibile, this.imposta});

  factory VoceIva.daJson(Map<String, dynamic> j) =>
      VoceIva(aliquota: '${j['aliquota']}', imponibile: j['imponibile'] as int?, imposta: j['imposta'] as int?);

  /// «22», «10», oppure un codice come «N2».
  final String aliquota;
  final int? imponibile, imposta;

  /// «22%», «N2»
  String get detta => RegExp(r'^\d').hasMatch(aliquota) ? '$aliquota%' : aliquota;

  Map<String, dynamic> toJson() => {'aliquota': aliquota, 'imponibile': imponibile, 'imposta': imposta};
}

/// Una riga dello scontrino. Le quantità sono in millesimi: 2000 sono due pezzi, 1500 un chilo e mezzo.
@immutable
class Articolo {
  const Articolo({
    required this.riga,
    required this.descrizione,
    this.quantita = 1000,
    this.prezzo,
    this.sconto = 0,
    required this.importo,
    this.iva,
    this.codice,
    this.resi = 0,
    this.dubbio,
    this.parte = 0,
  });

  /// [parti] sono gli id delle spese dello scontrino, nell'ordine in cui si mostrano.
  factory Articolo.daJson(Map<String, dynamic> j, [List<String> parti = const []]) => Articolo(
    riga: j['riga'] as int,
    descrizione: j['descrizione'] as String? ?? '',
    quantita: j['quantita'] as int? ?? 1000,
    prezzo: j['prezzo'] as int?,
    sconto: j['sconto'] as int? ?? 0,
    importo: j['importo'] as int? ?? 0,
    iva: j['iva'] as String?,
    codice: j['codice'] as String?,
    resi: j['resi'] as int? ?? 0,
    dubbio: j['dubbio'] as String?,
    parte: switch (parti.indexOf(j['spesa'] as String? ?? '')) {
      < 0 => 0,
      final i => i,
    },
  );

  /// Il suo posto nello scontrino, che è anche il suo nome: non cambia correggendolo.
  final int riga;
  final String descrizione;
  final int quantita;

  /// Di uno.
  final int? prezzo;
  final int sconto;

  /// Di tutta la riga, già scontato.
  final int importo;
  final String? iva;

  /// Le cifre del suo codice a barre, se erano stampate.
  final String? codice;

  /// Quanti ne sono già stati resi, in millesimi.
  final int resi;

  /// Perché si legge male, o null.
  final String? dubbio;

  /// In quale delle due parti sta, se lo scontrino è diviso.
  final int parte;

  /// Quanti se ne possono ancora rendere. Della riga di uno sconto niente.
  int get restano => importo > 0 && quantita > resi ? quantita - resi : 0;

  Articolo con({
    String? descrizione,
    int? quantita,
    int? prezzo,
    int? sconto,
    int? importo,
    String? Function()? dubbio,
    int? parte,
  }) => Articolo(
    riga: riga,
    descrizione: descrizione ?? this.descrizione,
    quantita: quantita ?? this.quantita,
    prezzo: prezzo ?? this.prezzo,
    sconto: sconto ?? this.sconto,
    importo: importo ?? this.importo,
    iva: iva,
    codice: codice,
    resi: resi,
    dubbio: dubbio == null ? this.dubbio : dubbio(),
    parte: parte ?? this.parte,
  );

  /// Quello che si manda con la conferma.
  Map<String, dynamic> corpo() => {
    'riga': riga,
    'descrizione': descrizione,
    'quantita': quantita,
    'prezzo': prezzo,
    'sconto': sconto,
    'importo': importo,
    'iva': iva,
    'codice': codice,
    'parte': parte,
  };
}

@immutable
class FotoScontrino {
  const FotoScontrino(this.id, this.tipo);

  factory FotoScontrino.daJson(Map<String, dynamic> j) => FotoScontrino(j['id'] as String, j['tipo'] as String);

  final String id, tipo;

  bool get pdf => tipo == 'application/pdf';
}

/// Che cosa dichiara il negozio a chi ci ripensa, letto sul suo sito. Senza [giorni] non ne dà, o decide caso per caso: lo dice
/// la [frase].
@immutable
class Termine {
  const Termine({required this.negozio, this.giorni, required this.frase});

  factory Termine.daJson(Map<String, dynamic> j) =>
      Termine(negozio: j['negozio'] as String, giorni: j['giorni'] as int?, frase: j['frase'] as String);

  final String negozio, frase;
  final int? giorni;
}

/// Quello che non si sa è null: negli scontrini letti male, o da compilare, può mancare tutto.
@immutable
class Scontrino {
  const Scontrino({
    required this.id,
    this.stato = StatoScontrino.letto,
    this.lettura = Lettura.ai,
    this.errore,
    this.modificato = 0,
    this.nome,
    this.indirizzo,
    this.partitaIva,
    this.matricola,
    this.data,
    this.ora,
    this.numero,
    this.totale,
    this.pagamento,
    this.transazione,
    this.iva = const [],
    this.codiceFiscale,
    this.codiceLotteria,
    this.progetto,
    this.categoria,
    this.ambito,
    this.detrazione = false,
    this.nota = '',
    this.giorniReso,
    this.resoEntro,
    this.resoChiuso = false,
    this.termine,
    this.legge,
    this.articoli = const [],
    this.foto = const [],
    this.documenti = const [],
    this.controlli = const [],
    this.barre,
    this.reso,
    this.resi = const [],
    this.spese = const [],
  });

  factory Scontrino.daJson(Map<String, dynamic> j) {
    List<T> elenco<T>(String chiave, T Function(Map<String, dynamic>) leggi) => [
      for (final x in j[chiave] as List<dynamic>? ?? const []) leggi(x as Map<String, dynamic>),
    ];
    final spese = elenco('spese', Spesa.daJson);
    final parti = [
      for (final s in spese)
        if (s.rimborsoDi == null) s.id,
    ];
    return Scontrino(
      id: j['id'] as String,
      stato: StatoScontrino.da(j['stato']) ?? StatoScontrino.letto,
      lettura: Lettura.values.asNameMap()[j['lettura']] ?? Lettura.ai,
      errore: _testo(j['errore']),
      modificato: j['modificato'] as int? ?? 0,
      nome: _testo(j['nome']),
      indirizzo: _testo(j['indirizzo']),
      partitaIva: _testo(j['partita_iva']),
      matricola: _testo(j['matricola']),
      data: _data(j['data']),
      ora: _testo(j['ora']),
      numero: _testo(j['numero']),
      totale: j['totale'] as int?,
      pagamento: Pagamento.values.asNameMap()[j['pagamento']],
      transazione: _testo(j['transazione']),
      iva: elenco('iva', VoceIva.daJson),
      codiceFiscale: _testo(j['codice_fiscale']),
      codiceLotteria: _testo(j['codice_lotteria']),
      progetto: j['progetto'] as String?,
      categoria: j['categoria'] as String?,
      ambito: Ambito.values.asNameMap()[j['ambito']],
      detrazione: j['detrazione'] as bool? ?? false,
      nota: j['nota'] as String? ?? '',
      giorniReso: j['giorni_reso'] as int?,
      resoEntro: _data(j['reso_entro']),
      resoChiuso: j['reso_chiuso'] as bool? ?? false,
      termine: j['termine'] is Map<String, dynamic> ? Termine.daJson(j['termine'] as Map<String, dynamic>) : null,
      legge: _data(j['legge']),
      articoli: elenco('articoli', (a) => Articolo.daJson(a, parti)),
      foto: elenco('foto', FotoScontrino.daJson),
      documenti: elenco('documenti', Documento.daJson),
      controlli: elenco('controlli', Controllo.daJson),
      barre: j['barre'] is Map<String, dynamic> ? InFondo.daJson(j['barre'] as Map<String, dynamic>) : null,
      reso: j['reso'] is Map<String, dynamic> ? Reso.daJson(j['reso'] as Map<String, dynamic>) : null,
      // Uno messo da parte sul telefono da una versione di prima non li ha: si sa solo quanto è tornato indietro, e quando
      resi: j['resi'] is List<dynamic>
          ? elenco('resi', ResoFatto.daJson)
          : [
              for (final s in spese.reversed)
                if (s.rimborsoDi != null) ResoFatto(data: s.data, importo: -s.importo, spese: [s.id]),
            ],
      spese: spese,
    );
  }

  final String id;
  final StatoScontrino stato;
  final Lettura lettura;

  /// Perché la lettura non è riuscita, con la frase del server.
  final String? errore;
  final int modificato;

  /// Il negozio, com'è scritto sullo scontrino.
  final String? nome;
  final String? indirizzo, partitaIva, matricola;
  final DateTime? data;

  /// «11:42»
  final String? ora;

  /// Chiusura e progressivo: «0412-0087».
  final String? numero;
  final int? totale;
  final Pagamento? pagamento;

  /// I codici stampati sulla ricevuta della carta, ognuno con la sua sigla: «AUT 123456, STAN 000123». Per un reso certi negozi
  /// vogliono anche questi.
  final String? transazione;
  final List<VoceIva> iva;
  final String? codiceFiscale, codiceLotteria;
  final String? progetto, categoria;
  final Ambito? ambito;
  final bool detrazione;
  final String nota;

  /// Quanti giorni ci sono per il reso. 0: non si può rendere. Null: non lo sa ancora nessuno.
  final int? giorniReso;

  /// L'ultimo giorno per il reso, e vero se si è detto «Lascia stare».
  final DateTime? resoEntro;
  final bool resoChiuso;

  /// Se il negozio è tra quelli di cui si conoscono le regole, le sue.
  final Termine? termine;

  /// Fino a quando il negozio risponde dei difetti: due anni, per legge.
  final DateTime? legge;

  final List<Articolo> articoli;
  final List<FotoScontrino> foto;

  /// Quelli aggiunti alle sue spese.
  final List<Documento> documenti;
  final List<Controllo> controlli;

  /// Il codice a barre che c'è in fondo, se nella foto si vede: con quello la cassa lo ritrova.
  final InFondo? barre;

  /// Se non è un acquisto ma lo scontrino di un reso, di che cosa.
  final Reso? reso;

  /// Quello che si è reso, una volta per volta, dalla prima.
  final List<ResoFatto> resi;

  /// Quelle nate da qui, rimborsi compresi. Vuoto finché non è confermato.
  final List<Spesa> spese;

  /// Le spese e i rimborsi, separati: una spesa per progetto, un rimborso per ogni reso.
  Iterable<Spesa> get spesePiene => spese.where((s) => s.rimborsoDi == null);
  Iterable<Spesa> get rimborsi => spese.where((s) => s.rimborsoDi != null);

  /// Quanto è costato davvero, tolti i rimborsi.
  int get netto => spese.isEmpty ? totale ?? 0 : spese.fold(0, (somma, s) => somma + s.importo);

  Controllo? controllo(String chiave) => controlli.where((c) => c.chiave == chiave).firstOrNull;

  /// Lo stesso scontrino, corretto. Quello che si può anche togliere passa da una funzione: `nome: () => null`.
  Scontrino con({
    String? Function()? nome,
    String? Function()? indirizzo,
    String? Function()? partitaIva,
    String? Function()? matricola,
    DateTime? Function()? data,
    String? Function()? ora,
    String? Function()? numero,
    int? Function()? totale,
    Pagamento? Function()? pagamento,
    String? Function()? transazione,
    List<VoceIva>? iva,
    String? Function()? codiceFiscale,
    String? Function()? codiceLotteria,
    String? Function()? categoria,
    Ambito? Function()? ambito,
    bool? detrazione,
    String? nota,
    int? Function()? giorniReso,
    List<Articolo>? articoli,
  }) => Scontrino(
    id: id,
    stato: stato,
    lettura: lettura,
    errore: errore,
    modificato: modificato,
    nome: nome == null ? this.nome : nome(),
    indirizzo: indirizzo == null ? this.indirizzo : indirizzo(),
    partitaIva: partitaIva == null ? this.partitaIva : partitaIva(),
    matricola: matricola == null ? this.matricola : matricola(),
    data: data == null ? this.data : data(),
    ora: ora == null ? this.ora : ora(),
    numero: numero == null ? this.numero : numero(),
    totale: totale == null ? this.totale : totale(),
    pagamento: pagamento == null ? this.pagamento : pagamento(),
    transazione: transazione == null ? this.transazione : transazione(),
    iva: iva ?? this.iva,
    codiceFiscale: codiceFiscale == null ? this.codiceFiscale : codiceFiscale(),
    codiceLotteria: codiceLotteria == null ? this.codiceLotteria : codiceLotteria(),
    progetto: progetto,
    categoria: categoria == null ? this.categoria : categoria(),
    ambito: ambito == null ? this.ambito : ambito(),
    detrazione: detrazione ?? this.detrazione,
    nota: nota ?? this.nota,
    giorniReso: giorniReso == null ? this.giorniReso : giorniReso(),
    resoEntro: resoEntro,
    resoChiuso: resoChiuso,
    termine: termine,
    legge: legge,
    articoli: articoli ?? this.articoli,
    foto: foto,
    documenti: documenti,
    controlli: controlli,
    barre: barre,
    reso: reso,
    resi: resi,
    spese: spese,
  );

  static String? _testo(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
  static DateTime? _data(Object? v) => v is String ? daIso(v) : null;
}
