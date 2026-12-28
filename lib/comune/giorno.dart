// Giorni e mesi, in italiano. Un giorno è un DateTime locale a mezzanotte; i conti si fanno sui giorni del
// calendario e mai sulle ore, così il cambio dell'ora legale non ne fa sparire uno.

const mesi = [
  'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', //
  'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
];

/// Da lunedì, come [DateTime.weekday] meno uno.
const giorniSettimana = ['lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', 'domenica'];

DateTime giorno(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime piuGiorni(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Quanti giorni di calendario da [da] ad [a]; negativo se [a] viene prima.
int giorniTra(DateTime da, DateTime a) =>
    DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(da.year, da.month, da.day)).inDays;

/// 2027-01-16
String iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Il contrario di [iso]; [FormatException] se non è una data vera.
DateTime daIso(String s) {
  final d = DateTime.parse(s);
  if (iso(d) != s) throw FormatException('data non valida', s);
  return DateTime(d.year, d.month, d.day);
}

String nomeGiorno(DateTime d) => giorniSettimana[d.weekday - 1];

/// «oggi», «ieri», «venerdì 15», «3 dicembre», «3 dicembre 2025»: il modo più corto che non confonde.
String quando(DateTime d, DateTime oggi) {
  final fa = giorniTra(d, oggi);
  if (fa == 0) return 'oggi';
  if (fa == 1) return 'ieri';
  if (d.year == oggi.year && d.month == oggi.month) return '${nomeGiorno(d)} ${d.day}';
  if (d.year == oggi.year) return '${d.day} ${mesi[d.month - 1]}';
  return '${d.day} ${mesi[d.month - 1]} ${d.year}';
}

String maiuscola(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Un mese di un anno: gennaio 2027.
class AnnoMese implements Comparable<AnnoMese> {
  const AnnoMese(this.anno, this.mese) : assert(mese >= 1 && mese <= 12);

  AnnoMese.di(DateTime d) : this(d.year, d.month);

  /// Da «2027-01»; [FormatException] se non lo è.
  factory AnnoMese.da(String s) {
    final m = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(s);
    if (m == null) throw FormatException('mese non valido', s);
    return AnnoMese(int.parse(m[1]!), int.parse(m[2]!));
  }

  final int anno, mese;

  AnnoMese get prima => mese == 1 ? AnnoMese(anno - 1, 12) : AnnoMese(anno, mese - 1);
  AnnoMese get dopo => mese == 12 ? AnnoMese(anno + 1, 1) : AnnoMese(anno, mese + 1);

  bool contiene(DateTime d) => d.year == anno && d.month == mese;

  /// «gennaio»
  String get nome => mesi[mese - 1];

  /// «a gennaio», «ad aprile»
  String get aNome => '${nome.startsWith('a') ? 'ad' : 'a'} $nome';

  @override
  int compareTo(AnnoMese altro) => (anno * 12 + mese).compareTo(altro.anno * 12 + altro.mese);

  @override
  bool operator ==(Object other) => other is AnnoMese && other.anno == anno && other.mese == mese;

  @override
  int get hashCode => Object.hash(anno, mese);

  /// 2027-01, come lo vuole il server.
  @override
  String toString() => '${anno.toString().padLeft(4, '0')}-${mese.toString().padLeft(2, '0')}';
}
