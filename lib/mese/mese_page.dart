import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../accesso/sessione.dart';
import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import '../comune/viste.dart';
import '../profilo/profilo_sheet.dart';
import '../scontrini/scatto.dart';
import '../scontrini/scontrino.dart';
import '../scontrini/scontrino_aperto.dart';
import '../spese/apri.dart';
import '../spese/avvio.dart';
import '../spese/coda_sheet.dart';
import '../spese/righe.dart';
import 'attesa.dart';
import 'mese.dart';
import 'riquadri.dart';

/// La pagina da cui si parte: quanto si è speso, che cosa aspetta, le ultime spese.
class MesePage extends ConsumerStatefulWidget {
  const MesePage({super.key, this.appena});

  /// L'id della spesa appena salvata: tornando qui si deve vedere, anche se l'elenco è più in basso.
  final String? appena;

  @override
  ConsumerState<MesePage> createState() => _MesePageState();
}

class _MesePageState extends ConsumerState<MesePage> {
  final _riga = GlobalKey();

  /// Finché uno scontrino si sta leggendo si guarda ogni tanto se ha finito: chi l'ha appena fotografato è qui ad aspettarlo.
  late final _segui = Segui(() => ref.read(aggiornaProvider)(AnnoMese.di(ref.read(oggiProvider))));

  @override
  void initState() {
    super.initState();
    _mostraAppena();
  }

  @override
  void didUpdateWidget(MesePage prima) {
    super.didUpdateWidget(prima);
    if (widget.appena != prima.appena) _mostraAppena();
  }

  @override
  void dispose() {
    _segui.basta();
    super.dispose();
  }

  /// Sopra c'è ancora «Nuova spesa» che se ne va: spostare la pagina adesso non si vede.
  void _mostraAppena() {
    if (widget.appena == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final qui = _riga.currentContext, riga = qui?.findRenderObject();
      if (qui == null || riga == null) return;
      final pagina = Scrollable.of(qui).position;
      // Più su della barra, dove intanto sta la frase «Salvata»
      final arrivo = RenderAbstractViewport.of(riga).getOffsetToReveal(riga, 1).offset + 76;
      if (arrivo > pagina.pixels) pagina.jumpTo(min(arrivo, pagina.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final oggi = ref.watch(oggiProvider);
    final mese = AnnoMese.di(oggi);
    final vista = ref.watch(vistaMeseProvider(mese));
    // Con un'altra pagina davanti questa resta viva, ma non la vede nessuno
    _segui.serve =
        TickerMode.valuesOf(context).enabled &&
        (vista.value?.attese.any((a) => a.stato == StatoScontrino.daLeggere) ?? false);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(aggiornaProvider)(mese),
        child: SingleChildScrollView(
          primary: true,
          // Anche quando ci sta tutto: altrimenti non si può tirare giù per aggiornare
          physics: const AlwaysScrollableScrollPhysics(),
          child: Colonna(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Testata(
                  titolo: maiuscola(mese.nome),
                  sotto: '${nomeGiorno(oggi)} ${oggi.day} · ${oggi.year}',
                  azioni: [PulsanteIcona(Icone.profilo, etichetta: 'Profilo', onTap: () => apriProfilo(context))],
                  spazio: 6,
                ),
                const Viste(Viste.mese, qui: '/'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Quando il mese arriva, o non arriva, il resto si sposta piano e non di colpo
                      FaPosto(
                        child: vista.hasValue
                            ? RiquadroSpeso(vista.requireValue, oggi: oggi)
                            : vista.hasError
                            ? _Guasto(vista.error!, mese: mese)
                            : const _InArrivo(),
                      ),
                      const SizedBox(height: 8),
                      const _Tessere(),
                      if (vista.value case final v?) ...[
                        if (v.attese.isNotEmpty) _TiAspettano(v.attese, oggi: oggi),
                        _UltimeSpese(v, oggi: oggi, appena: widget.appena, chiave: _riga),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scatta e Scrivi, accanto al progetto in corso. Servono anche mentre il mese arriva, o se non arriva: per
/// scrivere una spesa il server non serve.
class _Tessere extends ConsumerWidget {
  const _Tessere();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avvio = ref.watch(avvioProvider).value;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              children: [
                Expanded(child: Tessera(Icone.foto, 'Scatta', primaria: true, onTap: () => scatta(context))),
                const SizedBox(height: 8),
                Expanded(child: Tessera(Icone.scrivi, 'Scrivi', onTap: () => context.push('/nuova'))),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RiquadroProgetto(
              avvio?.progetti,
              // Al progetto che si vede nel riquadro; se non ce n'è uno in corso, all'elenco
              onTap: () => context.go(switch (progettoInCorso(avvio?.progetti ?? const [])) {
                final p? => '/progetti/${p.id}',
                null => '/progetti',
              }),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------- ti aspettano

class _TiAspettano extends StatelessWidget {
  const _TiAspettano(this.attese, {required this.oggi});

  final List<Attesa> attese;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Titoletto('Ti aspettano'),
      Scheda(
        righe: [
          for (final a in attese)
            _Riga(
              onTap: () => switch (a.tipo) {
                TipoAttesa.scontrino => context.push('/scontrino/${a.id}'),
                TipoAttesa.scadenza => context.go('/ricorrenti?scrivi=${a.id}'),
                TipoAttesa.reso => context.push('/scontrino/${a.id}/spesa'),
              },
              prima: Icona(switch (a.tipo) {
                TipoAttesa.scontrino => a.diUnReso ? Icone.reso : Icone.scontrino,
                TipoAttesa.scadenza => Icone.fulmine,
                TipoAttesa.reso => Icone.reso,
              }, colore: Sistem.forte),
              testi: DueRighe(a.titolo, fraseAttesa(a, oggi)),
              dopo: switch (mancano(a, oggi)) {
                final s? => Text(s, style: Stile.numeri(14)),
                null => const Icona(Icone.avanti, colore: Sistem.forte),
              },
            ),
        ],
      ),
    ],
  );
}

/// «Scontrino letto, da confermare», «Scade il 20, scrivi l'importo», «Reso possibile fino al 22 gennaio»
String fraseAttesa(Attesa a, DateTime oggi) {
  final data = a.data;
  return switch (a.tipo) {
    TipoAttesa.scontrino when a.diUnReso => _delReso(a, oggi),
    TipoAttesa.scontrino => switch (a.stato) {
      StatoScontrino.daLeggere => 'Foto arrivata, la sto leggendo',
      StatoScontrino.illeggibile => 'Non si legge: rifalla, o compilalo a mano',
      // Letto a metà, o da nessuno: senza il totale non c'è niente da confermare
      _ when a.importo == null => 'Scontrino da compilare',
      _ => 'Scontrino letto, da confermare',
    },
    TipoAttesa.scadenza when data == null => "Scrivi l'importo",
    TipoAttesa.scadenza =>
      "${giorniTra(oggi, data!) < 0 ? 'Scaduta' : 'Scade'} ${ilGiorno(data, oggi)}, ${a.importo == null ? "scrivi l'importo" : 'da confermare'}",
    TipoAttesa.reso => data == null ? 'Reso possibile' : 'Reso possibile fino ${alGiorno(data, oggi)}',
  };
}

/// «4 articoli comprati il 10 gennaio», o che cosa manca.
String _delReso(Attesa a, DateTime oggi) {
  final quanti = a.articoli ?? 0, che = quanti == 1 ? 'Un articolo' : '$quanti articoli';
  return switch (a.comprati) {
    null when quanti == 0 => 'Da collegare al suo scontrino',
    null => '$che, da collegare al suo scontrino',
    _ when quanti == 0 => 'Scegli che cosa hai reso',
    final giorno => '$che ${quanti == 1 ? 'comprato' : 'comprati'} ${ilGiornoEMese(giorno, oggi)}',
  };
}

/// Quello che si legge a destra: l'importo se si sa, i giorni che restano per un reso. Null: solo la freccia.
String? mancano(Attesa a, DateTime oggi) {
  if (a.tipo == TipoAttesa.reso && a.data != null) {
    final giorni = giorniTra(oggi, a.data!);
    return giorni <= 0 ? 'oggi' : (giorni == 1 ? '1 giorno' : '$giorni giorni');
  }
  return a.importo == null ? null : euro(a.diUnReso ? -a.importo! : a.importo!);
}

// ---------------------------------------------------------------------- le ultime spese

class _UltimeSpese extends ConsumerWidget {
  const _UltimeSpese(this.vista, {required this.oggi, required this.appena, required this.chiave});

  static const _quante = 5;

  final VistaMese vista;
  final DateTime oggi;

  /// La spesa appena salvata, e il segno con cui la pagina la ritrova.
  final String? appena;
  final Key chiave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avvio = ref.watch(avvioProvider).value ?? const Avvio();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Titoletto('Ultime spese', onTutte: () => context.go('/spese/${vista.mese}')),
        Scheda(
          righe: [
            if (vista.spese.isEmpty)
              _Riga(
                onTap: () => context.push('/nuova'),
                testi: DueRighe('Ancora niente a ${vista.mese.nome}', 'Scrivi la prima come la diresti: «bar 3,20»'),
                dopo: const Icona(Icone.avanti, colore: Sistem.forte),
              ),
            for (final s in vista.spese.take(_quante))
              _Riga(
                key: s.id == appena ? chiave : null,
                onTap: () => apriSpesa(context, s),
                testi: DueRighe(s.descrizione, notaConGiorno(s, avvio, oggi)),
                dopo: ImportoSpesa(s),
              ),
          ],
        ),
      ],
    );
  }
}

class _Titoletto extends StatelessWidget {
  const _Titoletto(this.scritta, {this.onTutte});

  final String scritta;

  /// Con «Tutte» a destra.
  final VoidCallback? onTutte;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 46),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Semantics(header: true, child: Text(scritta, style: Stile.titolo(16))),
          ),
        ),
        if (onTutte != null)
          Premibile(
            onTap: onTutte,
            raggio: 6,
            child: Container(
              // La scritta è piccola, il posto da toccare no
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6.5),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Sistem.bordoForte)),
                ),
                child: Text('Tutte', style: Stile.testo(13, colore: Sistem.forte)),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Riga extends StatelessWidget {
  const _Riga({super.key, required this.onTap, this.prima, required this.testi, required this.dopo});

  final VoidCallback onTap;
  final Widget? prima;
  final Widget testi, dopo;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    raggio: 0,
    anelloDentro: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          if (prima != null) ...[prima!, const SizedBox(width: 12)],
          Expanded(child: testi),
          const SizedBox(width: 12),
          dopo,
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------- quando il mese non c'è

/// Il posto di quello che sta arrivando, della misura che avrà: quando arriva, la pagina non salta.
class _InArrivo extends StatelessWidget {
  const _InArrivo();

  @override
  Widget build(BuildContext context) {
    Widget riga(double largo, double alto) => Container(
      width: largo,
      height: alto,
      decoration: BoxDecoration(color: Sistem.n700, borderRadius: BorderRadius.circular(3)),
    );
    return Semantics(
      container: true,
      label: 'Sto leggendo il mese',
      child: Riquadro(
        child: SizedBox(
          height: 161,
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Speso finora', style: Stile.nome(14)),
              const SizedBox(height: 10),
              riga(150, 24),
              const SizedBox(height: 14),
              riga(210, 10),
              const SizedBox(height: 18),
              riga(double.infinity, 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _Guasto extends ConsumerWidget {
  const _Guasto(this.errore, {required this.mese});

  final Object errore;
  final AnnoMese mese;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estraneo = switch (errore) {
      ErroreRete(tipo: TipoErrore.nonAmmesso) => true,
      _ => false,
    };
    return Riquadro(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          estraneo
              ? Messaggio(
                  titolo: 'Qui non hai un profilo',
                  testo: fraseErrore(errore),
                  azione: 'Entra con un altro account',
                  onAzione: () => ref.read(sessioneProvider.notifier).esci(),
                )
              : Messaggio(
                  titolo: 'Il mese non arriva',
                  testo: fraseErrore(errore),
                  azione: 'Riprova',
                  onAzione: () => ref.read(aggiornaProvider)(mese),
                ),
          const PillolaCoda(),
        ],
      ),
    );
  }
}
