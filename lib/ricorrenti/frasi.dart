// Le voci ricorrenti dette a parole: ogni quanto, da quando costano di più, e che cosa succederà salvando.
import '../comune/euro.dart';
import '../comune/giorno.dart';
import 'ricorrente.dart';

/// «Ogni mese», «Ogni 2 settimane»
String ogniQuanto(Cadenza c) => 'Ogni ${c.ogni == 1 ? c.unita.una : '${c.ogni} ${c.unita.tante}'}';

/// «il 5 di ogni mese», «il 5, ogni 2 mesi», «ogni lunedì», «il 3 marzo di ogni anno»
String quandoCade(Cadenza c, DateTime inizio) {
  final legame = c.ogni == 1 ? ' di' : ',', ogni = ogniQuanto(c).toLowerCase();
  return switch (c.unita) {
    Unita.settimana when c.ogni == 1 => 'ogni ${nomeGiorno(inizio)}',
    Unita.settimana => '${inizio.weekday == DateTime.sunday ? 'la' : 'il'} ${nomeGiorno(inizio)}, $ogni',
    Unita.mese => '${_il(inizio.day)}$legame $ogni',
    Unita.anno => '${_il(inizio.day)} ${mesi[inizio.month - 1]}$legame $ogni',
  };
}

/// «oggi», «domani», «ieri», «il 1° febbraio», «l'8 marzo 2028»: l'anno solo se non è questo.
String ilDi(DateTime d, DateTime oggi) => giorniTra(d, oggi) == 1 ? 'ieri' : _di(d, oggi, 'oggi', 'domani', 'il', 'l');

/// «da oggi», «da domani», «dal 1° febbraio», «dall'8 marzo 2028»
String dalDi(DateTime d, DateTime oggi) => _di(d, oggi, 'da oggi', 'da domani', 'dal', 'dall');

/// «di oggi», «di domani», «del 1° febbraio», «dell'8 marzo 2028»
String delDi(DateTime d, DateTime oggi) => _di(d, oggi, 'di oggi', 'di domani', 'del', 'dell');

/// «a oggi», «a domani», «al 1° febbraio», «all'8 marzo 2028»
String alDi(DateTime d, DateTime oggi) => _di(d, oggi, 'a oggi', 'a domani', 'al', 'all');

String _di(DateTime d, DateTime oggi, String seOggi, String seDomani, String con, String conApostrofo) =>
    switch (giorniTra(oggi, d)) {
      0 => seOggi,
      1 => seDomani,
      _ => '${_numero(d.day, con, conApostrofo)} ${mesi[d.month - 1]}${d.year == oggi.year ? '' : ' ${d.year}'}',
    };

/// «il 5», «il 1°», «l'8»
String _numero(int giorno, String con, String conApostrofo) => switch (giorno) {
  1 => '$con 1°',
  8 || 11 => "$conApostrofo'$giorno",
  _ => '$con $giorno',
};

String _il(int giorno) => _numero(giorno, 'il', 'l');

/// «scade il 20», «scade domani», «scaduta ieri», «scaduta il 28 dicembre»: il mese solo se non è questo.
String quandoScade(DateTime d, DateTime oggi) {
  final fa = giorniTra(d, oggi);
  final questoMese = AnnoMese.di(d) == AnnoMese.di(oggi);
  final giorno = fa.abs() <= 1 ? ilDi(d, oggi) : '${_il(d.day)}${questoMese ? '' : ' ${mesi[d.month - 1]}'}';
  return '${fa > 0 ? 'scaduta' : 'scade'} $giorno';
}

/// «16 giorni», «1 giorno», «oggi»
String giorniRimasti(DateTime d, DateTime oggi) => switch (giorniTra(oggi, d)) {
  <= 0 => 'oggi',
  1 => '1 giorno',
  final n => '$n giorni',
};

/// «Da novembre costa 2 euro in più». Se è cambiato questo mese, o deve ancora cambiare, si dice il giorno.
String cambioDiPrezzo(Variazione v, DateTime oggi) {
  final prima = AnnoMese.di(v.dal).compareTo(AnnoMese.di(oggi)) < 0, differenza = v.dopo - v.prima;
  final da = prima ? 'da ${mesi[v.dal.month - 1]}' : dalDi(v.dal, oggi);
  return '${maiuscola(da)} costa ${_quantiEuro(differenza.abs())} in ${differenza > 0 ? 'più' : 'meno'}';
}

/// «2 euro», «1 euro», «50 centesimi», «1,50 euro»
String _quantiEuro(int centesimi) => switch (centesimi) {
  1 => '1 centesimo',
  < 100 => '$centesimi centesimi',
  _ => '${centesimi % 100 == 0 ? euroTondi(centesimi) : euro(centesimi)} euro',
};

/// La prossima scadenza di [voce] salvandola adesso, o null se non ce n'è più. [prima] è com'è sul server.
DateTime? prossimaDopo(Ricorrente voce, {Ricorrente? prima, required DateTime oggi}) =>
    _prossime(voce, prima, oggi).firstOrNull;

Iterable<DateTime> _prossime(Ricorrente voce, Ricorrente? prima, DateTime oggi) {
  final prossima = prima?.prossima, domani = piuGiorni(oggi, 1);
  final uguali = prima != null && prima.cadenza == voce.cadenza && prima.inizio == voce.inizio;
  final dal = uguali && prossima != null
      // il server sa quali ha già registrato
      ? prossima
      // cambiando il giorno si riparte da oggi, a meno che oggi non sia già stata registrata
      : prossima != null && prossima.isAfter(oggi) && _cade(prima!, oggi)
      ? domani
      : oggi;
  return voce.cadenza.date(voce.inizio, dal: dal, fine: voce.fine);
}

bool _cade(Ricorrente voce, DateTime giorno) => voce.cadenza.date(voce.inizio, dal: giorno, fine: giorno).isNotEmpty;

/// Quello che succederà salvando, in parole: «Si registra da sola il 5 di ogni mese, la prima volta il 5 febbraio.»
/// [prima] è la voce com'è adesso, se c'è già.
String cheSuccede(Ricorrente voce, {Ricorrente? prima, required DateTime oggi}) {
  final date = _prossime(voce, prima, oggi), prossima = date.firstOrNull, poi = date.skip(1).firstOrNull;
  if (prossima == null) {
    return prima == null
        ? 'Così finisce prima di cominciare: sposta la fine, o toglila.'
        : 'Finisce qui: da adesso non si registra più niente.';
  }
  if (_prezzoDiAdesso(voce, prima, oggi) case final adesso?) {
    return 'Da ${euro(adesso, simbolo: true)} a ${euro(voce.importo!, simbolo: true)} ${dalDi(prossima, oggi)}. '
        "Le spese già registrate restano com'erano.";
  }

  final fa = voce.variabile ? 'Scade' : 'Si registra da sola';
  final corto = _mesiCorti(voce);
  final volta = '${prima == null ? 'la prima volta' : 'la prossima volta'} ${ilDi(prossima, oggi)}';
  final frasi = [
    if (poi == null)
      '$fa una volta sola, ${ilDi(prossima, oggi)}'
    else if (corto == null && voce.cadenza.ogni == 1)
      '$fa ${quandoCade(voce.cadenza, voce.inizio)}, $volta'
    else ...[
      '$fa ${quandoCade(voce.cadenza, voce.inizio)}${corto == null ? '' : ', $corto'}',
      '${maiuscola(volta)}${voce.cadenza.ogni == 1 ? '' : ', poi ${ilDi(poi, oggi)}'}',
    ],
    if (poi != null && voce.fine != null) "L'ultima ${ilDi(date.last, oggi)}",
    if (voce.variabile)
      giorniTra(oggi, prossima) > _anticipo
          ? "L'importo te lo chiedo una settimana prima"
          : "L'importo te lo chiedo subito${poi == null ? '' : ', e poi sempre una settimana prima'}",
    if (prima == null && voce.inizio.isBefore(oggi)) 'Le date già passate non si aggiungono',
  ];
  return '${frasi.join('. ')}.';
}

/// Da quanti giorni prima si chiede l'importo di una voce che cambia.
const _anticipo = 7;

/// Quanto costa adesso, se si sta cambiando solo il prezzo; se no null.
int? _prezzoDiAdesso(Ricorrente voce, Ricorrente? prima, DateTime oggi) {
  if (prima == null || voce.variabile || prima.variabile) return null;
  if (voce.cadenza != prima.cadenza || voce.inizio != prima.inizio || voce.fine != prima.fine) return null;
  final adesso = switch (prima.variazione) {
    // un prezzo già cambiato ma non ancora arrivato
    final v? when v.dal.isAfter(oggi) => v.prima,
    _ => prima.importo,
  };
  return voce.importo == prima.importo || voce.importo == adesso ? null : adesso;
}

/// Se il giorno di partenza non c'è in tutti i mesi, dove cade quando manca.
String? _mesiCorti(Ricorrente voce) {
  // Quattro anni bastano: poi febbraio e i mesi di trenta giorni si ripetono uguali
  final giorno = voce.inizio.day, mai = giorno <= 28 || voce.cadenza.unita == Unita.settimana;
  if (mai || !Iterable.generate(48, (n) => voce.cadenza.data(voce.inizio, n)).any((d) => d.day != giorno)) return null;
  return voce.cadenza.unita == Unita.anno ? 'il 28 negli anni in cui manca' : "nei mesi corti l'ultimo giorno";
}
