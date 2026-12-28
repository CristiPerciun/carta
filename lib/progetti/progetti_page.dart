import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../comune/viste.dart';
import 'pezzi.dart';
import 'progetti.dart';
import 'progetto.dart';
import 'progetto_sheet.dart';

/// Tutti i lavori di casa: quanto sono costati, anno per anno, e a che punto è il budget di ognuno.
class ProgettiPage extends ConsumerStatefulWidget {
  const ProgettiPage({super.key});

  @override
  ConsumerState<ProgettiPage> createState() => _ProgettiPageState();
}

class _ProgettiPageState extends ConsumerState<ProgettiPage> {
  /// Gli ultimi anni che facevano il totale: restano mentre si rileggono.
  Map<int, int>? _anni;
  bool _provo = false;

  Future<void> _riprova() async {
    setState(() => _provo = true);
    await ref.read(progettiProvider).rileggi();
    if (mounted) setState(() => _provo = false);
  }

  @override
  Widget build(BuildContext context) {
    final vista = ref.watch(vistaProgettiProvider), v = vista.value;
    _anni = v?.anni ?? _anni;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(progettiProvider).rileggi(),
        child: SingleChildScrollView(
          primary: true,
          // Anche quando ci sta tutto: altrimenti non si può tirare giù per aggiornare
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
                        child: Semantics(header: true, child: Text('Progetti', style: Stile.titolo(28))),
                      ),
                      PulsanteIcona(Icone.piu, etichetta: 'Nuovo progetto', onTap: () => apriSchedaProgetto(context)),
                    ],
                  ),
                ),
                const Viste(Viste.progetti, qui: '/progetti'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: v == null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: vista.hasError
                              ? Messaggio(
                                  titolo: 'I progetti non arrivano',
                                  testo: fraseErrore(vista.error),
                                  azione: _provo ? 'Provo…' : 'Riprova',
                                  onAzione: _provo ? null : _riprova,
                                )
                              : DopoUnAttimo(
                                  child: Text('Leggo i progetti…', style: Stile.testo(14, colore: Sistem.tenue)),
                                ),
                        )
                      : v.progetti.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Messaggio(
                            titolo: 'Ancora nessun progetto',
                            testo:
                                'Un progetto tiene insieme le spese di un lavoro, come il bagno o il garage, e dice quanto '
                                'resta del suo budget.',
                            azione: 'Crea il primo',
                            onAzione: () => apriSchedaProgetto(context),
                          ),
                        )
                      : _Elenco(v, anni: _anni),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Elenco extends ConsumerWidget {
  const _Elenco(this.vista, {required this.anni});

  final VistaProgetti vista;
  final Map<int, int>? anni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oggi = ref.watch(oggiProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Costo di tutti i lavori', style: Stile.testo(14, colore: Sistem.tenue)),
              SuUnaRiga(euro(vista.totale, simbolo: true), stile: Stile.numeri(34, alto: 1.25)),
              // Quando arrivano non spostano niente: il loro posto c'è già
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(21)),
                child: Wrap(
                  spacing: 20,
                  children: [
                    for (final MapEntry(key: anno, value: speso) in (anni ?? const <int, int>{}).entries)
                      Text.rich(
                        TextSpan(
                          text: '$anno ',
                          children: [
                            TextSpan(
                              text: euro(speso),
                              style: Stile.numeri(14, colore: Sistem.testo),
                            ),
                          ],
                        ),
                        style: Stile.testo(14, colore: Sistem.tenue),
                      ),
                  ],
                ),
              ),
              DatiDiPrima(vista.vecchia ? 'Il Raspberry non risponde: questi sono gli ultimi dati visti' : null),
            ],
          ),
        ),
        for (final p in vista.progetti)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _Progetto(p, oggi: oggi),
          ),
      ],
    );
  }
}

class _Progetto extends StatelessWidget {
  const _Progetto(this.progetto, {required this.oggi});

  final Progetto progetto;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final p = progetto, oltre = (p.resta ?? 0) < 0;
    return Premibile(
      onTap: () => context.go('/progetti/${p.id}'),
      fondo: Sistem.scheda,
      bordo: Sistem.bordo,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    p.nome,
                    style: Stile.titolo(18).copyWith(height: 1.5),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                Text(quantoSpeso(p), style: Stile.numeri(14)),
              ],
            ),
            if (p.parte case final parte?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                // La percentuale l'ha già detta la riga sopra
                child: ExcludeSemantics(child: BarraBudget(parte, alta: 8, fondo: Sistem.n700)),
              ),
            const SizedBox(height: 8),
            // Ai due lati, o una sotto l'altra se non ci stanno
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(fraseStato(p, oggi), style: Stile.testo(13, colore: Sistem.tenue)),
                Text(fraseBudget(p), style: oltre ? Stile.nome(13) : Stile.testo(13, colore: Sistem.tenue)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
