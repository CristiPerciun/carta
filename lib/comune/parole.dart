// Le date e i conti detti a parole, come li scrivono i disegni.
import 'giorno.dart';

/// «1 spesa», «7 spese»
String quanteSpese(int n) => n == 1 ? '1 spesa' : '$n spese';

/// «oggi, sabato 16 gennaio», «giovedì 7 gennaio», «giovedì 31 dicembre 2026»
String giornoIntero(DateTime d, DateTime oggi) {
  final data = '${nomeGiorno(d)} ${d.day} ${mesi[d.month - 1]}${d.year == oggi.year ? '' : ' ${d.year}'}';
  return switch (giorniTra(d, oggi)) {
    0 => 'oggi, $data',
    1 => 'ieri, $data',
    _ => data,
  };
}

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

/// «al 22 gennaio», «all'8 gennaio», «a domani»: fino a quando.
String alGiorno(DateTime d, DateTime oggi) => switch (giorniTra(oggi, d)) {
  0 => 'a oggi',
  1 => 'a domani',
  _ => "${_conApostrofo(d.day) ? "all'" : 'al '}${d.day} ${mesi[d.month - 1]}",
};

bool _conApostrofo(int giorno) => giorno == 8 || giorno == 11;

bool _cifra(String s) => s.startsWith(RegExp(r'\d'));
