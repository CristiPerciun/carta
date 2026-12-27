import 'package:flutter/foundation.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../progetti/progetto.dart';
import 'avvio.dart';
import 'dizionario.dart';
import 'spesa.dart';

/// Come è stata capita una frase: «Conad 42,50 ieri», «vernice 38 euro progetto bagno».
@immutable
class FraseLetta {
  const FraseLetta({
    this.importo,
    required this.data,
    this.descrizione = '',
    this.categoria,
    this.ambito = Ambito.personale,
    this.pagamento = Pagamento.carta,
    this.progetto,
  });

  /// In centesimi, o null se nella frase non c'è.
  final int? importo;
  final DateTime data;
  final String descrizione;

  /// L'id, o null se non si è capita: si mostra «Da scegliere» e si salva come [Categoria.senza].
  final String? categoria;
  final Ambito ambito;
  final Pagamento pagamento;

  /// L'id del progetto, o null.
  final String? progetto;

  /// Ha quello che serve per salvarla: quanto, e dove o che cosa.
  bool get completa => importo != null && descrizione.isNotEmpty;
}

/// Legge la frase sul telefono, senza rete. [oggi] è un giorno (comune/giorno.dart).
///
/// Si riconosce una parte alla volta, e ognuna si toglie dal testo. L'importo è l'ultimo: «il 7» e «Bagno 2» sono
/// numeri ma non sono soldi. Quello che avanza è la descrizione.
FraseLetta leggiFrase(String testo, {required DateTime oggi, required Avvio avvio}) {
  final t = _Testo(testo);
  final (progetto, nomeDaSolo) = _progetto(t, avvio.progetti);
  final data = _data(t, oggi) ?? oggi;
  final pagamento = _pagamento(t);
  final ambito = _ambito(t);
  final importo = _importo(t, oggi);

  var descrizione = _descrizione(t.vero);
  // «bagno 320»: quella parola dice il progetto, e anche che cosa
  if (descrizione.isEmpty && nomeDaSolo) descrizione = progetto!.nome;

  final chiave = liscia(descrizione);
  final abitudine = avvio.abitudini.where((a) => liscia(a.descrizione) == chiave).firstOrNull;
  final categoria = abitudine?.categoria ?? categoriaDi(chiave) ?? (progetto == null ? null : 'casa');
  return FraseLetta(
    importo: importo,
    data: data,
    descrizione: abitudine?.descrizione ?? nomeDi(chiave) ?? _conMaiuscola(descrizione),
    // il dizionario può proporre una categoria che questo profilo non ha
    categoria: avvio.categorie.isEmpty || avvio.categoria(categoria) != null ? categoria : null,
    ambito:
        ambito ??
        (progetto == null ? abitudine?.ambito : Ambito.casa) ??
        (const {'alimentari', 'casa', 'bollette'}.contains(categoria) ? Ambito.casa : Ambito.personale),
    pagamento: pagamento ?? abitudine?.pagamento ?? Pagamento.carta,
    progetto: progetto?.id,
  );
}

/// «vernice» diventa «Vernice», ma «iPhone» sa già come si scrive.
String _conMaiuscola(String s) => s.split(' ').first.contains(RegExp('[A-Z]')) ? s : maiuscola(s);

/// La frase mentre la si legge. Dove si è capito qualcosa resta un a capo: chi viene dopo sa che lì finisce un pezzo.
class _Testo {
  factory _Testo(String testo) => _Testo._(testo.replaceAll(RegExp(r'\s+'), ' ').trim());

  _Testo._(this.vero) : liscio = liscia(vero);

  /// Com'è scritta, e in minuscolo senza accenti: si cerca nella seconda e si taglia da tutte e due.
  String vero, liscio;

  /// Toglie il primo pezzo che corrisponde a [cerca] e che va bene a [se].
  RegExpMatch? togli(RegExp cerca, [bool Function(RegExpMatch m)? se]) {
    for (final m in cerca.allMatches(liscio)) {
      if (se != null && !se(m)) continue;
      taglia(m.start, m.end);
      return m;
    }
    return null;
  }

  void taglia(int da, int a) {
    vero = vero.replaceRange(da, a, '\n');
    liscio = liscio.replaceRange(da, a, '\n');
  }

  String prima(int posto) => liscio.substring(0, posto);
  String dopo(int posto) => liscio.substring(posto);
}

/// Una parola comincia all'inizio, dopo uno spazio, una parentesi o qualcosa di già capito. Non è scritto (?<=…) perché
/// un iPhone fermo a iOS 16.3 non lo conosce, e l'app si romperebbe alla prima lettera.
const _qui = r'(?:^|[ (\n])';

// ---------------------------------------------------------------------- il progetto

final _nominato = RegExp(
  "$_qui(?:per |nel |del |dal |sul |al )?(?:il )?progetto:? (?:(?:del|della|dello|di|il|la|lo) |(?:l|dell)')?",
);

/// Il progetto della frase, e se c'era solo il suo nome, senza «progetto» o «per il» davanti.
(Progetto?, bool) _progetto(_Testo t, List<Progetto> progetti) {
  final parola = RegExp('[a-z0-9]+');
  final nomi = {
    for (final p in progetti) p: [for (final m in parola.allMatches(liscia(p.nome))) m[0]!],
  }..removeWhere((_, nome) => nome.isEmpty);
  bool aperto(Progetto p) => p.stato != StatoProgetto.finito;

  // «progetto bagno» vale anche per i finiti, e se il nome è più lungo basta un pezzo che ne indichi uno solo
  if (_nominato.firstMatch(t.liscio) case final m?) {
    final seguono = parola.allMatches(t.dopo(m.end).split('\n').first).take(8).toList();
    for (final intero in [true, false]) {
      for (var quante = seguono.length; quante > 0; quante--) {
        final dette = [for (final s in seguono.take(quante)) s[0]!];
        final trovati = [
          for (final MapEntry(key: p, value: nome) in nomi.entries)
            if (intero ? listEquals(nome, dette) : dette.every(nome.contains)) p,
        ];
        final aperti = trovati.where(aperto).toList();
        final suo = (aperti.isEmpty ? trovati : aperti);
        if (suo.isEmpty || !intero && suo.length > 1) continue;
        t.taglia(m.start, m.end + seguono[quante - 1].end);
        return (suo.first, false);
      }
    }
  }

  // «per il bagno», o solo «bagno». I nomi più lunghi prima: «bagno grande» non è «bagno»
  final aperti = nomi.keys.where(aperto).toList()..sort((a, b) => nomi[b]!.length - nomi[a]!.length);
  for (final p in aperti) {
    final m = t.togli(
      RegExp(
        "$_qui(per (?:(?:il|lo|la|i|gli|le) )?|da |di |d')?(?:(?:l|dell|nell|all|sull)')?"
        // il bagno schiuma non è per il bagno
        "${nomi[p]!.join('[^a-z0-9\\n]+')}(?![a-z0-9])(?! schiuma)",
      ),
      // «mobile da bagno» dice com'è fatto, «spese di casa» di chi sono
      (m) => m[1] == null || m[1]!.startsWith('per'),
    );
    if (m != null) return (p, m[1] == null);
  }
  return (null, false);
}

// ---------------------------------------------------------------------- il giorno

const _mesi = {
  'gennaio': 1, 'febbraio': 2, 'marzo': 3, 'aprile': 4, 'maggio': 5, 'giugno': 6, 'luglio': 7, 'agosto': 8, //
  'settembre': 9, 'ottobre': 10, 'novembre': 11, 'dicembre': 12, 'gen': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mag': 5,
  'giu': 6, 'lug': 7, 'ago': 8, 'sett': 9, 'ott': 10, 'nov': 11, 'dic': 12,
};
const _numeri = {
  'primo': 1, 'un': 1, 'una': 1, 'due': 2, 'tre': 3, 'quattro': 4, 'cinque': 5, 'sei': 6, 'sette': 7, 'otto': 8, //
  'nove': 9, 'dieci': 10,
};
const _settimana = '(lunedi|martedi|mercoledi|giovedi|venerdi|sabato|domenica)';
const _quando = '(?: (?:mattina|pomeriggio|sera|notte))?';

final _altroIeri = RegExp("\\b(?:di |dell'|l')?(?:altro ?ieri|avant'?ieri|ieri l'altro|ier l'altro)$_quando\\b");
final _ieri = RegExp('\\b(?:di |da )?ieri$_quando\\b');
final _oggi = RegExp(
  '\\b(?:(?:di )?oggi$_quando|stamattina|stamani|stamane|stasera|stanotte|questa (?:mattina|sera|notte)|questo pomeriggio)\\b',
);
final _giorniFa = RegExp('\\b(\\d{1,3}|${_numeri.keys.join('|')}) (giorn|settiman|mes)[aeio] fa\\b');
final _setteGennaio =
    "$_qui(?:$_settimana )?(?:(?:il|del|dal|al|di) |(?:l|dell|dall|all)')?(\\d{1,2}|primo)[°º]? (?:di )?"
    '(${_mesi.keys.join('|')})\\b\\.?';
final _conAnno = RegExp('$_setteGennaio (?:del )?(\\d{4})\\b'), _senzaAnno = RegExp(_setteGennaio);
final _setteBarraUno = RegExp(
  "$_qui(?:$_settimana )?((?:il|del|dal) |(?:l|dell|dall)')?(\\d{1,2})([/.-])(\\d{1,2})(?:\\4(\\d{4}|\\d{2}))?(?![\\d/])",
);
final _delSette = RegExp('${_qui}del (\\d{1,2})\$');
final _ilSette = RegExp(
  "$_qui(?:$_settimana )?(?:il |l')(?:(\\d{1,2})(?![\\d%€°:/x]| ?(?:€|eur|%)|[.,]\\d)|primo(?= ?(?:\$|\\n|del mese)))"
  '(?: del mese)?',
);
final _sabato = RegExp(
  "$_qui(?:di |lo |la |della |dello )?(scors[oa] |passat[oa] )?$_settimana'?( scors[oa]| passat[oa])?$_quando(?![a-z])"
  '( \\d{1,2}(?![\\d/a-z€%]|[.,]\\d| ?(?:€|eur)))?',
);

DateTime? _data(_Testo t, DateTime oggi) {
  if (t.togli(_altroIeri) != null) return piuGiorni(oggi, -2);
  if (t.togli(_ieri) != null) return piuGiorni(oggi, -1);
  if (t.togli(_oggi) != null) return oggi;

  // Il giorno che [quale] ricava da quello che si è trovato. Se non è una data vera, resta nella frase
  DateTime? cerca(RegExp forma, DateTime? Function(RegExpMatch m) quale) {
    DateTime? d;
    t.togli(forma, (m) => (d = quale(m)) != null);
    return d;
  }

  int numero(String s) => _numeri[s] ?? int.parse(s);

  return cerca(_giorniFa, (m) {
        final n = numero(m[1]!);
        return switch (m[2]) {
          'giorn' => piuGiorni(oggi, -n),
          'settiman' => piuGiorni(oggi, -7 * n),
          _ => _meseFa(oggi, n),
        };
      }) ??
      cerca(_conAnno, (m) => _conQuestoAnno(int.parse(m[4]!), _mesi[m[3]]!, numero(m[2]!), oggi)) ??
      cerca(_senzaAnno, (m) => _lUltimo(numero(m[2]!), _mesi[m[3]], oggi)) ??
      cerca(_setteBarraUno, (m) {
        final giorno = int.parse(m[3]!), mese = int.parse(m[5]!);
        if (m[6] case final anno?) {
          return _conQuestoAnno(int.parse(anno.length == 2 ? '20$anno' : anno), mese, giorno, oggi);
        }
        if (m[4] != '/') return null; // «7.1» è un prezzo, «3-4» chissà
        // «raccordo 3/4» è una misura; ma «3/4» in fondo, o all'inizio, è più facile che sia il 3 aprile
        final misura = m[2] == null && giorno < mese && const {2, 3, 4, 8, 16}.contains(mese);
        final dopo = t.dopo(m.end), aiBordi = m.start == 0 && !_unita.hasMatch(dopo) || dopo.trim().isEmpty;
        return misura && !aiBordi ? null : _lUltimo(giorno, mese, oggi);
      }) ??
      cerca(_ilSette, (m) => _lUltimo(int.parse(m[2] ?? '1'), null, oggi)) ??
      // «cena 40 del 9»; ma «chiave del 13» è una misura
      cerca(_delSette, (m) => _importi.hasMatch(t.prima(m.start)) ? _lUltimo(int.parse(m[1]!), null, oggi) : null) ??
      _giornoDellaSettimana(t, oggi);
}

/// «sabato», «lunedì scorso», «venerdì 15».
DateTime? _giornoDellaSettimana(_Testo t, DateTime oggi) {
  final m = _sabato.firstMatch(t.liscio);
  if (m == null) return null;
  final giorno = giorniSettimana.indexWhere((g) => liscia(g) == m[2]) + 1, fa = (oggi.weekday - giorno) % 7;
  // «scorso» non è mai oggi
  final d = piuGiorni(oggi, fa == 0 && (m[1] ?? m[3]) != null ? -7 : -fa);

  final numero = m[4];
  if (numero != null) {
    // È il giorno del mese se cade proprio di venerdì, e se poi un altro numero può essere l'importo
    final quello = _lUltimo(int.parse(numero), null, oggi);
    final altri = _importi.hasMatch(t.prima(m.start)) || _importi.hasMatch(t.dopo(m.end));
    if (quello?.weekday == giorno && altri) {
      t.taglia(m.start, m.end);
      return quello;
    }
  }
  t.taglia(m.start, m.end - (numero?.length ?? 0));
  return d;
}

DateTime _meseFa(DateTime oggi, int quanti) {
  final ultimo = DateTime(oggi.year, oggi.month - quanti + 1, 0); // il 31 marzo, un mese fa, era il 28 febbraio
  return oggi.day < ultimo.day ? DateTime(ultimo.year, ultimo.month, oggi.day) : ultimo;
}

/// Null se la data non esiste, o se l'anno è strano: in «7 gennaio 1500» è più facile che 1500 sia l'importo.
DateTime? _conQuestoAnno(int anno, int mese, int giorno, DateTime oggi) {
  final d = DateTime(anno, mese, giorno);
  return d.month == mese && d.day == giorno && anno >= oggi.year - 10 && anno <= oggi.year + 1 ? d : null;
}

/// L'ultima volta che è stato quel giorno, senza andare nel futuro; senza [mese], di un mese qualunque.
DateTime? _lUltimo(int giorno, int? mese, DateTime oggi) {
  for (var i = 0; i < 12; i++) {
    final d = mese == null ? DateTime(oggi.year, oggi.month - i, giorno) : DateTime(oggi.year - i, mese, giorno);
    if (d.day == giorno && (mese == null || d.month == mese) && !d.isAfter(oggi)) return d;
  }
  return null;
}

// ---------------------------------------------------------------------- come si è pagato, e per chi

final _pagato = RegExp(
  "$_qui(?:pagat[oaie] )?(?:(con|in|a|col|tramite|via|mediante) (?:(?:la|il|un|una|mia|mio) |l')*)?"
  '(contanti|bancomat|bonifico(?: (?:bancario|istantaneo))?|'
  'addebito(?: (?:diretto|automatico|bancario|in conto|sul conto))?|carta(?: (?:di credito|di debito|prepagata))?)'
  "(?![a-z0-9'])",
);

/// Le carte che si comprano: «carta igienica», «carta da parati».
final _cartaCosa = RegExp("^ (?:da |d'|igienic|vetrat|forno|velin|stagnol|assorbent|regalo)");

Pagamento? _pagamento(_Testo t) {
  final m = t.togli(_pagato, (m) {
    if (m[2] != 'carta') return true;
    final dopo = t.dopo(m.end);
    // da sola, senza «con», vale solo se dopo non continua: «carta Conad» può essere una tessera
    return m[1] == null ? RegExp(r'^ ?(?:$|[\n.,;)€\d])').hasMatch(dopo) : !_cartaCosa.hasMatch(dopo);
  });
  if (m == null) return null;
  return switch (m[2]!.split(' ').first) {
    'contanti' => Pagamento.contanti,
    'bonifico' => Pagamento.bonifico,
    'addebito' => Pagamento.addebito,
    _ => Pagamento.carta, // anche il bancomat
  };
}

final _diCasa = RegExp('$_qui(?:di|per) (?:la )?casa(?![a-z0-9])');
final _personale = RegExp('$_qui(?:(?:per |a )?uso )?personale(?![a-z0-9])');

Ambito? _ambito(_Testo t) {
  if (t.togli(_diCasa) != null) return Ambito.casa;
  // la cura personale si compra
  final m = t.togli(_personale, (m) => !RegExp(r'(?:cura|igiene|trainer)$').hasMatch(t.prima(m.start)));
  return m == null ? null : Ambito.personale;
}

// ---------------------------------------------------------------------- quanto

const _euro = '(?:€|euro|euri|eur)';

final _importi = RegExp(
  r'(?:^|[ (:=€\nx]|(?:^|[ \n])[+-])(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?!\d|[.,:/]\d)',
);

/// Un numero con queste parole dietro misura qualcosa, e un numero attaccato a una lettera è un nome: «10w», «60x60».
final _unita = RegExp(
  r'^ ?(?:kg|chil[oi]|g|gr|gramm[oi]|hg|ett[oi]|l|lt|litr[oi]|ml|cl|mm|cm|m|mt|metr[oi]|km|mq|mc|m2|m3|w|kw|kwh|watt|v|volt|'
  r'ah|mah|gb|tb|pollici|gradi|pz|pezz[oi]|pai[oa]|conf|confezion[ei]|scatol[ae]|pacc(?:o|hi)|rotol[oi]|sacc(?:o|hi)|'
  r'or[ae]|h|min|minut[oi]|giorn[oi]|nott[ei]|settiman[ae]|mes[ei]|ann[oi]|person[ae]|rat[ae]|volt[ae]|per cento)(?![a-z0-9&])'
  r'''|^ ?(?:%|x ?\d)|^[a-z°'"]''',
);

/// E con queste davanti ne dice uno tra tanti: «fattura n. 12», «taglia 42», «alle 13».
final _diQuale = RegExp(
  r'(?:(?:^|[ \n])(?:n[.°]?|nr[.]?|num[.]?|numero|taglia|tg[.]?|misura|art[.]?|mod[.]?|modello|linea|alle|alle ore)|\d:)$',
);

/// «2 x 45 euro» sono novanta.
final _per = RegExp(r'(?:^|[ \n])(\d{1,3}) ?x ?$');

/// «8 euro a testa», «3 euro al chilo»: il prezzo di uno, non quello che si è speso.
final _ciascuno = RegExp(
  "^ ?(?:a testa|a persona|l'un[oa]|cad|al (?:kg|chilo|litro|metro|mq|m2|pezzo|giorno|mese))(?![a-z0-9])",
);
final _eCinquanta = RegExp('^ ?$_euro? ?e (\\d{1,2}|mezzo)(?: ?cent(?:esimi)?)?(?![a-z0-9%/]|[.,]\\d)');
final _euroVenti = RegExp('^ ?$_euro (\\d\\d)(?= ?(?:\$|\\n))');

/// Il numero è alla fine di un pezzo, o la frase riprende con una preposizione: «20 di benzina», «35 da Mario». Se
/// invece dopo c'è una cosa, è più facile che dica quante: «2 caffè».
final _finisceQui = RegExp("^ ?(?:\$|[\\n.,;:)!?-]|(?:$_preposizioni)(?![a-z0-9])|(?:all|dall|dell|nell|d)')");

/// Le parole che accompagnano il prezzo e con lui se ne vanno: «a 3 euro», «circa 15».
final _intorno = RegExp(r'(?:(?:^|[ \n])(?:a|per|di|da|x|circa|totale|tot|costo|prezzo|importo|solo|=|-|\+))+ ?$');

int? _importo(_Testo t, DateTime oggi) {
  int? scelto;
  var (da, a, meglio, libero) = (0, 0, -1, 0);
  for (final m in _importi.allMatches(t.liscio)) {
    final scritto = m[1]!;
    var inizio = m.end - scritto.length, valore = centesimi(scritto) ?? 0, fine = m.end;
    final prima = t.prima(inizio).trimRight(), volte = _per.firstMatch(t.prima(inizio));
    if (inizio < libero || _diQuale.hasMatch(prima)) continue;
    if (volte == null && t.prima(inizio).endsWith('x')) continue; // «box12» è un nome

    // Mangia quello che segue il numero e gli appartiene
    RegExpMatch? segue(RegExp che) {
      final s = che.firstMatch(t.dopo(fine));
      if (s != null) fine += s.end;
      return s;
    }

    final intero = !scritto.contains(RegExp('[.,]'));
    if (intero && segue(RegExp('^ ?mila(?![a-z])')) != null) valore *= 1000;
    var conEuro = RegExp('^ ?$_euro(?![a-z])').hasMatch(t.dopo(fine)) || _euroDavanti(prima) != null;
    var conCentesimi = RegExp(r'[.,]\d\d$').hasMatch(scritto);
    final eCinquanta = _eCinquanta.firstMatch(t.dopo(fine));
    if (intero && scritto.length < 3 && segue(RegExp('^ ?cent(?:esimi)?(?![a-z])')) != null) {
      valore ~/= 100;
      conEuro = true;
    } else if (intero && eCinquanta != null && (conEuro || eCinquanta[1]!.length > 1)) {
      valore += int.tryParse(eCinquanta[1]!) ?? 50;
      conCentesimi = true;
      segue(_eCinquanta);
    } else if (intero && segue(_euroVenti) != null) {
      valore += int.parse(t.prima(fine).substring(fine - 2));
    } else if (segue(RegExp('^ ?$_euro(?![a-z])')) == null && _unita.hasMatch(t.dopo(fine))) {
      continue;
    }
    libero = fine;
    if (volte != null) {
      if (!conEuro && !conCentesimi) continue; // «60 x 60» è una misura
      valore *= int.parse(volte[1]!);
      inizio = volte.end - volte[0]!.trimLeft().length;
    }

    if (valore <= 0 || valore >= 100000000) continue; // il server non li vorrebbe
    // «assicurazione 2027»: un anno vicino, da solo, è l'anno
    if (intero && !conEuro && !conCentesimi && (valore ~/ 100 - oggi.year).abs() <= 1) continue;

    final dopo = t.dopo(fine);
    final punti = _ciascuno.hasMatch(dopo) || volte != null && !conEuro
        ? 1
        : conEuro
        // «latte da 19 euro» è il prezzo di uno
        ? (RegExp(r'(?:^|[ \n])(?:da|sconto|sconto di|meno)$').hasMatch(prima) ? 4 : 5)
        : conCentesimi
        ? 3
        : _finisceQui.hasMatch(dopo)
        ? 2
        : RegExp(r'^ ?\d').hasMatch(dopo)
        ? 1
        : 0;
    // a pari merito il più grande: il totale viene dopo i prezzi, e li supera
    if (punti > meglio || punti == meglio && valore > scelto!) (scelto, meglio, da, a) = (valore, punti, inizio, fine);
  }
  if (scelto == null) return null;
  da = _euroDavanti(t.prima(da)) ?? da;
  t.taglia(_intorno.firstMatch(t.prima(da))?.start ?? da, a);
  return scelto;
}

/// Dove comincia «€» o «euro» se sta davanti a questo numero, e non dietro a quello prima: «3 euro 20».
int? _euroDavanti(String prima) =>
    RegExp('\\d ?$_euro ?\$').hasMatch(prima) ? null : RegExp('(?:^|[ \\n(])$_euro ?\$').firstMatch(prima)?.start;

// ---------------------------------------------------------------------- quello che resta

const _preposizioni =
    'a|al|allo|alla|ai|agli|alle|da|dal|dallo|dalla|dai|dagli|dalle|di|del|dello|della|dei|degli|delle|'
    'in|nel|nello|nella|nei|con|col|per|presso|su|sul|sulla|e|ed';

/// «presa», «messa» e «fatta» da sole possono essere cose, come una presa elettrica: solo con «ho» davanti.
final _verbo = RegExp(
  r'^(?:(?:ho|abbiamo) (?:pres|fatt|mess)[oaie]|(?:(?:ho|abbiamo) )?'
  r'(?:spes[oi]|pagat[oaie]|comprat[oaie]|acquistat[oaie]|costat[oaie]|preso|fatto|messo))(?: |$)',
  caseSensitive: false,
);
final _preposizione = RegExp("^(?:(?:$_preposizioni) |(?:all|dall|dell|nell|sull|d)')", caseSensitive: false);

/// Solo davanti a una minuscola: «la spesa» è la spesa, ma «La Feltrinelli» si chiama così.
final _articolo = RegExp("^(?:(?:[Ii]l|[Ll][oae]|[Gg]li|[Ii]|[Uu]n[oa]?) |(?:[Ll]|[Uu]n)')(?=[a-z0-9àèéìòù])");
final _inSospeso = RegExp(
  '(?:^| )(?:$_preposizioni|il|lo|la|i|gli|le|un|una|(?:(?:[Hh]o|[Aa]bbiamo) )?(?:[Pp]agat[oaie]|[Ss]pes[oi]))\$',
);
final _segni = RegExp(r'^[\s,;:.\-–—=+|/!?)]+|[\s,;:.\-–—=+|/!?(]+$');

/// I pezzi avanzati, rimessi insieme come li direbbe una persona: senza «ho speso», e senza le preposizioni che
/// reggevano quello che si è tolto.
String _descrizione(String resto) {
  String finche(String testo, String Function(String s) passo) {
    for (var s = passo(testo); s != testo; s = passo(testo)) {
      testo = s;
    }
    return testo;
  }

  final pezzi = [
    for (final p in resto.split('\n')) finche(p, (s) => s.replaceAll(_segni, '').replaceFirst(_inSospeso, '')),
  ];
  final testo = finche(
    pezzi.where((p) => p.isNotEmpty).join(' '),
    (s) => s
        .replaceAll(_segni, '')
        .replaceFirst(_verbo, '')
        .replaceFirst(_preposizione, '')
        .replaceFirst(_articolo, '')
        .trim(),
  );
  return testo.length <= 120 ? testo : testo.substring(0, 120).trimRight(); // il server non ne tiene di più
}
