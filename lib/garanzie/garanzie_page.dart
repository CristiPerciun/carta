import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../comune/viste.dart';
import '../mese/riquadri.dart';
import '../progetti/pezzi.dart';
import 'frasi.dart';
import 'garanzia.dart';
import 'garanzie.dart';
import 'pezzi.dart';

/// Le cose comprate, fino a quando sono coperte. In alto la prima che finisce, con che cosa farne; poi le altre, e in fondo
/// quelle finite: il loro libretto serve ancora.
class GaranziePage extends ConsumerStatefulWidget {
  const GaranziePage({super.key});

  @override
  ConsumerState<GaranziePage> createState() => _GaranziePageState();
}

class _GaranziePageState extends ConsumerState<GaranziePage> {
  bool _provo = false;

  Future<void> _riprova() async {
    setState(() => _provo = true);
    await ref.read(garanzieProvider).rileggi();
    if (mounted) setState(() => _provo = false);
  }

  void _nuova() => context.push('/garanzie/nuova');

  @override
  Widget build(BuildContext context) {
    final vista = ref.watch(vistaGaranzieProvider), v = vista.value;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(garanzieProvider).rileggi(),
        child: SingleChildScrollView(
          primary: true,
          physics: const AlwaysScrollableScrollPhysics(),
          child: Colonna(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(header: true, child: Text('Garanzie', style: Stile.titolo(28))),
                      ),
                      PulsanteIcona(Icone.piu, etichetta: 'Nuova garanzia', onTap: _nuova),
                    ],
                  ),
                ),
                const Viste(Viste.progetti, qui: '/garanzie'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: v != null && v.garanzie.isNotEmpty
                      ? _Elenco(v)
                      : Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: _altrimenti(vista)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _altrimenti(AsyncValue<VistaGaranzie> vista) => vista.hasError
      ? Messaggio(
          titolo: 'Le garanzie non arrivano',
          testo: fraseErrore(vista.error),
          azione: _provo ? 'Provo…' : 'Riprova',
          onAzione: _provo ? null : _riprova,
        )
      : vista.hasValue
      ? Messaggio(
          titolo: 'Ancora nessuna garanzia',
          testo:
              'Qui stanno le cose che possono rompersi: fino a quando sono coperte, chi ne risponde, lo scontrino e il '
              'libretto. Da una spesa basta toccare «Tieni la garanzia».',
          azione: 'Aggiungi la prima',
          onAzione: _nuova,
        )
      : DopoUnAttimo(
          child: Text('Leggo le garanzie…', style: Stile.testo(14, colore: Sistem.tenue)),
        );
}

class _Elenco extends ConsumerWidget {
  const _Elenco(this.vista);

  final VistaGaranzie vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oggi = ref.watch(oggiProvider);
    // L'ordine è quello del servizio, ma senza rete l'elenco può essere di giorni fa: qualcuna intanto è finita
    final inCorso = [
      for (final g in vista.garanzie)
        if (!g.finita(oggi)) g,
    ];
    final finite = [
      for (final g in vista.garanzie)
        if (g.finita(oggi)) g,
    ]..sort((a, b) => b.finoAl.compareTo(a.finoAl));
    void apri(Garanzia g) => context.push('/garanzie/${g.id}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vista.vecchia)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: DatiDiPrima('Il Raspberry non risponde: dati ${diQuando(vista.quando, oggi)}'),
          ),
        if (inCorso.firstOrNull case final prima?)
          _Prima(prima, oggi: oggi, onTap: () => apri(prima))
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('Adesso niente è in garanzia.', style: Stile.testo(14, colore: Sistem.medio)),
          ),
        if (inCorso.length > 1) ...[
          const Titoletto('In garanzia', sotto: 'La barretta è quello che resta'),
          Scheda(
            righe: [
              for (final g in inCorso.skip(1))
                RigaGaranzia(
                  g.nome,
                  fraseRiga(g, oggi),
                  onTap: () => apri(g),
                  dopo: _Resta(g, oggi: oggi),
                ),
            ],
          ),
        ],
        if (finite.isNotEmpty) ...[
          const Titoletto('Finite'),
          Scheda(
            righe: [
              for (final g in finite)
                RigaGaranzia(
                  g.nome,
                  fraseFinita(g, oggi),
                  onTap: () => apri(g),
                  dopo: const Icona(Icone.avanti, lato: 18),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// La prima che finisce: quanto manca, e che cosa farne. Il nome apre la sua pagina, il pulsante quello che si mostra al
/// negozio.
class _Prima extends StatelessWidget {
  const _Prima(this.garanzia, {required this.oggi, required this.onTap});

  final Garanzia garanzia;
  final DateTime oggi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = garanzia, prova = provaDi(g);
    return Riquadro(
      margini: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Premibile(
            onTap: onTap,
            anelloDentro: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  QuantoResta('La prima che finisce', g.nome, resta: quantoResta(g.finoAl, oggi)),
                  const SizedBox(height: 14),
                  Text(chePrima(g, oggi), style: Stile.testo(14, colore: Sistem.medio)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: prova == null
                ? Pulsante('Vedi che cosa fare', primario: false, onTap: onTap)
                : Pulsante(mostraProva(g), onTap: () => context.push(prova)),
          ),
        ],
      ),
    );
  }
}

/// «22 mesi», e sotto la barretta. Sono larghe uguali in tutte le righe: così si confrontano.
class _Resta extends StatelessWidget {
  const _Resta(this.garanzia, {required this.oggi});

  final Garanzia garanzia;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Il posto di «45 giorni», la più lunga
    width: MediaQuery.textScalerOf(context).scale(9 * .6 * 14) + 1,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(quantoResta(garanzia.finoAl, oggi), textAlign: TextAlign.end, maxLines: 1, style: Stile.numeri(14)),
        const SizedBox(height: 5),
        BarraResta(garanzia.resta(oggi), alta: 4),
      ],
    ),
  );
}
