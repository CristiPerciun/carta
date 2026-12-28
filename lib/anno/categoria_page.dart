import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../progetti/pezzi.dart';
import '../spese/apri.dart';
import '../spese/avvio.dart';
import '../spese/righe.dart';
import '../spese/spesa.dart';
import 'anni.dart';

/// Le spese che fanno la cifra di una categoria nella pagina Anno: senza quelle dei progetti.
class CategoriaPage extends ConsumerStatefulWidget {
  const CategoriaPage(this.quale, {super.key});

  final QualeCategoria quale;

  @override
  ConsumerState<CategoriaPage> createState() => _CategoriaPageState();
}

class _CategoriaPageState extends ConsumerState<CategoriaPage> {
  bool _provo = false;

  Future<void> _riprova() async {
    setState(() => _provo = true);
    await ref.read(rileggiAnniProvider)(widget.quale);
    if (mounted) setState(() => _provo = false);
  }

  @override
  Widget build(BuildContext context) {
    final quale = widget.quale, oggi = ref.watch(oggiProvider);
    final vista = ref.watch(vistaCategoriaProvider(quale)), v = vista.value, spese = v?.spese;
    final nome = ref.watch(avvioProvider.select((a) => a.value?.categoria(quale.id)?.nome)) ?? 'Categoria';
    // Scorre tutta la larghezza, anche con il puntatore fuori dalla colonna
    final lato = max(0.0, (MediaQuery.sizeOf(context).width - Colonna.larghezza) / 2);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(rileggiAnniProvider)(quale),
        child: CustomScrollView(
          primary: true,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(lato, 0, lato, 16),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Testata(
                          nome,
                          anno: quale.anno,
                          onIndietro: () => context.canPop() ? context.pop() : context.go('/anno/${quale.anno}'),
                        ),
                        if (spese != null && spese.isNotEmpty) _Totale(spese),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                          child: DatiDiPrima(
                            v != null && v.vecchia
                                ? 'Il Raspberry non risponde: dati ${diQuando(v.quando, oggi)}'
                                : null,
                          ),
                        ),
                        if (spese == null || spese.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                            child: vista.hasError
                                ? Messaggio(
                                    titolo: 'Le spese non arrivano',
                                    testo: fraseErrore(vista.error),
                                    azione: _provo ? 'Provo…' : 'Riprova',
                                    onAzione: _provo ? null : _riprova,
                                  )
                                : spese == null
                                ? DopoUnAttimo(
                                    child: Text('Leggo le spese…', style: Stile.testo(14, colore: Sistem.tenue)),
                                  )
                                : Text(
                                    'Nessuna spesa nel ${quale.anno}, a parte quelle dei progetti.',
                                    style: Stile.testo(14, colore: Sistem.tenue),
                                  ),
                          ),
                      ],
                    ),
                  ),
                  if (spese != null)
                    SliverList.builder(itemCount: spese.length, itemBuilder: (context, i) => _Riga(spese[i])),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La freccia, il nome della categoria, l'anno.
class _Testata extends StatelessWidget {
  const _Testata(this.nome, {required this.anno, required this.onIndietro});

  final String nome;
  final int anno;
  final VoidCallback onIndietro;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 20, 8),
    child: Row(
      children: [
        PulsanteIcona(Icone.indietro, etichetta: 'Indietro', lato: 22, onTap: onIndietro),
        const SizedBox(width: 4),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Semantics(header: true, child: Text(nome, style: Stile.titolo(28))),
              Text('$anno', style: Stile.numeri(14, colore: Sistem.tenue)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Totale extends StatelessWidget {
  const _Totale(this.spese);

  final List<Spesa> spese;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: SuUnaRiga(
              euro(spese.fold(0, (somma, s) => somma + s.importo), simbolo: true),
              stile: Stile.numeri(34, alto: 1.25),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Padding(
          // sulla stessa linea di base del totale
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(quanteSpese(spese.length), style: Stile.testo(13, colore: Sistem.tenue)),
        ),
      ],
    ),
  );
}

/// Come nell'elenco del mese, ma con il mese accanto al giorno.
class _Riga extends StatelessWidget {
  const _Riga(this.spesa);

  final Spesa spesa;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: () => apriSpesa(context, spesa),
    raggio: 0,
    anelloDentro: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Sistem.bordo)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(46),
              child: Text(
                '${spesa.data.day} ${mesi[spesa.data.month - 1].substring(0, 3)}',
                semanticsLabel: '${spesa.data.day} ${mesi[spesa.data.month - 1]}',
                style: Stile.numeri(12, colore: Sistem.tenue, alto: 1.35),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: DueRighe(spesa.descrizione, maiuscola(diChe(spesa)))),
            const SizedBox(width: 12),
            ImportoSpesa(spesa),
          ],
        ),
      ),
    ),
  );
}
