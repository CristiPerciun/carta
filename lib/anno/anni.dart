// Gli anni: quanto si è speso in ognuno e per che cosa. Le somme le fa il server, che le spese ce le ha tutte; qui si aggiungono
// quelle non ancora partite, e i confronti.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../spese/archivio.dart';
import '../spese/coda.dart';
import '../spese/ricordato.dart';
import '../spese/spesa.dart';

// ---------------------------------------------------------------------- quello che dice il server

/// Lo speso di un anno, in centesimi. Ogni spesa conta una volta sola: tra i progetti, se è di uno, o nella sua categoria.
@immutable
class SpesoAnno {
  const SpesoAnno(this.anno, {this.progetti = 0, this.categorie = const {}});

  factory SpesoAnno.daJson(Map<String, dynamic> j) => SpesoAnno(
    j['anno'] as int,
    progetti: j['progetti'] as int,
    categorie: (j['categorie'] as Map<String, dynamic>).cast<String, int>(),
  );

  final int anno, progetti;
  final Map<String, int> categorie;

  int get senzaProgetti => categorie.values.fold(0, (somma, n) => somma + n);
  int get totale => progetti + senzaProgetti;

  /// Con [s] in più, o in meno se [segno] è −1.
  SpesoAnno con(Spesa s, int segno) => s.progetto != null
      ? SpesoAnno(anno, progetti: progetti + segno * s.importo, categorie: categorie)
      : SpesoAnno(
          anno,
          progetti: progetti,
          categorie: {...categorie, s.categoria: (categorie[s.categoria] ?? 0) + segno * s.importo},
        );

  /// Quello che è di una categoria che non c'è tra le [note] va con «Altro».
  SpesoAnno conLeSole(Set<String> note) {
    final sue = <String, int>{};
    for (final MapEntry(key: id, value: n) in categorie.entries) {
      sue.update(note.contains(id) ? id : Categoria.senza, (m) => m + n, ifAbsent: () => n);
    }
    return SpesoAnno(anno, progetti: progetti, categorie: sue);
  }
}

/// Gli anni come li dà GET /anni.
@immutable
class AnniLetti {
  const AnniLetti({this.dal, this.anni = const [], required this.finora, required this.mese, required this.giorno});

  factory AnniLetti.daJson(Map<String, dynamic> j) {
    final finora = j['finora'] as Map<String, dynamic>;
    return AnniLetti(
      dal: j['dal'] == null ? null : daIso(j['dal'] as String),
      anni: [for (final a in j['anni'] as List<dynamic>) SpesoAnno.daJson(a as Map<String, dynamic>)],
      finora: SpesoAnno.daJson(finora),
      mese: finora['mese'] as int,
      giorno: finora['giorno'] as int,
    );
  }

  /// Il giorno della prima spesa di tutte.
  final DateTime? dal;

  /// Dal più vecchio, solo quelli con delle spese.
  final List<SpesoAnno> anni;

  /// L'anno prima di quello in corso, fino a questo [giorno] di questo [mese].
  final SpesoAnno finora;
  final int mese, giorno;

  /// Con quello che cambiano le [operazioni]. Qui ci sono solo somme: ognuna va contata una volta.
  AnniLetti con(List<Operazione> operazioni) {
    if (operazioni.isEmpty) return this;
    final suoi = {for (final a in anni) a.anno: a};
    var finora = this.finora, dal = this.dal;
    void conta(Spesa? s, int segno) {
      if (s == null) return;
      final d = s.data;
      suoi[d.year] = (suoi[d.year] ?? SpesoAnno(d.year)).con(s, segno);
      final giaPassata = d.month < mese || d.month == mese && d.day <= giorno;
      if (d.year == finora.anno && giaPassata) finora = finora.con(s, segno);
      if (segno > 0 && (dal == null || d.isBefore(dal!))) dal = d;
    }

    for (final o in operazioni) {
      conta(o.nuova ? null : o.prima, -1);
      conta(o.dopo, 1);
    }
    return AnniLetti(
      dal: dal,
      anni: [for (final anno in suoi.keys.toList()..sort()) suoi[anno]!],
      finora: finora,
      mese: mese,
      giorno: giorno,
    );
  }
}

class _Anni extends RicordatoConCoda<AnniLetti> {
  @override
  String get percorso => '/anni';

  @override
  AnniLetti capisci(Map<String, dynamic> risposta) => AnniLetti.daJson(risposta);

  @override
  AnniLetti conSpese(AnniLetti dati, List<Operazione> arrivate) =>
      dati.con(effetti(arrivate, ref.read(ricordoProvider).note));
}

final _anniProvider = AsyncNotifierProvider.autoDispose<_Anni, Letto<AnniLetti>>(_Anni.new, retry: (_, _) => null);

// ---------------------------------------------------------------------- quello che si mostra

/// Una categoria anno per anno, o i progetti tutti insieme.
@immutable
class Storia {
  const Storia({this.categoria, required this.nome, required this.anni});

  /// Null per i progetti.
  final String? categoria;
  final String nome;

  /// Lo speso, un anno dopo l'altro come in [VistaAnni.anni].
  final List<int> anni;
}

/// Gli anni pronti da mostrare. Contano anche le spese non ancora partite.
@immutable
class VistaAnni {
  const VistaAnni._({
    required this.anni,
    required this.storie,
    required this.cominciaA,
    required this._finora,
    required this._oggi,
    this.quando,
    this.vecchia = false,
  });

  factory VistaAnni.di(
    AnniLetti letti, {
    required List<Categoria> categorie,
    required DateTime oggi,
    DateTime? quando,
    bool vecchia = false,
  }) {
    final note = {for (final c in categorie) c.id};
    final suoi = {for (final a in letti.anni) a.anno: a.conLeSole(note)};
    // Un anno senza spese in mezzo agli altri si vede vuoto: se no due colonne vicine sembrerebbero due anni di fila
    final anni = [
      if (letti.anni.isNotEmpty)
        for (var anno = letti.anni.first.anno; anno <= letti.anni.last.anno; anno++) suoi[anno] ?? SpesoAnno(anno),
    ];
    final storie = [
      for (final c in categorie)
        Storia(categoria: c.id, nome: c.nome, anni: [for (final a in anni) a.categorie[c.id] ?? 0]),
      if (!note.contains(Categoria.senza))
        Storia(
          categoria: Categoria.senza,
          nome: 'Altro',
          anni: [for (final a in anni) a.categorie[Categoria.senza] ?? 0],
        ),
    ].where((s) => s.anni.any((n) => n != 0)).toList();
    // Prima le più grandi degli ultimi due anni: a gennaio quello appena cominciato non dice ancora niente. «Altro» in fondo. A pari
    // importo restano nell'ordine delle categorie, e l'ordine è lo stesso per tutti gli anni: cambiandolo le righe non saltano
    int peso(Storia s) => s.anni.skip(anni.length - 2).fold(0, (somma, n) => somma + n);
    final posto = {for (final (i, s) in storie.indexed) s: i};
    storie.sort((a, b) {
      final altro = (a.categoria == Categoria.senza ? 1 : 0) - (b.categoria == Categoria.senza ? 1 : 0);
      if (altro != 0) return altro;
      return peso(a) != peso(b) ? peso(b) - peso(a) : posto[a]! - posto[b]!;
    });
    return VistaAnni._(
      anni: anni,
      storie: [
        ...storie,
        if (anni.any((a) => a.progetti != 0)) Storia(nome: 'Progetti', anni: [for (final a in anni) a.progetti]),
      ],
      cominciaA: letti.dal == null || letti.dal!.month == 1 ? null : letti.dal!.month,
      finora: letti.finora.conLeSole(note),
      oggi: oggi,
      quando: quando,
      vecchia: vecchia,
    );
  }

  /// Uno dopo l'altro, dal più vecchio, senza saltarne.
  final List<SpesoAnno> anni;
  final List<Storia> storie;

  /// Il mese in cui comincia il primo anno, se non è gennaio.
  final int? cominciaA;
  final SpesoAnno _finora;
  final DateTime _oggi;

  /// Quando il server ha dato questi dati, e vero se adesso non risponde e questi sono gli ultimi visti.
  final DateTime? quando;
  final bool vecchia;

  /// Il posto di [anno] tra gli [anni]; se non c'è, l'ultimo.
  int posto(int? anno) {
    final i = anni.indexWhere((a) => a.anno == anno);
    return i < 0 ? anni.length - 1 : i;
  }

  bool inCorso(int i) => anni[i].anno == _oggi.year;

  /// Quanto in più dell'anno prima, senza i progetti; negativo se è meno. Null se non si può dire: vedi [_confronta].
  int? differenza(int i) => _confronta(i, (a) => a.senzaProgetti);

  int? differenzaDi(Storia s, int i) =>
      _confronta(i, (a) => s.categoria == null ? a.progetti : a.categorie[s.categoria] ?? 0);

  /// L'anno in corso si confronta con quello scorso fino a oggi, se no sembrerebbe sempre migliore. Con un anno cominciato a metà
  /// non ci si confronta, e nemmeno se il server parlava di un altro anno: sono dati di prima di Capodanno.
  int? _confronta(int i, int Function(SpesoAnno a) quanto) {
    if (i == 0 || i == 1 && cominciaA != null) return null;
    if (inCorso(i) && _finora.anno != anni[i].anno - 1) return null;
    return quanto(anni[i]) - quanto(inCorso(i) ? _finora : anni[i - 1]);
  }
}

/// Subito gli anni ricordati sul telefono, poi quelli del server. Errore (ErroreRete) solo se non c'è niente da mostrare.
final vistaAnniProvider = Provider.autoDispose<AsyncValue<VistaAnni>>((ref) {
  final letto = ref.watch(_anniProvider), ricordo = ref.watch(ricordoProvider);
  // Senza la coda la pagina direbbe meno di quello che si è scritto, e senza le categorie sarebbe tutto «Altro»
  if (!ricordo.letto || ricordo.avvio == null && ricordo.erroreAvvio == null) return const AsyncLoading();
  final errore = letto.error;
  if (letto.value case final l?) {
    return AsyncData(
      VistaAnni.di(
        l.dati.con(effetti(ricordo.coda, ricordo.note)),
        categorie: ricordo.avvio?.categorie ?? const [],
        oggi: ref.watch(oggiProvider),
        quando: l.quando,
        vecchia: errore != null || ricordo.erroreAvvio != null,
      ),
    );
  }
  return errore == null || letto.isLoading ? const AsyncLoading() : AsyncError(errore, StackTrace.empty);
});

// ---------------------------------------------------------------------- una categoria in un anno

typedef QualeCategoria = ({int anno, String id});

class _SpeseCategoria extends RicordatoConCoda<List<Spesa>> {
  _SpeseCategoria(this.quale);

  final QualeCategoria quale;

  @override
  String get percorso => '/anni/${quale.anno}/${quale.id}';

  @override
  List<Spesa> capisci(Map<String, dynamic> risposta) => [
    for (final s in risposta['spese'] as List<dynamic>) Spesa.daJson(s as Map<String, dynamic>),
  ];

  @override
  List<Spesa> conSpese(List<Spesa> dati, List<Operazione> arrivate) => _con(quale, dati, arrivate, const []);
}

/// Le [spese] di una categoria dopo le [operazioni]. Quelle di un progetto non sono qui: stanno nella sua pagina.
List<Spesa> _con(QualeCategoria quale, List<Spesa> spese, List<Operazione> operazioni, Iterable<Spesa> note) =>
    effetti(operazioni, [...note, ...spese]).fold(
      spese,
      (spese, o) =>
          conOperazione(spese, o, (s) => s.data.year == quale.anno && s.categoria == quale.id && s.progetto == null),
    );

final _speseCategoriaProvider = AsyncNotifierProvider.autoDispose
    .family<_SpeseCategoria, Letto<List<Spesa>>, QualeCategoria>(_SpeseCategoria.new, retry: (_, _) => null);

/// Le spese di una categoria in un anno, dalla più recente, pronte da mostrare.
typedef VistaCategoria = ({List<Spesa> spese, DateTime quando, bool vecchia});

final vistaCategoriaProvider = Provider.autoDispose.family<AsyncValue<VistaCategoria>, QualeCategoria>((ref, quale) {
  final letto = ref.watch(_speseCategoriaProvider(quale)), ricordo = ref.watch(ricordoProvider);
  if (!ricordo.letto) return const AsyncLoading();
  final errore = letto.error;
  if (letto.value case final l?) {
    return AsyncData((
      spese: _con(quale, l.dati, ricordo.coda, ricordo.note),
      quando: l.quando,
      vecchia: errore != null || ricordo.erroreAvvio != null,
    ));
  }
  return errore == null || letto.isLoading ? const AsyncLoading() : AsyncError(errore, StackTrace.empty);
});

/// Rilegge gli anni dal server, o le spese di una categoria. Non lancia: se non va, la vista lo dice.
final rileggiAnniProvider = Provider<Future<void> Function([QualeCategoria? quale])>(
  (ref) => ([quale]) async {
    await ref.read(rileggiProvider)();
    final letto = quale == null ? ref.read(_anniProvider.future) : ref.read(_speseCategoriaProvider(quale).future);
    await letto.then((_) {}, onError: (_) {});
  },
);
