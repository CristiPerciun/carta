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
import '../mese/mese.dart';
import '../mese/riquadri.dart';
import '../profilo/profilo_sheet.dart';
import 'avvio.dart';
import 'righe.dart';
import 'spesa.dart';

enum _Filtro {
  tutte('Tutte', 'Nessuna spesa'),
  casa('Di casa', 'Nessuna spesa di casa'),
  personali('Personali', 'Nessuna spesa personale');

  const _Filtro(this.nome, this.nessuna);

  final String nome, nessuna;

  bool tiene(Spesa s) => switch (this) {
    tutte => true,
    casa => s.ambito == Ambito.casa,
    personali => s.ambito == Ambito.personale,
  };
}

/// Tutte le spese di un mese. Si arriva da «Tutte», e con le frecce si va agli altri mesi.
class ElencoPage extends ConsumerStatefulWidget {
  const ElencoPage({super.key, required this.mese});

  final AnnoMese mese;

  @override
  ConsumerState<ElencoPage> createState() => _ElencoPageState();
}

class _ElencoPageState extends ConsumerState<ElencoPage> {
  _Filtro _filtro = _Filtro.tutte;

  /// Al posto di questo mese, e non sopra: «indietro» torna alla pagina Mese e non li ripercorre tutti.
  void _vai(AnnoMese mese) => Router.neglect(context, () => context.go('/spese/$mese'));

  @override
  Widget build(BuildContext context) {
    final mese = widget.mese;
    final oggi = ref.watch(oggiProvider);
    final inCorso = AnnoMese.di(oggi);
    final vista = ref.watch(vistaMeseProvider(mese));
    final avvio = ref.watch(avvioProvider).value ?? const Avvio();
    // Dopo il mese in corso si va solo se c'è già qualcosa
    final avanti =
        mese.compareTo(inCorso) < 0 || (ref.watch(vistaMeseProvider(mese.dopo)).value?.spese.isNotEmpty ?? false);
    final spese = vista.value?.spese.where(_filtro.tiene).toList();

    // Scorre tutta la larghezza, anche con il puntatore fuori dalla colonna
    final lato = max(0.0, (MediaQuery.sizeOf(context).width - Colonna.larghezza) / 2);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(aggiornaProvider)(mese),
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
                        Testata(
                          titolo: maiuscola(mese.nome),
                          sotto: '${mese.anno}',
                          azioni: [
                            PulsanteIcona(Icone.indietro, etichetta: 'Mese prima', onTap: () => _vai(mese.prima)),
                            PulsanteIcona(
                              Icone.avanti,
                              etichetta: 'Mese dopo',
                              onTap: avanti ? () => _vai(mese.dopo) : null,
                            ),
                            PulsanteIcona(Icone.profilo, etichetta: 'Profilo', onTap: () => apriProfilo(context)),
                          ],
                        ),
                        _Totale(spese, finoA: mese == inCorso ? oggi.day : null),
                        if (vista.value case final v?)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: DatiVecchi(v, oggi: oggi),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                          child: _Linguette(scelto: _filtro, onScelta: (f) => setState(() => _filtro = f)),
                        ),
                        if (spese == null || spese.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                            child: spese == null && vista.hasError
                                ? Messaggio(
                                    titolo: 'Il mese non arriva',
                                    testo: fraseErrore(vista.error),
                                    azione: 'Riprova',
                                    onAzione: () => ref.read(aggiornaProvider)(mese),
                                  )
                                : Text(
                                    spese == null ? 'Leggo il mese…' : '${_filtro.nessuna} a ${mese.nome}.',
                                    style: Stile.testo(14, colore: Sistem.tenue),
                                  ),
                          ),
                      ],
                    ),
                  ),
                  if (spese != null)
                    SliverList.builder(
                      itemCount: spese.length,
                      itemBuilder: (context, i) => _Riga(
                        spese[i],
                        nota: nota(spese[i], avvio),
                        onTap: () => context.push('/spesa/$mese/${spese[i].id}'),
                      ),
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

/// Quanto fanno le spese scelte e quante sono: «9 spese al 16» nel mese in corso.
class _Totale extends StatelessWidget {
  const _Totale(this.spese, {required this.finoA});

  /// Null: ancora non si sa. Il posto resta, così quando arrivano non si sposta niente.
  final List<Spesa>? spese;
  final int? finoA;

  @override
  Widget build(BuildContext context) {
    final totale = spese?.fold(0, (somma, s) => somma + s.importo);
    final giorno = switch (finoA) {
      null => '',
      8 || 11 => " all'$finoA",
      _ => ' al $finoA',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: SuUnaRiga(
                totale == null ? '€\u00A0—' : euro(totale, simbolo: true),
                stile: Stile.numeri(34, alto: 1.25),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Padding(
              // sulla stessa linea di base del totale
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                spese == null || spese!.isEmpty ? '' : '${quanteSpese(spese!.length)}$giorno',
                textAlign: TextAlign.end,
                style: Stile.testo(13, colore: Sistem.tenue),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Linguette extends StatelessWidget {
  const _Linguette({required this.scelto, required this.onScelta});

  final _Filtro scelto;
  final ValueChanged<_Filtro> onScelta;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 2,
    children: [
      for (final f in _Filtro.values)
        Premibile(
          onTap: () => onScelta(f),
          selezionato: f == scelto,
          fondo: f == scelto ? Sistem.riquadro : Colors.transparent,
          raggio: 4,
          margine: const EdgeInsets.symmetric(vertical: 4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
            child: Text(
              f.nome,
              style: Stile.testo(14, colore: f == scelto ? Sistem.forte : Sistem.tenue, peso: FontWeight.w500),
            ),
          ),
        ),
    ],
  );
}

class _Riga extends StatelessWidget {
  const _Riga(this.spesa, {required this.nota, required this.onTap});

  final Spesa spesa;
  final String nota;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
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
              width: MediaQuery.textScalerOf(context).scale(44),
              child: Text(
                '${nomeGiorno(spesa.data).substring(0, 3)} ${spesa.data.day}',
                semanticsLabel: '${nomeGiorno(spesa.data)} ${spesa.data.day}',
                style: Stile.numeri(12, colore: Sistem.tenue, alto: 1.35),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: DueRighe(spesa.descrizione, nota)),
            const SizedBox(width: 12),
            ImportoSpesa(spesa),
          ],
        ),
      ),
    ),
  );
}
