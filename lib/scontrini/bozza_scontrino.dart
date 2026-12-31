// Le correzioni a uno scontrino, finché non lo si conferma: quello che si vede in «Controlla» e in «Tutti i dati fiscali».
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/euro.dart';
import '../comune/eventi.dart';
import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../garanzie/garanzia.dart' show siConsuma;
import '../mese/mese.dart';
import '../spese/avvio.dart';
import '../spese/dizionario.dart';
import '../spese/spesa.dart';
import 'conti.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Una delle spese che nasceranno: il suo id, fatto qui, e il progetto.
typedef Parte = ({String spesa, String? progetto});

@immutable
class BozzaScontrino {
  const BozzaScontrino._({
    required this.partenza,
    required this.adesso,
    required this.partiPrima,
    required this.parti,
    required this.diRiserva,
    this.ambitoScelto = false,
    this.aMano = false,
    this.giaScritta,
    this.stessa,
    this.cercando = false,
    this.riguardato,
    this.risposta,
  });

  factory BozzaScontrino.di(Scontrino s, {bool aMano = false}) {
    final piene = s.spesePiene.take(2);
    final parti = <Parte>[
      if (piene.isEmpty) (spesa: nuovoId(), progetto: s.progetto),
      for (final x in piene) (spesa: x.id, progetto: x.progetto),
    ];
    return BozzaScontrino._(
      partenza: s,
      adesso: s,
      partiPrima: parti,
      parti: parti,
      diRiserva: nuovoId(),
      // Letto da nessuno: la lettura è spenta, o ci ha rinunciato
      aMano: aMano || s.stato == StatoScontrino.letto && s.lettura == Lettura.mano,
    );
  }

  /// Com'è sul server, e come lo si sta correggendo. Quello che non si sa e nessuno ha scritto resta null.
  final Scontrino partenza, adesso;

  /// Una, o due se è diviso: ogni articolo dice in quale sta.
  final List<Parte> partiPrima, parti;

  /// L'id della seconda spesa, se lo si divide: sempre lo stesso, anche ripensandoci.
  final String diRiserva;

  /// Vero se personale o di casa l'ha detto chi lo controlla, e non lo si deduce più dal progetto.
  final bool ambitoScelto;

  /// Lo compila chi ha la carta in mano, con la foto davanti.
  final bool aMano;

  /// La spesa scritta a mano che può essere questa, se c'è, e che cosa si è risposto a «È la stessa spesa?» (R18).
  final Spesa? giaScritta;
  final bool? stessa;

  /// Vero finché non si sa se una così c'è.
  final bool cercando;

  /// Se è già registrato, chiesto di nuovo al server dopo aver corretto dei dati, e com'erano quando lo si è chiesto (R13).
  final ({String dati, Controllo esito})? riguardato;

  /// Che cosa si è risposto a «È lo stesso scontrino?», e di quale si parlava.
  final ({String altro, bool stesso})? risposta;

  /// Quella spesa, se è la stessa: lo scontrino diventa il suo, e quello che nessuno ha scelto qui è come l'aveva scritta.
  Spesa? get sua => stessa == true ? giaScritta : null;

  BozzaScontrino _con({
    Scontrino? adesso,
    List<Parte>? parti,
    bool? ambitoScelto,
    bool? aMano,
    ({String dati, Controllo esito})? riguardato,
    ({String altro, bool stesso})? risposta,
  }) => BozzaScontrino._(
    partenza: partenza,
    adesso: adesso ?? this.adesso,
    partiPrima: partiPrima,
    parti: parti ?? this.parti,
    diRiserva: diRiserva,
    ambitoScelto: ambitoScelto ?? this.ambitoScelto,
    aMano: aMano ?? this.aMano,
    giaScritta: giaScritta,
    stessa: stessa,
    cercando: cercando,
    riguardato: riguardato ?? this.riguardato,
    risposta: risposta ?? this.risposta,
  );

  // ------------------------------------------------------------------ correggere

  BozzaScontrino correggi(Scontrino Function(Scontrino adesso) come) => _con(adesso: come(adesso));

  BozzaScontrino compilaAMano() => _con(aMano: true);

  BozzaScontrino conAmbito(Ambito ambito) => _con(adesso: adesso.con(ambito: () => ambito), ambitoScelto: true);

  BozzaScontrino conProgetto(int quale, String? progetto) =>
      _con(parti: [for (final (i, p) in parti.indexed) i == quale ? (spesa: p.spesa, progetto: progetto) : p]);

  BozzaScontrino conArticolo(Articolo nuovo) => _con(
    adesso: adesso.con(
      articoli: adesso.articoli.any((a) => a.riga == nuovo.riga)
          ? [for (final a in adesso.articoli) a.riga == nuovo.riga ? nuovo : a]
          : [...adesso.articoli, nuovo],
    ),
  );

  BozzaScontrino senzaArticolo(int riga) => _con(
    adesso: adesso.con(
      articoli: [
        for (final a in adesso.articoli)
          if (a.riga != riga) a,
      ],
    ),
  );

  /// Il numero della prossima riga: mai uno già usato, nemmeno se quell'articolo è stato tolto.
  int get rigaNuova => [...partenza.articoli, ...adesso.articoli].fold(0, (n, a) => a.riga > n ? a.riga : n) + 1;

  bool get divisa => parti.length > 1;

  BozzaScontrino dividi(String? progetto) =>
      _con(parti: [parti.first, (spesa: partiPrima.length > 1 ? partiPrima[1].spesa : diRiserva, progetto: progetto)]);

  BozzaScontrino unisci() => _con(
    parti: [parti.first],
    adesso: adesso.con(articoli: [for (final a in adesso.articoli) a.con(parte: 0)]),
  );

  // ------------------------------------------------------------------ era già scritta a mano (R18)

  BozzaScontrino rispondi(bool si) => _proposta(giaScritta, si);

  /// La stessa bozza, sapendo che la spesa scritta a mano che può essere questa è [trovata], o che non c'è, o che la si sta
  /// ancora [cercando]. Se non è più quella di cui si era risposto, la risposta non vale più.
  BozzaScontrino conGiaScritta(Spesa? trovata, {bool cercando = false}) {
    if (identical(trovata, giaScritta) && cercando == this.cercando) return this;
    return _proposta(trovata, trovata?.id == giaScritta?.id ? stessa : null, cercando: cercando);
  }

  /// Vero se scrivendola a mano le si era data una categoria. Se no ne sa di più lo scontrino, e con lei se è di casa.
  static bool _scelta(Spesa s) => s.categoria != Categoria.senza;

  BozzaScontrino _proposta(Spesa? trovata, bool? risposta, {bool cercando = false}) {
    final prima = sua, dopo = risposta == true ? trovata : null;
    // Quello che si vedeva era solo proposto: adesso si propone altro. Quello che qualcuno ha scelto resta
    T campo<T>(T adesso, T letto, T Function(Spesa s) scritto) => adesso != (prima == null ? letto : scritto(prima))
        ? adesso
        : dopo == null
        ? letto
        : scritto(dopo);
    return BozzaScontrino._(
      partenza: partenza,
      adesso: adesso.con(
        categoria: () =>
            campo(adesso.categoria, partenza.categoria, (s) => _scelta(s) ? s.categoria : partenza.categoria),
        ambito: () => ambitoScelto
            ? adesso.ambito
            : campo(adesso.ambito, partenza.ambito, (s) => _scelta(s) ? s.ambito : partenza.ambito),
        // Com'è stato pagato è stampato: scrivendola a mano resta «carta» se non lo si dice
        pagamento: () => campo(adesso.pagamento, partenza.pagamento, (s) => partenza.pagamento ?? s.pagamento),
        detrazione: campo(adesso.detrazione, partenza.detrazione, (s) => s.detrazione),
        nota: campo(adesso.nota, partenza.nota, (s) => s.nota),
      ),
      partiPrima: partiPrima,
      parti: [
        (
          spesa: dopo?.id ?? partiPrima.first.spesa,
          // Diviso: i progetti li ha scelti chi l'ha diviso, e devono restare due
          progetto: divisa
              ? parti.first.progetto
              : campo(parti.first.progetto, partiPrima.first.progetto, (s) => s.progetto),
        ),
        ...parti.skip(1),
      ],
      diRiserva: diRiserva,
      ambitoScelto: ambitoScelto,
      aMano: aMano,
      giaScritta: trovata,
      stessa: risposta,
      cercando: cercando,
      riguardato: riguardato,
      risposta: this.risposta,
    );
  }

  // ------------------------------------------------------------------ quello che si propone

  /// Chi compila a mano di solito ha lo scontrino di oggi: il giorno in cui l'ha fotografato.
  DateTime? get data =>
      adesso.data ??
      (aMano && adesso.modificato > 0 ? giorno(DateTime.fromMillisecondsSinceEpoch(adesso.modificato)) : null);

  /// Quella scelta, quella dell'ultima volta nello stesso negozio, o quella che dice il suo nome.
  String categoria(Avvio avvio) {
    if (adesso.categoria case final scelta?) return scelta;
    final proposta =
        _abitudine(avvio)?.categoria ??
        categoriaDi(liscia(adesso.nome ?? '')) ??
        (parti.any((p) => p.progetto != null) ? 'casa' : null);
    return avvio.categorie.isEmpty || avvio.categoria(proposta) != null ? proposta ?? Categoria.senza : Categoria.senza;
  }

  /// Il lavoro di un progetto è di casa, finché non si dice il contrario: qui, o quando la si è scritta a mano.
  Ambito ambito(Avvio avvio) {
    if (ambitoScelto) return adesso.ambito!;
    if (sua case final s? when !divisa && _scelta(s) && s.progetto == parti.first.progetto) return s.ambito;
    if (parti.any((p) => p.progetto != null)) return Ambito.casa;
    return adesso.ambito ??
        _abitudine(avvio)?.ambito ??
        (const {'alimentari', 'casa', 'bollette'}.contains(categoria(avvio)) ? Ambito.casa : Ambito.personale);
  }

  Abitudine? _abitudine(Avvio avvio) {
    final nome = liscia(adesso.nome ?? '');
    return avvio.abitudini.where((a) => liscia(a.descrizione) == nome).firstOrNull;
  }

  /// Vero se è stato pagato con la carta e i codici della sua ricevuta non ci sono. Di quello che si consuma non si parla: non si
  /// riporta indietro.
  bool mancaTransazione(Avvio avvio) =>
      adesso.transazione == null &&
      (adesso.pagamento ?? Pagamento.carta) == Pagamento.carta &&
      !siConsuma.contains(categoria(avvio));

  DateTime? get resoEntro {
    final data = this.data, giorni = adesso.giorniReso;
    return data == null || giorni == null || giorni == 0 ? null : piuGiorni(data, giorni);
  }

  // ------------------------------------------------------------------ i controlli

  /// Vero se gli articoli fanno il totale. Senza articoli non c'è niente da sommare: vale il totale.
  bool get quadra => adesso.articoli.isEmpty || adesso.totale == null || somma(adesso.articoli) == adesso.totale;

  Controllo get _somma {
    final totale = adesso.totale;
    if (adesso.articoli.isEmpty) return const Controllo('somma', Esito.manca, 'Senza articoli vale il totale');
    if (totale == null) return const Controllo('somma', Esito.manca, 'Manca il totale da confrontare con gli articoli');
    final resto = totale - somma(adesso.articoli);
    return resto == 0
        ? const Controllo('somma', Esito.bene, 'La somma degli articoli torna')
        : Controllo(
            'somma',
            Esito.male,
            resto > 0
                ? 'Mancano ${euro(resto, simbolo: true)} negli articoli'
                : 'Gli articoli superano il totale di ${euro(-resto, simbolo: true)}',
          );
  }

  /// La somma si rifà a ogni correzione; il resto lo sa solo il server, e se si è cambiato un dato che c'entra il suo
  /// giudizio non vale più. Di partita IVA e data si parla solo se non vanno.
  List<Controllo> get controlli {
    final suoi = [
      for (final c in partenza.controlli)
        if (c.chiave != 'somma') c.chiave == 'doppione' ? doppione ?? c : c,
    ];
    final validi = suoi.where((c) => identical(c, riguardato?.esito) || !_cambiato(c.chiave)).toList();
    return [
      _somma,
      for (final c in validi)
        if (c.esito == Esito.male || !const {'partita_iva', 'data'}.contains(c.chiave)) c,
      if (validi.length < suoi.length)
        const Controllo('altro', Esito.manca, 'Hai cambiato dei dati: li ricontrollo quando confermi'),
    ];
  }

  bool _cambiato(String chiave) {
    final a = partenza, b = adesso;
    final documento =
        a.matricola != b.matricola ||
        a.data != b.data ||
        a.numero != b.numero ||
        a.totale != b.totale ||
        a.ora != b.ora;
    return switch (chiave) {
      'codice' => documento,
      // Se la matricola o il numero non ci sono, a dire che può essere lo stesso è anche il negozio
      'doppione' => documento || a.nome != b.nome || a.partitaIva != b.partitaIva,
      'partita_iva' => a.partitaIva != b.partitaIva,
      'data' => a.data != b.data,
      _ => false,
    };
  }

  // ------------------------------------------------------------------ è già registrato? (R13)

  /// Il corpo di POST /scontrini/{id}/doppione: quello che serve a sapere se c'è già, com'è scritto adesso.
  Map<String, dynamic> get documento => {
    'nome': adesso.nome,
    'partita_iva': adesso.partitaIva,
    'matricola': adesso.matricola,
    'numero': adesso.numero,
    'data': data == null ? null : iso(data!),
    'ora': adesso.ora,
    'totale': adesso.totale,
  };

  /// Vero se la risposta del server è proprio su questi dati, e non su quelli di prima.
  bool get _riguardati => riguardato?.dati == jsonEncode(documento);

  /// Vero se si è corretto qualcosa: se c'è già va chiesto di nuovo, prima di confermare.
  bool get daRiguardare => !_riguardati && (_cambiato('doppione') || adesso.data != data);

  /// Se c'è già, con i dati di adesso. Null finché è [daRiguardare].
  Controllo? get doppione => _riguardati
      ? riguardato!.esito
      : daRiguardare
      ? null
      : partenza.controllo('doppione');

  BozzaScontrino conRiguardato(Controllo esito) => _con(riguardato: (dati: jsonEncode(documento), esito: esito));

  /// Quello che può essere lo stesso, quando il server non ne è sicuro: lo sa solo chi li ha in mano.
  String? get forseDoppioneDi => doppione?.esito == Esito.manca ? doppione!.altro : null;

  /// Che cosa si è risposto di quello, o null.
  bool? get stesso => risposta?.altro == forseDoppioneDi ? risposta?.stesso : null;

  BozzaScontrino conRisposta(bool stesso) => _con(risposta: (altro: forseDoppioneDi!, stesso: stesso));

  /// L'id di quello già registrato, se è lo stesso scontrino: allora non si può confermare.
  String? get doppioneDi => doppione?.esito == Esito.male ? doppione!.altro : (stesso == true ? forseDoppioneDi : null);

  /// Che cosa manca per confermarlo, o null.
  String? manca(Avvio avvio) {
    if (adesso.nome == null) return 'Manca il negozio';
    if (adesso.totale == null) return 'Manca il totale';
    if (data == null) return 'Manca la data';
    // Correggendone uno confermato la domanda si vede, ma non ferma: se i suoi dati sono quelli di allora si era già risposto
    final daRispondere = _riguardati || partenza.stato != StatoScontrino.confermato;
    if (forseDoppioneDi != null && stesso == null && daRispondere) return 'Manca la risposta: è lo stesso scontrino?';
    if (cercando) return "Guardo se l'avevi già scritta…";
    if (giaScritta != null && stessa == null) return 'Manca la risposta: è la stessa spesa?';
    if (!divisa) return null;
    for (final (i, p) in parti.indexed) {
      if (adesso.articoli.any((a) => a.parte == i)) continue;
      return 'Scegli che cosa va in ${avvio.progetto(p.progetto)?.nome ?? 'nessun progetto'}';
    }
    final (prima, seconda) = importiParti(adesso.totale!, adesso.articoli);
    return prima > 0 && seconda > 0 ? null : 'Una delle due parti resta a zero: sposta qualche articolo';
  }

  // ------------------------------------------------------------------ mandare

  /// Vero se c'è qualcosa che andrebbe perso.
  bool get cambiata =>
      stessa != null || risposta != null || _impronta(adesso, parti) != _impronta(partenza, partiPrima);

  static String _impronta(Scontrino s, List<Parte> parti) =>
      jsonEncode([_campi(s), for (final p in parti) p.progetto, for (final a in s.articoli) a.corpo()]);

  /// Da «nome» a «giorni_reso», come in API.md.
  static Map<String, dynamic> _campi(Scontrino s) => {
    'nome': s.nome,
    'indirizzo': s.indirizzo,
    'partita_iva': s.partitaIva,
    'matricola': s.matricola,
    'data': s.data == null ? null : iso(s.data!),
    'ora': s.ora,
    'numero': s.numero,
    'totale': s.totale,
    'pagamento': s.pagamento?.name,
    'transazione': s.transazione,
    'iva': [
      for (final v in s.iva)
        if (v.aliquota.isNotEmpty) v.toJson(),
    ],
    'codice_fiscale': s.codiceFiscale,
    'codice_lotteria': s.codiceLotteria,
    'categoria': s.categoria,
    'ambito': s.ambito?.name,
    'detrazione': s.detrazione,
    'nota': s.nota,
    'giorni_reso': s.giorniReso,
  };

  /// Il corpo di PUT /scontrini/{id}/conferma.
  Map<String, dynamic> corpo(Avvio avvio, {required int momento}) => {
    ..._campi(adesso),
    'data': iso(data!),
    'pagamento': (adesso.pagamento ?? Pagamento.carta).name,
    'progetto': parti.first.progetto,
    'categoria': categoria(avvio),
    'ambito': ambito(avvio).name,
    'articoli': [for (final a in adesso.articoli) a.corpo()],
    // Il server tiene la versione più recente: questa deve esserlo anche se l'orologio del telefono è indietro
    'modificato': momento > partenza.modificato ? momento : partenza.modificato + 1,
    'parti': [
      for (final p in parti) {'spesa': p.spesa, 'progetto': p.progetto},
    ],
  };
}

/// Le correzioni fatte, o null se non ce ne sono. Stanno qui e non nella pagina: restano anche se la sessione si chiude a
/// metà e bisogna rientrare, e le vedono sia «Controlla» sia «Tutti i dati fiscali».
class BozzaScontrinoNotifier extends Notifier<BozzaScontrino?> {
  BozzaScontrinoNotifier(this.id);

  final String id;

  @override
  BozzaScontrino? build() => null;

  /// Vero mentre si sta già chiedendo se buttarla via: un altro «indietro» non fa comparire una seconda domanda.
  bool inDomanda = false;

  void scrivi(BozzaScontrino bozza) {
    state = bozza;
    segnaOccupato('scontrino $id', bozza.cambiata);
  }

  void svuota() {
    state = null;
    segnaOccupato('scontrino $id', false);
  }
}

final bozzaScontrinoProvider = NotifierProvider.family<BozzaScontrinoNotifier, BozzaScontrino?, String>(
  BozzaScontrinoNotifier.new,
);

/// Con le correzioni, se ce ne sono, se no com'è sul server. Se intanto ne arriva una versione nuova, quello che è stato
/// scritto vale di più.
final _correttoProvider = Provider.autoDispose.family<BozzaScontrino?, String>((ref, id) {
  final scritta = ref.watch(bozzaScontrinoProvider(id)), letto = ref.watch(scontrinoProvider(id)).daMostrare;
  if (scritta != null && (scritta.cambiata || letto == null || identical(scritta.partenza, letto))) return scritta;
  if (letto == null) return null;
  // «Compila a mano» toccato mentre lo si leggeva: se la lettura è arrivata, si controlla quella
  return BozzaScontrino.di(letto, aMano: (scritta?.aMano ?? false) && letto.lettura != Lettura.ai);
});

/// Lo scontrino [id] da mostrare e da correggere, o null finché non è arrivato. Se non è ancora confermato sa anche se la
/// spesa era già stata scritta a mano: stesso importo, pochi giorni prima o dopo. Si guarda tra le spese di quei mesi, come
/// «Tutte le spese»: ci sono anche quelle ancora in coda.
final daControllareProvider = Provider.autoDispose.family<BozzaScontrino?, String>((ref, id) {
  const vicini = 3;
  final b = ref.watch(_correttoProvider(id)), totale = b?.adesso.totale, data = b?.data;
  if (b == null) return null;
  final fatto = const {StatoScontrino.confermato, StatoScontrino.scartato}.contains(b.partenza.stato);
  if (fatto || totale == null || data == null) return b.conGiaScritta(null);

  final questo = AnnoMese.di(ref.watch(oggiProvider));
  final mesi = {AnnoMese.di(piuGiorni(data, -vicini)), AnnoMese.di(piuGiorni(data, vicini))};
  final viste = [
    for (final m in mesi)
      if (m.compareTo(questo) <= 0) ref.watch(vistaMeseProvider(m)),
  ];
  // Se un mese non arriva si fa con quello che c'è: senza rete non si conferma comunque
  if (viste.any((v) => !v.hasValue && !v.hasError)) return b.conGiaScritta(null, cercando: true);
  final spese = [for (final v in viste) ...?v.value?.spese];

  // La conferma era arrivata e la risposta si è persa: la spesa ha già questo scontrino, ed è sempre lei
  if (b.sua case final s? when spese.any((x) => x.id == s.id && x.scontrino == id)) return b;

  int lontana(Spesa s) => giorniTra(s.data, data).abs();
  Spesa? trovata;
  for (final s in spese) {
    if (s.scontrino != null || s.rimborsoDi != null || s.importo != totale || lontana(s) > vicini) continue;
    if (trovata == null || lontana(s) < lontana(trovata)) trovata = s;
  }
  return b.conGiaScritta(trovata);
});

/// Chiamata prima di lasciare «Controlla» dello scontrino [id]: se ci sono correzioni chiede. Vero se si può andare.
Future<bool> lasciaControlla(BuildContext context, String id) async {
  final app = ProviderScope.containerOf(context, listen: false);
  final notifier = app.read(bozzaScontrinoProvider(id).notifier);
  // Se è l'accesso a essere scaduto non si chiede niente: le correzioni restano, e si ritrovano dopo essere rientrati
  if (app.read(sessioneProvider).value == null) return true;
  if (app.read(bozzaScontrinoProvider(id))?.cambiata ?? false) {
    if (notifier.inDomanda) return false;
    notifier.inDomanda = true;
    final via = await chiedi(
      context,
      domanda: 'Lasci perdere le correzioni?',
      spiegazione: "Non l'hai ancora confermato: lo scontrino resta com'era.",
      si: 'Lascia perdere',
      no: 'Continua a controllare',
    );
    notifier.inDomanda = false;
    if (!via) return false;
  }
  notifier.svuota();
  return true;
}
