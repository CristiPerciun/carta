import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/eventi.dart';
import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../spese/archivio.dart';
import '../spese/coda.dart';
import '../spese/spesa.dart';
import 'attesa.dart';

/// Una spesa del mese prima: quanto basta per il confronto.
typedef SpesaPrima = ({String id, DateTime data, int importo, Ambito ambito});

/// Un mese come l'ha dato il server, con le spese che da qui sono arrivate dopo.
@immutable
class MeseLetto {
  const MeseLetto({
    required this.mese,
    this.spese = const [],
    this.prima = const [],
    this.attese = const [],
    this.letto,
  });

  factory MeseLetto.daJson(Map<String, dynamic> j, {DateTime? letto}) => MeseLetto(
    mese: AnnoMese.da(j['mese'] as String),
    spese: [for (final s in j['spese'] as List<dynamic>) Spesa.daJson(s as Map<String, dynamic>)],
    prima: [for (final s in j['prima'] as List<dynamic>) _spesaPrima(s as Map<String, dynamic>)],
    attese: [for (final a in j['attese'] as List<dynamic>) ?Attesa.daJson(a as Map<String, dynamic>)],
    letto: letto ?? (j['letto'] is int ? DateTime.fromMillisecondsSinceEpoch(j['letto'] as int) : null),
  );

  final AnnoMese mese;

  /// Dalla più recente.
  final List<Spesa> spese;

  /// Quelle del mese precedente.
  final List<SpesaPrima> prima;
  final List<Attesa> attese;

  /// Quando l'ha dato il server; null se finora ci sono solo spese scritte qui.
  final DateTime? letto;

  /// Vero se la spesa [id] è qui, o tra quelle del mese precedente.
  bool nomina(String id) => spese.any((s) => s.id == id) || prima.any((s) => s.id == id);

  /// Questo mese dopo [o]: la spesa al suo posto, spostata se ha cambiato giorno, o tolta. Applicarla due volte è come una.
  MeseLetto con(Operazione o) {
    if (!o.vale) return this;
    final dopo = o.dopo, qui = spese.indexWhere((s) => s.id == o.id);
    // Corretta altrove dopo di qui: il server terrà quella
    if (dopo != null && qui >= 0 && spese[qui].modificata > dopo.modificata) return this;

    final nuove = [
      for (final s in spese)
        if (s.id != o.id) s,
    ];
    if (dopo != null && mese.contiene(dopo.data)) {
      // in cima al suo giorno, dove il server mette l'ultima arrivata; se il giorno è lo stesso non si muove
      final posto = qui >= 0 && spese[qui].data == dopo.data
          ? qui
          : nuove.indexWhere((s) => !s.data.isAfter(dopo.data));
      nuove.insert(posto < 0 ? nuove.length : posto, dopo);
    }
    return MeseLetto(
      mese: mese,
      spese: nuove,
      prima: [
        for (final s in prima)
          if (s.id != o.id) s,
        if (dopo != null && mese.prima.contiene(dopo.data))
          (id: dopo.id, data: dopo.data, importo: dopo.importo, ambito: dopo.ambito),
      ],
      attese: attese,
      letto: letto,
    );
  }

  Map<String, dynamic> toJson() => {
    'mese': '$mese',
    'spese': spese,
    'prima': [
      for (final s in prima) {'id': s.id, 'data': iso(s.data), 'importo': s.importo, 'ambito': s.ambito.name},
    ],
    'attese': attese,
    'letto': letto?.millisecondsSinceEpoch,
  };

  static SpesaPrima _spesaPrima(Map<String, dynamic> j) => (
    id: j['id'] as String,
    data: daIso(j['data'] as String),
    importo: j['importo'] as int,
    ambito: Ambito.values.byName(j['ambito'] as String),
  );
}

/// Una fetta del mese: una categoria, oppure «Altro» con tutte quelle che restano.
@immutable
class Fetta {
  const Fetta({required this.nome, required this.importo, this.colore = 0, this.categoria});

  final String nome;
  final int importo;

  /// Il posto nella tavolozza: le tre più grandi hanno il loro colore, le altre 0.
  final int colore;

  /// L'id della categoria; null se ne tiene insieme più di una.
  final String? categoria;
}

/// Un mese pronto da mostrare. Conta anche le spese non ancora partite.
@immutable
class VistaMese {
  const VistaMese({
    required this.mese,
    this.spese = const [],
    this.prima = const [],
    this.inPartenza = const {},
    this.totale = 0,
    this.confronto,
    this.stessoGiorno = false,
    this.fette = const [],
    this.attese = const [],
    this.aggiornata,
    this.vecchia = false,
  });

  /// Da quello che ha dato il server e dalla coda ancora da mandare. [note] sono tutte le spese ricordate, anche degli
  /// altri mesi: servono per i rimborsi.
  factory VistaMese.di(
    MeseLetto letto, {
    List<Operazione> coda = const [],
    Iterable<Spesa>? note,
    List<Categoria> categorie = const [],
    required DateTime oggi,
    bool vecchia = false,
  }) {
    final m = effetti(coda, note ?? letto.spese).fold(letto, (m, o) => m.con(o));
    return VistaMese(
      mese: m.mese,
      spese: m.spese,
      prima: m.prima,
      inPartenza: {
        for (final o in coda)
          if (o.dopo != null && m.spese.any((s) => s.id == o.id)) o.id,
      },
      totale: m.spese.fold(0, (somma, s) => somma + s.importo),
      confronto: _confronto(m.mese, m.spese, m.prima, oggi),
      stessoGiorno: m.mese.contiene(oggi),
      fette: fetteDi(m.spese, categorie),
      attese: m.attese,
      aggiornata: m.letto,
      vecchia: vecchia,
    );
  }

  /// Nel mese in corso si confrontano i giorni passati finora: un mese a metà sembrerebbe sempre migliore.
  static int? _confronto(AnnoMese mese, List<Spesa> spese, List<SpesaPrima> prima, DateTime oggi) {
    if (prima.isEmpty) return null;
    final inCorso = mese.contiene(oggi);
    bool finora(DateTime data) => !inCorso || data.day <= oggi.day;
    return spese.where((s) => finora(s.data)).fold(0, (somma, s) => somma + s.importo) -
        prima.where((s) => finora(s.data)).fold(0, (somma, s) => somma + s.importo);
  }

  /// Lo stesso mese con le sole spese di casa, o le sole personali. Con null, tutte.
  VistaMese soloDi(Ambito? ambito, {required DateTime oggi}) {
    if (ambito == null) return this;
    final sue = [
      for (final s in spese)
        if (s.ambito == ambito) s,
    ];
    final sueDiPrima = [
      for (final s in prima)
        if (s.ambito == ambito) s,
    ];
    return VistaMese(
      mese: mese,
      spese: sue,
      prima: sueDiPrima,
      inPartenza: inPartenza,
      totale: sue.fold(0, (somma, s) => somma + s.importo),
      confronto: _confronto(mese, sue, sueDiPrima, oggi),
      stessoGiorno: stessoGiorno,
      attese: attese,
      aggiornata: aggiornata,
      vecchia: vecchia,
    );
  }

  final AnnoMese mese;

  /// Dalla più recente.
  final List<Spesa> spese;

  /// Quelle del mese precedente.
  final List<SpesaPrima> prima;

  /// Gli id di quelle ancora solo sul telefono.
  final Set<String> inPartenza;

  /// In centesimi, rimborsi compresi.
  final int totale;

  /// Quanto in più (o in meno, negativo) del mese prima; null se il mese prima non ha spese.
  final int? confronto;

  /// Vero se il mese è quello in corso: il confronto si ferma allo stesso giorno del mese prima.
  final bool stessoGiorno;

  /// Al massimo quattro, dalla più grande, «Altro» in fondo. Solo importi positivi.
  final List<Fetta> fette;

  /// «Ti aspettano».
  final List<Attesa> attese;

  /// Quando il server ha dato questi dati, e vero se adesso non risponde e questi sono gli ultimi visti.
  final DateTime? aggiornata;
  final bool vecchia;
}

/// La categoria di [s], o «Altro» se non c'è più.
String categoriaNota(Spesa s, List<Categoria> categorie) =>
    categorie.any((c) => c.id == s.categoria) ? s.categoria : Categoria.senza;

/// Le tre categorie più grandi, ognuna con il suo nome, e il resto in «Altro». Se il resto è una categoria sola tiene
/// il suo nome: «Altro» non direbbe niente di più. Con [tutte] ognuna resta per conto suo, e a colori solo quelle tre.
List<Fetta> fetteDi(List<Spesa> spese, List<Categoria> categorie, {bool tutte = false}) {
  final somme = <String, int>{};
  for (final s in spese) {
    somme.update(categoriaNota(s, categorie), (n) => n + s.importo, ifAbsent: () => s.importo);
  }
  final grandi = [
    for (final c in categorie)
      if (c.id != Categoria.senza && (somme[c.id] ?? 0) > 0)
        Fetta(nome: c.nome, importo: somme[c.id]!, colore: c.colore, categoria: c.id),
  ];
  // a pari importo restano nell'ordine delle categorie
  final posto = {for (final (i, f) in grandi.indexed) f: i};
  grandi.sort((a, b) => a.importo != b.importo ? b.importo - a.importo : posto[a]! - posto[b]!);

  final senza = somme[Categoria.senza] ?? 0;
  final resto = [...grandi.skip(3), if (senza > 0) Fetta(nome: 'Altro', importo: senza, categoria: Categoria.senza)];
  return [
    ...grandi.take(3),
    if (tutte)
      for (final f in resto) Fetta(nome: f.nome, importo: f.importo, categoria: f.categoria)
    else if (resto.length == 1)
      resto.single
    else if (resto.length > 1)
      Fetta(nome: 'Altro', importo: resto.fold(0, (somma, f) => somma + f.importo)),
  ];
}

/// Subito il mese ricordato sul telefono, poi quello del server. Errore (ErroreRete) solo se non c'è né l'uno
/// né l'altro.
final vistaMeseProvider = Provider.family<AsyncValue<VistaMese>, AnnoMese>((ref, mese) {
  ref.watch(_guardatoProvider(mese));
  final ricordo = ref.watch(ricordoProvider);
  final errore = ricordo.errori[mese];
  // Le categorie arrivano con l'avvio: senza, le fette sarebbero tutte «Altro»
  if (!ricordo.letto || ricordo.avvio == null && ricordo.erroreAvvio == null) return const AsyncLoading();
  // Un mese mai letto, ma con spese scritte qui: è cominciato senza rete, e quelle spese si devono vedere
  final letto = ricordo.mesi[mese] ?? (ricordo.scrittoIn(mese) ? MeseLetto(mese: mese) : null);
  if (letto != null) {
    return AsyncData(
      VistaMese.di(
        letto,
        coda: ricordo.coda,
        note: ricordo.note,
        categorie: ricordo.avvio?.categorie ?? const [],
        oggi: ref.watch(oggiProvider),
        vecchia: errore != null,
      ),
    );
  }
  return errore == null ? const AsyncLoading() : AsyncError(errore, StackTrace.empty);
});

/// Chi guarda un mese lo fa rileggere, e poi di nuovo ogni volta che si torna sull'app. Se in quel momento non lo guarda
/// nessuno lo si rilegge quando ricompare: Riverpod rifà un provider in pausa solo quando serve di nuovo.
final _guardatoProvider = Provider.family<void, AnnoMese>((ref, mese) {
  ref.watch(_ritorniProvider);
  ref.watch(archivioProvider)?.apri(mese);
});

/// Quante volte si è tornati sull'app, o è tornata la rete.
final _ritorniProvider = NotifierProvider<_Ritorni, int>(_Ritorni.new);

class _Ritorni extends Notifier<int> {
  @override
  int build() {
    final ascolto = ref.watch(risveglioProvider).listen((_) => state++);
    ref.onDispose(ascolto.cancel);
    return 0;
  }
}

/// Rilegge dal server il mese e l'avvio (tirando giù la pagina, o con «Riprova»), e fa partire la coda.
/// Non lancia: se non va, la vista diventa [VistaMese.vecchia].
final aggiornaProvider = Provider<Future<void> Function(AnnoMese mese)>(
  (ref) =>
      (mese) async => ref.read(archivioProvider)?.aggiorna(mese),
);
