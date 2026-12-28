// Le garanzie dette a parole: quanto resta, fino a quando, e da chi andare se la cosa si rompe.
import '../comune/giorno.dart';
import '../comune/parole.dart';
import '../ricorrenti/frasi.dart' show alDi;
import 'garanzia.dart';

/// «25 giorni», «7 mesi», «4 anni», «oggi»: quanto manca a [fine], come lo si direbbe.
String quantoResta(DateTime fine, DateTime oggi) {
  final giorni = giorniTra(oggi, fine), mesi = mesiTra(oggi, fine);
  if (giorni <= 0) return 'oggi';
  if (mesi < 2) return giorni == 1 ? '1 giorno' : '$giorni giorni';
  return mesi < 36 ? '$mesi mesi' : '${mesi ~/ 12} anni';
}

/// «2 anni», «18 mesi», «2 anni, più 1»: quanto dura in tutto.
String quantoDura(Garanzia g) {
  final mesi = g.mesi ?? mesiTra(g.consegnata, g.fine!);
  final detti = switch (mesi) {
    0 => 'meno di un mese',
    1 => '1 mese',
    12 => '1 anno',
    _ => mesi % 12 == 0 ? '${mesi ~/ 12} anni' : '$mesi mesi',
  };
  return g.allungata ? '$detti, più 1' : detti;
}

/// «Euronics, fino al 28 novembre», «5 anni della marca, fino al 20 ottobre 2028», «Fino al 2 settembre»
String fraseRiga(Garanzia g, DateTime oggi) {
  final chi = g.dellaMarca ? '${quantoDura(g)} della marca' : g.negozio;
  return maiuscola([if (chi.isNotEmpty) chi, 'fino ${alDi(g.finoAl, oggi)}'].join(', '));
}

/// «Finita a settembre, il libretto c'è»
String fraseFinita(Garanzia g, DateTime oggi) =>
    "Finita ${aMese(g.finoAl, oggi)}${g.libretto.isNotEmpty || g.di('libretto').isNotEmpty ? ", il libretto c'è" : ''}";

/// Da quando a una garanzia mancano pochi giorni, e conviene guardare se la cosa ha qualcosa che non va.
const giorniPerFarlaVedere = 60;

/// La frase della prima che finisce: fino a quando, e che cosa farne adesso.
String chePrima(Garanzia g, DateTime oggi) {
  final fino = 'Fino ${alDi(g.finoAl, oggi)}.', marca = g.legge.isBefore(oggi);
  final chi = marca
      ? 'la marca'
      : g.negozio.isEmpty
      ? 'il negozio'
      : g.negozio;
  if (giorniTra(oggi, g.finoAl) > giorniPerFarlaVedere) return '$fino Se si rompe risponde $chi.';
  final dove = marca
      ? "senti adesso l'assistenza della marca"
      : g.negozio.isEmpty
      ? 'torna adesso nel negozio'
      : 'torna adesso da ${g.negozio}';
  return '$fino Se ha qualcosa che non va, $dove.';
}

/// Da chi andare se si rompe, in tre pezzi: quello in mezzo è il nome del negozio, che si vede di più.
(String, String, String) daChiAndare(Garanzia g, DateTime oggi) {
  if (g.finita(oggi)) return ('La garanzia è finita: se si rompe, la riparazione si paga.', '', '');
  if (g.legge.isBefore(oggi)) {
    return ('Il negozio non ne risponde più. Fino ${alDi(g.finoAl, oggi)} risponde la marca.', '', '');
  }
  // Con una riparazione, o per una cosa usata, non sono due anni
  final quanto = g.legge == piuMesi(g.consegnata, mesiDiLegge) ? 'per due anni' : 'fino ${alDi(g.legge, oggi)}';
  return g.negozio.isEmpty
      ? ('Vai nel negozio dove hai comprato: $quanto risponde lui, non la marca.', '', '')
      : ('Vai da ', g.negozio, ': $quanto risponde il negozio, non la marca.');
}

/// Che cosa cambia segnando una riparazione, o che cosa ha cambiato quella segnata.
String fraseRiparazione(Garanzia g, DateTime oggi) {
  if (g.riparata case final quando?) {
    final il = maiuscola(ilGiornoEMese(quando, oggi));
    return g.allungata ? '$il: 12 mesi in più' : '$il: la fine resta la stessa';
  }
  if ((g.comprata ?? g.consegnata).isBefore(allungabiliDal)) {
    return 'Comprata prima del 31 luglio 2026: la fine resta la stessa';
  }
  if (!g.allungabile) return 'I due anni del negozio sono passati: la fine resta la stessa';
  return piuMesi(g.legge, mesiInPiu).isAfter(g.finoAl)
      ? 'In garanzia la allunga di 12 mesi, una volta sola'
      : 'Il negozio ne risponde per altri 12 mesi, una volta sola';
}

/// Perché dura tanto, detto sotto la scelta: «Sono i due anni di legge.»
String fraseDurata(Garanzia g) {
  final due = piuMesi(g.consegnata, mesiDiLegge);
  if (g.allungata) return 'Ci sono anche i 12 mesi della riparazione.';
  if (g.finoAl == due) return 'Sono i due anni di legge.';
  return g.finoAl.isBefore(due)
      ? 'Meno di due anni: vale per le cose usate.'
      : 'I primi due anni sono di legge, gli altri della marca.';
}

/// Il nome di una cosa dallo scontrino: al massimo [lungo] lettere, e senza tagliare le parole.
String nomeCorto(String scritto, [int lungo = 60]) {
  final t = scritto.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.length <= lungo) return t;
  final spazio = t.lastIndexOf(' ', lungo);
  return t.substring(0, spazio > lungo ~/ 2 ? spazio : lungo).replaceAll(RegExp(r'[\s,;.:(–-]+$'), '');
}

/// «Libretto», «Etichetta»: come si chiama un documento.
String nomeDelDocumento(String genere) => switch (genere) {
  'libretto' => 'Libretto',
  'etichetta' => 'Etichetta',
  'prova' => "Prova d'acquisto",
  _ => 'Altro documento',
};

/// «PDF, 1,2 MB», «Foto, 340 KB»
String cheFile(DocumentoGaranzia d) {
  final kb = (d.byte / 1024).ceil();
  final peso = kb < 1024 ? '$kb KB' : '${(kb / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
  return '${d.pdf ? 'PDF' : 'Foto'}, $peso';
}

/// «Modello LV-600, matricola 0324 118 552»; vuota se non si sa.
String modelloEMatricola(Garanzia g) => maiuscola(
  [if (g.modello.isNotEmpty) 'modello ${g.modello}', if (g.matricola.isNotEmpty) 'matricola ${g.matricola}'].join(', '),
);
