// I conti di uno scontrino: quantità, somma degli articoli, le due parti, quanto torna indietro con un reso. Sono gli
// stessi che rifà il server; qui servono per mostrarli mentre si corregge.
import 'dart:math';

import 'scontrino.dart';

/// 2000 → «2», 2500 → «2,5», 1250 → «1,25»
String quantita(int millesimi) {
  final decimali = (millesimi % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
  return '${millesimi ~/ 1000}${decimali.isEmpty ? '' : ',$decimali'}';
}

/// Una quantità scritta a mano: «2», «2,5», «0.750». Null se non lo è, o se è zero.
int? millesimi(String testo) {
  final m = RegExp(r'^(\d{1,5})(?:[.,](\d{1,3}))?$').firstMatch(testo.trim());
  if (m == null) return null;
  final n = int.parse(m[1]!) * 1000 + int.parse((m[2] ?? '').padRight(3, '0'));
  return n == 0 ? null : n;
}

/// [quanti] pezzi a [prezzo] l'uno.
int _perQuanti(int prezzo, int quanti) => (prezzo * quanti / 1000).round();

/// Il prezzo di uno, anche se sullo scontrino c'è solo quello della riga.
int prezzoDi(Articolo a) => a.prezzo ?? ((a.importo + a.sconto) * 1000 / max(1, a.quantita)).round();

/// Cambiando quanti sono, o quanto costa uno, l'importo della riga viene dietro. Cambiando l'importo viene dietro il
/// prezzo: chi lo corregge legge quello che c'è scritto in fondo alla riga.
Articolo conQuantita(Articolo a, int quanti) =>
    a.con(quantita: quanti, prezzo: prezzoDi(a), importo: _perQuanti(prezzoDi(a), quanti) - a.sconto);
Articolo conPrezzo(Articolo a, int prezzo) => a.con(prezzo: prezzo, importo: _perQuanti(prezzo, a.quantita) - a.sconto);
Articolo conImporto(Articolo a, int importo) =>
    a.con(importo: importo, prezzo: ((importo + a.sconto) * 1000 / a.quantita).round());

int somma(Iterable<Articolo> articoli) => articoli.fold(0, (n, a) => n + a.importo);

/// Quanto vale ognuna delle due parti: la somma dei suoi articoli, e quello che manca o avanza va alla più grande. Come
/// fa il server, così le due spese fanno sempre il totale.
(int, int) importiParti(int totale, List<Articolo> articoli) {
  final prima = somma(articoli.where((a) => a.parte == 0)), seconda = somma(articoli.where((a) => a.parte == 1));
  final resto = totale - prima - seconda;
  return prima >= seconda ? (prima + resto, seconda) : (prima, seconda + resto);
}

/// Quanto torna indietro rendendo [quanti] pezzi di [a]. Si guarda anche che cosa è già stato reso: così, un pezzo alla
/// volta, alla fine è tornato proprio l'importo della riga, senza un centesimo di resto.
int rimborsoDi(Articolo a, int quanti) {
  int fino(int resi) => (a.importo * resi / a.quantita).round();
  return fino(a.resi + quanti) - fino(a.resi);
}
