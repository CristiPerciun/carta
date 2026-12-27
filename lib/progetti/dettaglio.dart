import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';
import '../spese/archivio.dart';
import '../spese/coda.dart';
import '../spese/spesa.dart';
import 'progetto.dart';

/// Uno scontrino del progetto con qualcosa che si può ancora rendere.
@immutable
class DaRendere {
  const DaRendere({required this.scontrino, required this.titolo, this.negozio = '', required this.entro});

  factory DaRendere.daJson(Map<String, dynamic> j) => DaRendere(
    scontrino: j['scontrino'] as String,
    titolo: j['titolo'] as String,
    negozio: j['negozio'] as String? ?? '',
    entro: daIso(j['entro'] as String),
  );

  /// L'id dello scontrino.
  final String scontrino;
  final String titolo, negozio;

  /// L'ultimo giorno utile.
  final DateTime entro;
}

/// Un file attaccato a una spesa. [genere]: «fattura», «bonifico», «altro».
@immutable
class Documento {
  const Documento({required this.id, required this.genere, required this.nome});

  factory Documento.daJson(Map<String, dynamic> j) =>
      Documento(id: j['id'] as String, genere: j['genere'] as String, nome: j['nome'] as String? ?? '');

  final String id, genere, nome;
}

/// Una spesa in detrazione, con i documenti che ha e quelli che le mancano.
@immutable
class SpesaDetraibile {
  const SpesaDetraibile({
    required this.spesa,
    required this.descrizione,
    required this.data,
    required this.pagamento,
    this.presenti = const [],
    this.mancano = const [],
  });

  factory SpesaDetraibile.daJson(Map<String, dynamic> j) => SpesaDetraibile(
    spesa: j['spesa'] as String,
    descrizione: j['descrizione'] as String,
    data: daIso(j['data'] as String),
    pagamento: Pagamento.values.byName(j['pagamento'] as String),
    presenti: [for (final d in j['presenti'] as List<dynamic>) Documento.daJson(d as Map<String, dynamic>)],
    mancano: [for (final m in j['mancano'] as List<dynamic>) m as String],
  );

  /// L'id della spesa.
  final String spesa;
  final String descrizione;
  final DateTime data;
  final Pagamento pagamento;
  final List<Documento> presenti;

  /// «fattura», «bonifico»: il secondo vuol dire la prova del pagamento, qualunque sia.
  final List<String> mancano;
}

/// La pagina di un progetto, come la dà GET /progetti/{id}.
@immutable
class DettaglioProgetto {
  const DettaglioProgetto({
    required this.progetto,
    this.spese = const [],
    this.resi = const [],
    this.documenti = const [],
  });

  factory DettaglioProgetto.daJson(Map<String, dynamic> j) => DettaglioProgetto(
    progetto: Progetto.daJson(j['progetto'] as Map<String, dynamic>),
    spese: [for (final s in j['spese'] as List<dynamic>) Spesa.daJson(s as Map<String, dynamic>)],
    resi: [for (final r in j['resi'] as List<dynamic>) DaRendere.daJson(r as Map<String, dynamic>)],
    documenti: [for (final d in j['documenti'] as List<dynamic>) SpesaDetraibile.daJson(d as Map<String, dynamic>)],
  );

  final Progetto progetto;

  /// Di tutti gli anni, dalla più recente, rimborsi compresi.
  final List<Spesa> spese;

  /// Dal più vicino a finire.
  final List<DaRendere> resi;
  final List<SpesaDetraibile> documenti;

  /// Questa pagina dopo le operazioni di [coda]. Le spese ci sono tutte, quindi lo speso è la loro somma e applicare due
  /// volte la stessa operazione è come una. [note] sono le altre spese che si conoscono: servono per i rimborsi di una
  /// spesa che arriva da un altro progetto.
  DettaglioProgetto con(List<Operazione> coda, [Iterable<Spesa> note = const []]) {
    final dopo = effetti(coda, [...note, ...spese]).fold(spese, _conSpesa);
    return DettaglioProgetto(
      progetto: progetto.con(speso: dopo.fold(0, (somma, s) => somma! + s.importo), spese: dopo.length),
      spese: dopo,
      resi: resi,
      documenti: [
        for (final d in documenti)
          if (dopo.any((s) => s.id == d.spesa && s.detrazione)) d,
      ],
    );
  }

  /// La spesa al suo posto, spostata se ha cambiato giorno, o via se è stata tolta o portata altrove: come nel mese.
  List<Spesa> _conSpesa(List<Spesa> spese, Operazione o) {
    final dopo = o.dopo, qui = spese.indexWhere((s) => s.id == o.id);
    // Corretta altrove dopo di qui: il server terrà quella
    if (dopo != null && qui >= 0 && spese[qui].modificata > dopo.modificata) return spese;
    final nuove = [
      for (final s in spese)
        if (s.id != o.id) s,
    ];
    if (dopo != null && dopo.progetto == progetto.id) {
      final posto = qui >= 0 && spese[qui].data == dopo.data
          ? qui
          : nuove.indexWhere((s) => !s.data.isAfter(dopo.data));
      nuove.insert(posto < 0 ? nuove.length : posto, dopo);
    }
    return nuove;
  }
}

/// Lo speso di tutti i progetti insieme, anno per anno, come lo dà GET /progetti.
@immutable
class SpesoPerAnno {
  const SpesoPerAnno({required this.anni, required this.progetti});

  factory SpesoPerAnno.daJson(Map<String, dynamic> j) => SpesoPerAnno(
    anni: {
      for (final a in (j['anni'] as List<dynamic>).cast<Map<String, dynamic>>()) a['anno'] as int: a['speso'] as int,
    },
    progetti: {
      for (final p in (j['progetti'] as List<dynamic>).cast<Map<String, dynamic>>())
        p['id'] as String: p['speso'] as int,
    },
  );

  final Map<int, int> anni;

  /// Lo speso di ogni progetto quando sono stati letti gli anni.
  final Map<String, int> progetti;

  /// Gli anni con quello che è in coda, dal più vecchio. Null se intanto l'avvio ha contato altro: qui ci sono solo somme, e aggiungerci una
  /// spesa che c'è già, o dimenticarne una, darebbe anni che non fanno il totale.
  Map<int, int>? con(Ricordo ricordo) {
    final adesso = {for (final p in ricordo.avvio?.progetti ?? const <Progetto>[]) p.id: p.speso};
    if (!mapEquals(adesso, progetti)) return null;
    final somme = {...anni};
    void conta(Spesa? s, int segno) {
      if (s == null || !progetti.containsKey(s.progetto)) return;
      somme.update(s.data.year, (n) => n + segno * s.importo, ifAbsent: () => segno * s.importo);
    }

    for (final o in effetti(ricordo.coda, ricordo.note)) {
      conta(o.nuova ? null : o.prima, -1);
      conta(o.dopo, 1);
    }
    return {for (final anno in somme.keys.toList()..sort()) anno: somme[anno]!};
  }
}
