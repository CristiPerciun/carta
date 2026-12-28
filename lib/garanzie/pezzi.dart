// Quello che l'elenco e la pagina di una garanzia hanno uguale: quanto resta in grande, e che cosa si mostra al negozio.
import 'package:flutter/material.dart';

import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../ricorrenti/frasi.dart' show alDi;
import 'frasi.dart';
import 'garanzia.dart';

/// Una scritta piccola, quella grande sotto, e a destra quanto resta: «In garanzia fino al», «4 dicembre 2028», «22 mesi».
class QuantoResta extends StatelessWidget {
  const QuantoResta(this.sopra, this.grande, {super.key, this.resta});

  final String sopra, grande;

  /// «25 giorni», «22 mesi»: il numero va in grande. Null, o senza numero: non si dice.
  final String? resta;

  /// Fino a quando è coperta una cosa: «In garanzia fino al 4 dicembre 2028». Se è finita non resta niente.
  factory QuantoResta.finoAl(DateTime fine, DateTime oggi) {
    final (prima, giorno) = staccaGiorno(alDi(fine, oggi));
    final finita = fine.isBefore(oggi);
    return QuantoResta(
      finita ? "La garanzia è finita ${prima == 'al' ? 'il' : "l'"}" : 'In garanzia fino $prima',
      giorno,
      resta: finita ? null : quantoResta(fine, oggi),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pezzi = resta?.split(' ');
    return MergeSemantics(
      child: SizedBox(
        width: double.infinity,
        // Ai due lati, o uno sotto l'altro se non ci stanno
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sopra, style: Stile.nome(14)),
                ParoleIntere(grande, stile: Stile.titolo(22).copyWith(height: 1.5)),
              ],
            ),
            if (pezzi != null && pezzi.length == 2)
              Text.rich(
                TextSpan(
                  text: pezzi.first,
                  style: Stile.numeri(28),
                  children: [
                    TextSpan(
                      text: ' ${pezzi.last}',
                      style: Stile.testo(13, colore: Sistem.medio),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// La pagina con quello che si mostra al negozio: la scheda dello scontrino, o la prova d'acquisto allegata. Null se non c'è
/// niente da mostrare.
String? provaDi(Garanzia g) => g.scontrino != null
    ? '/scontrino/${g.scontrino}/cassa'
    : switch (g.di('prova').firstOrNull) {
        final d? => fileDi(g, d),
        null => null,
      };

/// La pagina con un documento.
String fileDi(Garanzia g, DocumentoGaranzia d) => '/garanzie/${g.id}/file/${d.id}';

/// «Mostra lo scontrino», «Mostra la prova d'acquisto»; [corto] per quando il posto è poco.
String mostraProva(Garanzia g, {bool corto = false}) =>
    g.scontrino == null && !corto ? "Mostra la prova d'acquisto" : 'Mostra ${corto ? '' : 'lo '}scontrino';

/// Quanto ne resta, disegnato. Solo da vedere: lo dicono già le parole accanto.
class BarraResta extends StatelessWidget {
  const BarraResta(this.parte, {super.key, required this.alta, this.passata = Sistem.n700, this.spazio = 0});

  /// Quello che resta, da 0 a 1.
  final double parte;
  final double alta;

  /// Il colore di quello che è già passato, e lo spazio tra i due pezzi.
  final Color passata;
  final double spazio;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(alta / 3),
      child: SizedBox(
        height: alta,
        child: LayoutBuilder(
          builder: (context, c) {
            // Quello che c'è si vede sempre, anche se è pochissimo
            final resta = parte <= 0 ? 0.0 : (c.maxWidth * parte).clamp(4.0, c.maxWidth);
            final passato = (c.maxWidth - resta - (resta > 0 ? spazio : 0)).clamp(0.0, c.maxWidth);
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(
                  width: passato,
                  height: alta,
                  child: ColoredBox(color: passata),
                ),
                SizedBox(
                  width: resta,
                  height: alta,
                  child: const ColoredBox(color: Sistem.muschio),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Una riga dell'elenco: che cos'è, e a destra quello che serve. Si tocca tutta.
class RigaGaranzia extends StatelessWidget {
  const RigaGaranzia(this.sopra, this.sotto, {super.key, required this.onTap, this.prima, required this.dopo});

  final String sopra, sotto;
  final VoidCallback onTap;
  final Widget? prima;
  final Widget dopo;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    raggio: 0,
    anelloDentro: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          if (prima != null) ...[prima!, const SizedBox(width: 12)],
          Expanded(child: DueRighe(sopra, sotto)),
          const SizedBox(width: 12),
          dopo,
        ],
      ),
    ),
  );
}
