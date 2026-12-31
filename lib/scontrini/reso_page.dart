import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import 'foto_page.dart';
import 'parti_scontrino.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Lo scontrino che il negozio dà quando si rende qualcosa, fotografato: di che cosa è il reso. Gli articoli si segnano sullo
/// scontrino d'acquisto, che per tutto il resto vale ancora.
class ResoPage extends ConsumerStatefulWidget {
  const ResoPage(
    this.foglio, {
    super.key,
    required this.cestino,
    this.errore,
    required this.onNonLoE,
    required this.onScarta,
  });

  final Scontrino foglio;
  final Widget cestino;

  /// Perché non è riuscito quello che si è toccato, o null.
  final String? errore;

  /// Non è un reso: lo si controlla come un acquisto.
  final VoidCallback? onNonLoE;
  final VoidCallback? onScarta;

  @override
  ConsumerState<ResoPage> createState() => _ResoPageState();
}

class _ResoPageState extends ConsumerState<ResoPage> {
  /// Vero quando si è detto che quello proposto non è lui: allora si scelgono gli altri.
  bool _unAltro = false;

  /// Sullo scontrino d'acquisto, con gli articoli già scelti. Tornando indietro se ne può provare un altro; segnato, si resta lì. Uno
  /// che aspetta ancora prima si conferma, e poi si torna qui.
  Future<void> _apri(Acquisto a) async {
    final router = GoRouter.of(context);
    if (!a.confermato) return router.push<void>('/scontrino/${a.id}');
    final segnato = await router.push<bool>('/scontrino/${a.id}/spesa?reso=${widget.foglio.id}');
    if (segnato == true) router.pushReplacement('/scontrino/${a.id}/spesa');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.foglio, oggi = ref.watch(oggiProvider), acquisti = s.reso!.acquisti;
    final visto = s.controllo('doppione'), altro = visto?.altro;
    final segnatoIn = visto?.esito == Esito.male ? altro : null;
    final sicuro = _unAltro || segnatoIn != null ? null : acquisti.where((a) => a.sicuro).firstOrNull;
    // Dove è già segnato è un acquisto; se aspettano tutti e due è l'altra foto dello stesso foglio
    final spesa = altro != null && ref.watch(scontrinoProvider(altro)).value?.reso == null;
    void apriAltro() => context.push('/scontrino/$altro${spesa ? '/spesa' : ''}');
    // Sotto la foto quello che se n'è letto: se è sbagliato si vede subito
    final letto = [
      if (s.totale != null) euro(s.totale!, simbolo: true),
      if (s.data != null) giornoEOra(s.data!, s.ora, oggi),
    ].join(' · ');
    // Confermato l'acquisto si rilegge: finché non arriva, qui c'è ancora scritto che aspetta
    final rilegge = ref.watch(scontrinoProvider(s.id)).isLoading;
    final (titolo, testo) = segnatoIn != null
        ? (visto!.frase, 'È lo stesso foglio: un reso si segna una volta sola.')
        : acquisti.isEmpty
        ? (
            "Non trovo lo scontrino d'acquisto",
            'Forse non è tra i tuoi. Se c\'è aprilo da «Cerca», tocca «Ho reso qualcosa», e poi scarta questo.',
          )
        : sicuro == null
        ? ('Di quale scontrino è il reso?', _unAltro ? 'Scegli quello giusto.' : 'Non ne sono sicuro: scegli tu quale.')
        : sicuro.confermato
        ? ('Ho trovato lo scontrino d\'acquisto', _checosa(sicuro))
        : ('Lo scontrino d\'acquisto aspetta ancora', 'Prima confermalo, e poi segna il reso.');
    return Pagina(
      titolo: 'Scontrino di un reso',
      azioni: [widget.cestino],
      piede: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FraseInFondo(widget.errore, allarme: true),
          if (segnatoIn != null)
            DuePulsanti(
              Pulsante('Apri quello', alto: 56, onTap: apriAltro),
              Pulsante('Scarta questo', alto: 56, primario: false, onTap: widget.onScarta),
            )
          else if (sicuro != null)
            Pulsante(
              sicuro.confermato ? 'Segna il reso' : 'Controllalo',
              alto: 56,
              onTap: rilegge ? null : () => _apri(sicuro),
            )
          else if (acquisti.isEmpty)
            Pulsante('Cerca', alto: 56, onTap: () => context.go('/cerca')),
        ],
      ),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.foto.isNotEmpty) ...[
            Container(
              height: MediaQuery.sizeOf(context).height * .34,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: Sistem.riquadro, borderRadius: BorderRadius.circular(Sistem.raggio)),
              child: VistaFoto(s.foto),
            ),
            const SizedBox(height: 8),
          ],
          if (letto.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(letto, style: Stile.testo(13, colore: Sistem.tenue)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Messaggio(titolo: titolo, testo: testo),
          ),
          if (segnatoIn == null && altro != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '${visto!.frase}: guardalo, prima di segnarlo.',
                style: Stile.testo(14, colore: Sistem.forte),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Collegamento('Apri quello', onTap: apriAltro),
            ),
          ],
          if (segnatoIn == null && acquisti.isNotEmpty) ...[
            const SizedBox(height: 14),
            Scheda(
              righe: [
                for (final a in sicuro == null ? acquisti : [sicuro])
                  RigaIcona(
                    Icone.scontrino,
                    [a.nome ?? 'Scontrino', if (a.totale != null) euro(a.totale!, simbolo: true)].join(', '),
                    sotto: [
                      if (a.data != null) giornoEOra(a.data!, a.ora, oggi),
                      if (a.numero != null) 'n. ${a.numero}',
                    ].join(' · '),
                    dopo: const Icona(Icone.avanti, lato: 18),
                    onTap: rilegge ? null : () => _apri(a),
                  ),
              ],
            ),
          ],
          if (segnatoIn == null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (sicuro != null && acquisti.length > 1)
                  Collegamento('È di un altro scontrino', onTap: () => setState(() => _unAltro = true)),
                Collegamento('Non è un reso', onTap: widget.onNonLoE),
              ],
            ),
        ],
      ),
    );
  }

  /// «Un articolo da segnare come reso. Per gli altri lo scontrino vale ancora.»
  static String _checosa(Acquisto a) => switch (a.righe.length) {
    0 when a.giaResi.isNotEmpty => 'Quello che hai reso risulta già segnato.',
    0 => 'Guarda che cosa hai reso: per tutto il resto lo scontrino vale ancora.',
    1 => 'C\'è un articolo da segnare come reso. Per gli altri lo scontrino vale ancora.',
    final n => 'Ci sono $n articoli da segnare come resi. Per gli altri lo scontrino vale ancora.',
  };
}
