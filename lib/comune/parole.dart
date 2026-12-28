// Le date e i conti detti a parole, come li scrivono i disegni.
import 'giorno.dart';

/// «1 spesa», «7 spese»
String quanteSpese(int n) => n == 1 ? '1 spesa' : '$n spese';

/// «Un articolo», «Sei articoli», «24 articoli»: a parole finché si leggono in fretta.
String quantiArticoli(int n) => n == 1 ? 'Un articolo' : '${n >= 2 && n <= 20 ? _inLettere[n - 2] : n} articoli';

const _inLettere = [
  'Due', 'Tre', 'Quattro', 'Cinque', 'Sei', 'Sette', 'Otto', 'Nove', 'Dieci', 'Undici', 'Dodici', 'Tredici', //
  'Quattordici', 'Quindici', 'Sedici', 'Diciassette', 'Diciotto', 'Diciannove', 'Venti',
];

/// «oggi, sabato 16 gennaio», «giovedì 7 gennaio», «giovedì 31 dicembre 2026»
String giornoIntero(DateTime d, DateTime oggi) {
  final data = '${nomeGiorno(d)} ${d.day} ${mesi[d.month - 1]}${d.year == oggi.year ? '' : ' ${d.year}'}';
  return switch (giorniTra(d, oggi)) {
    0 => 'oggi, $data',
    1 => 'ieri, $data',
    _ => data,
  };
}

/// «Sabato 16 gennaio, 11:42», «Mercoledì 23 dicembre 2026»: il momento scritto su uno scontrino.
String giornoEOra(DateTime d, String? ora, DateTime oggi) => maiuscola(
  '${nomeGiorno(d)} ${d.day} ${mesi[d.month - 1]}${d.year == oggi.year ? '' : ' ${d.year}'}${ora == null ? '' : ', $ora'}',
);

/// «alle 21:40», «all'1:05»
String alle(DateTime momento) =>
    "${momento.hour == 1 ? "all'1" : 'alle ${momento.hour}'}:${momento.minute.toString().padLeft(2, '0')}";

/// «di ieri alle 21:40», «del 3 dicembre alle 9:05», «dell'8 dicembre alle 9:05»
String diQuando(DateTime momento, DateTime oggi) {
  final q = quando(giorno(momento), oggi);
  final di = !_cifra(q) ? 'di ' : (_conApostrofo(momento.day) ? "dell'" : 'del ');
  return '$di$q ${alle(momento)}';
}

/// «oggi», «domani», «ieri», «il 20», «l'8», «il 3 febbraio»: il giorno di una scadenza. Il mese si dice solo se non è
/// questo, o [conMese].
String ilGiorno(DateTime d, DateTime oggi, {bool conMese = false}) {
  final vicino = switch (giorniTra(oggi, d)) {
    0 => 'oggi',
    1 => 'domani',
    -1 => 'ieri',
    _ => null,
  };
  if (vicino != null) return vicino;
  final mese = !conMese && d.month == oggi.month && d.year == oggi.year ? '' : ' ${mesi[d.month - 1]}';
  return '${_conApostrofo(d.day) ? "l'" : 'il '}${d.day}$mese';
}

/// «al 22 gennaio», «all'8 gennaio», «a domani», «al 16 gennaio 2028»: fino a quando. L'anno si dice se non è questo ed è
/// lontano: qualche negozio dà un anno intero per il reso.
String alGiorno(DateTime d, DateTime oggi) => switch (giorniTra(oggi, d)) {
  0 => 'a oggi',
  1 => 'a domani',
  final n =>
    "${_conApostrofo(d.day) ? "all'" : 'al '}${d.day} ${mesi[d.month - 1]}"
        '${d.year != oggi.year && n.abs() > 180 ? ' ${d.year}' : ''}',
};

/// «al 22 gennaio», «all'8 gennaio», «a domani» in due pezzi: il giorno va in grande, quello che lo precede no.
(String, String) staccaGiorno(String finoA) {
  final m = RegExp(r"^(all'|al|a) ?(.+)$").firstMatch(finoA)!;
  return (m[1]!, m[2]!);
}

/// «dicembre», «marzo 2025»: il mese di una cosa passata. L'anno si dice se non è l'ultima volta che c'è stato quel mese.
String nomeMese(DateTime d, DateTime oggi) {
  final fa = (oggi.year - d.year) * 12 + oggi.month - d.month;
  return '${mesi[d.month - 1]}${fa >= 0 && fa < 12 ? '' : ' ${d.year}'}';
}

/// «13 gennaio», «23 dicembre», «3 marzo 2025»
String giornoEMese(DateTime d, DateTime oggi) => '${d.day} ${nomeMese(d, oggi)}';

/// «il 22 dicembre», «l'8 gennaio», «il 3 marzo 2025»: come [ilGiorno], ma sempre con la data.
String ilGiornoEMese(DateTime d, DateTime oggi) => "${_conApostrofo(d.day) ? "l'" : 'il '}${giornoEMese(d, oggi)}";

/// «a ottobre», «ad agosto», «a marzo 2025»
String aMese(DateTime d, DateTime oggi) => '${d.month == 4 || d.month == 8 ? 'ad' : 'a'} ${nomeMese(d, oggi)}';

bool _conApostrofo(int giorno) => giorno == 8 || giorno == 11;

bool _cifra(String s) => s.startsWith(RegExp(r'\d'));
