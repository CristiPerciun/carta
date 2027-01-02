import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/eventi.dart';
import '../comune/file.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import '../garanzie/frasi.dart';
import '../garanzie/garanzia.dart';
import '../garanzie/garanzie.dart';
import '../garanzie/pezzi.dart';
import '../garanzie/resa.dart';
import '../mese/riquadri.dart';
import '../ricorrenti/frasi.dart' show alDi;
import '../scontrini/conti.dart' show quantita;
import '../scontrini/parti_scontrino.dart' show DuePulsanti;
import '../scontrini/scontrino_aperto.dart';
import '../spese/apri.dart';
import '../spese/cornice.dart';
import 'cerca.dart';

/// Un campo solo: il negozio, quello che si è comprato, un importo, un mese, un progetto. Con un prodotto in mano se ne fotografa il
/// codice a barre, e si arriva al suo scontrino.
class CercaPage extends ConsumerStatefulWidget {
  const CercaPage({super.key});

  @override
  ConsumerState<CercaPage> createState() => _CercaPageState();
}

class _CercaPageState extends ConsumerState<CercaPage> {
  final _testo = TextEditingController();
  final _fuoco = FocusNode();

  /// «Svuota» si vede ancora, a campo vuoto: solo per chi usa un lettore di schermo, finché il cursore non è tornato.
  bool _resta = false;
  Timer? _attesa;

  /// Vero da quando si apre la fotocamera per un codice a barre a quando lo si è letto; e perché non si legge.
  bool _leggo = false;
  String? _nonSiLegge;

  @override
  void initState() {
    super.initState();
    _fuoco.addListener(() {
      if (_fuoco.hasFocus) ref.read(ricercaProvider.notifier).prepara();
    });
  }

  @override
  void dispose() {
    _attesa?.cancel();
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  void _svuota() {
    _testo.clear();
    ref.read(ricercaProvider.notifier).scrivi('');
    if (!SemanticsBinding.instance.semanticsEnabled) return _fuoco.requestFocus();
    // Con un lettore di schermo il cursore è andato sul pulsante. Se sparisse adesso, il browser e Flutter non sarebbero d'accordo su
    // dov'è, e quello che si scrive si perderebbe: prima il cursore torna nel campo, e solo dopo il pulsante se ne va.
    setState(() => _resta = true);
    _fuoco.unfocus();
    _fraPoco(() {
      _fuoco.requestFocus();
      _fraPoco(() => setState(() => _resta = false));
    });
  }

  /// Il codice a barre di un prodotto: lo si fotografa, e quello che c'è scritto si cerca. Non aspetta niente prima di aprire la
  /// fotocamera: iPhone la apre solo dentro il tocco.
  Future<void> _fotografa() async {
    final arriva = ref.read(prendiFileProvider)(fotocamera: true);
    segnaOccupato('codice', true);
    setState(() {
      _leggo = true;
      _nonSiLegge = null;
    });
    String? perche;
    try {
      final foto = await arriva;
      if (foto != null && mounted) {
        final codice = await ref.read(ricercaProvider.notifier).codiceDa(foto.byte);
        if (mounted) {
          _testo.text = codice;
          ref.read(ricercaProvider.notifier).scrivi(codice);
        }
      }
    } on ErroreFile catch (e) {
      perche = e.messaggio;
    } catch (e) {
      perche = fraseErrore(e);
    }
    segnaOccupato('codice', false);
    if (!mounted) return;
    setState(() {
      _leggo = false;
      _nonSiLegge = perche;
    });
  }

  void _fraPoco(VoidCallback fai) {
    _attesa?.cancel();
    _attesa = Timer(const Duration(milliseconds: 150), fai);
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(ricercaProvider), oggi = ref.watch(oggiProvider);
    final trovati = r.trovati ?? const <Trovato>[];
    // Di una garanzia la ricerca dice solo qual è: il resto è nell'elenco, che il telefono ha già o prende adesso
    final garanzie = r.garanzie.isEmpty
        ? const <Garanzia>[]
        : [
            for (final g in ref.watch(vistaGaranzieProvider).value?.garanzie ?? const <Garanzia>[])
              if (r.garanzie.contains(g.id)) g,
          ];
    ref.listen(ricercaProvider, (prima, dopo) {
      // Risposte nuove: si guardano dalla prima
      final pagina = PrimaryScrollController.maybeOf(context);
      if (prima?.risposta != dopo.risposta && (pagina?.hasClients ?? false)) pagina!.jumpTo(0);
    });
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        primary: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Colonna(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(header: true, child: Text('Cerca', style: Stile.titolo(28))),
                ),
              ),
            ),
          ),
          // Scorrendo i risultati il campo resta in cima
          PinnedHeaderSliver(
            child: ColoredBox(
              color: Sistem.fondo,
              child: Colonna(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Semantics(
                    label: 'Negozio, articolo o importo',
                    child: TextField(
                      controller: _testo,
                      focusNode: _fuoco,
                      autofocus: true,
                      style: Stile.testo(18, colore: Sistem.forte),
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.search,
                      inputFormatters: [LengthLimitingTextInputFormatter(100)], // di più il server non ne legge
                      decoration: InputDecoration(
                        hintText: 'Negozio, articolo o importo',
                        hintStyle: Stile.testo(18, colore: Sistem.n500),
                        contentPadding: const EdgeInsets.symmetric(vertical: 12.5),
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(left: 15, right: 11),
                          child: Icona(Icone.cerca, colore: Sistem.tenue),
                        ),
                        prefixIconConstraints: const BoxConstraints(),
                        suffixIcon: r.testo.isEmpty && _testo.text.isEmpty && !_resta
                            ? PulsanteIcona(
                                Icone.barre,
                                etichetta: 'Fotografa un codice a barre',
                                lato: 24,
                                onTap: _leggo ? null : _fotografa,
                              )
                            : PulsanteIcona(Icone.chiudi, etichetta: 'Svuota', onTap: _svuota),
                        suffixIconConstraints: const BoxConstraints(),
                      ),
                      onChanged: ref.read(ricercaProvider.notifier).scrivi,
                      onSubmitted: (_) {
                        ref.read(ricercaProvider.notifier).subito();
                        if (!invioSalva) _fuoco.unfocus();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Colonna(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                child: _sopra(r),
              ),
            ),
          ),
          SliverList.list(
            children: [
              for (final g in garanzie)
                Colonna(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _Garanzia(g, oggi: oggi),
                  ),
                ),
              for (final s in r.daControllare)
                Colonna(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _DaControllare(s, oggi: oggi),
                  ),
                ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 16),
            sliver: SliverList.builder(
              itemCount: trovati.length,
              itemBuilder: (context, i) => Colonna(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: r.prodotto != null
                      ? _Prodotto(r.prodotto!, cercavi: r.risposta, oggi: oggi)
                      : _Riga(trovati[i], cercavi: r.corretto ?? r.risposta, oggi: oggi),
                ),
              ),
            ),
          ),
          if (r.altri > 0)
            SliverToBoxAdapter(
              child: Colonna(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Text(
                    '${r.altri == 1 ? 'Ne resta fuori un altro' : 'Ne restano fuori altri ${r.altri}'}: aggiungi una parola, '
                    'un mese o un importo.',
                    style: Stile.testo(13, colore: Sistem.tenue),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Quanti sono, oppure perché non c'è niente.
  Widget _sopra(Ricerca r) {
    final errore = r.errore;
    if (_nonSiLegge != null && r.testo.isEmpty) {
      return Messaggio(
        titolo: 'Non ho letto il codice',
        testo: _nonSiLegge!,
        azione: 'Rifai la foto',
        onAzione: _leggo ? null : _fotografa,
      );
    }
    if (errore != null) {
      return Messaggio(
        titolo: 'Non riesco a cercare',
        testo: [
          fraseErrore(errore),
          if (errore is ErroreRete && errore.passa) 'Le spese dei mesi già aperti si vedono lo stesso, da «Mese».',
        ].join(' '),
        azione: 'Riprova',
        onAzione: ref.read(ricercaProvider.notifier).subito,
      );
    }
    // «Niente» si dice quando si è sicuri: se si sta ancora scrivendo, tra un attimo può esserci qualcosa
    final cerco = r.testo.isNotEmpty && r.niente && r.cerco;
    final frase = Text(
      _leggo
          ? 'Leggo il codice a barre…'
          : r.testo.isEmpty
          ? 'Prova con «silicone», «conad» o «29,80». Se hai in mano il prodotto, fotografa il suo codice a barre.'
          : cerco
          ? 'Cerco…'
          : r.niente && r.diUnCodice
          ? 'Nessuno scontrino ha questo codice. Molti negozi non lo stampano: prova con il nome del prodotto.'
          : r.niente
          ? 'Niente con queste parole. Prova con il nome del negozio, o con una parola sola.'
          : r.corretto != null
          ? 'Niente con «${r.risposta}». Ecco «${r.corretto}»: ${_quanti(r)}'
          : _quanti(r),
      style: Stile.testo(13, colore: Sistem.tenue),
    );
    return Semantics(
      // Una riga nuova ogni volta: in quella che è rimasta vuota Flutter sul web non scrive più, e VoiceOver non la leggerebbe
      key: ValueKey((cerco, _leggo)),
      container: true,
      liveRegion: true,
      // La risposta arriva quasi sempre subito: «Cerco…» si dice solo se tarda
      child: cerco ? DopoUnAttimo(child: frase) : frase,
    );
  }

  /// «2 articoli», «1 garanzia, 3 articoli, 1 spesa», «I primi 60 di 83»
  static String _quanti(Ricerca r) {
    final tutti = r.trovati!.length, articoli = r.trovati!.where((t) => t.articolo).length, spese = tutti - articoli;
    final garanzie = r.garanzie.length, daControllare = r.daControllare.length;
    if (r.altri > 0) return 'I primi $tutti di ${tutti + r.altri}';
    return [
      if (garanzie > 0) garanzie == 1 ? '1 garanzia' : '$garanzie garanzie',
      if (daControllare > 0)
        daControllare == 1 ? '1 scontrino da confermare' : '$daControllare scontrini da confermare',
      if (articoli > 0) articoli == 1 ? '1 articolo' : '$articoli articoli',
      if (spese > 0) quanteSpese(spese),
    ].join(', ');
  }
}

/// Una cosa in garanzia: porta alla sua pagina, con lo scontrino e il libretto.
class _Garanzia extends StatelessWidget {
  const _Garanzia(this.garanzia, {required this.oggi});

  final Garanzia garanzia;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: () => context.push('/garanzie/${garanzia.id}'),
    fondo: Sistem.scheda,
    bordo: Sistem.bordo,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icona(Icone.scudo),
          const SizedBox(width: 12),
          Expanded(
            child: DueRighe(
              garanzia.nome,
              garanzia.finita(oggi) ? fraseFinita(garanzia, oggi) : 'In garanzia fino ${alDi(garanzia.finoAl, oggi)}',
            ),
          ),
          const SizedBox(width: 12),
          const Icona(Icone.avanti, lato: 18),
        ],
      ),
    ),
  );
}

/// Uno scontrino letto e non ancora confermato: porta dove si controlla.
class _DaControllare extends StatelessWidget {
  const _DaControllare(this.scontrino, {required this.oggi});

  final DaControllare scontrino;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final s = scontrino, data = s.data;
    return Premibile(
      onTap: () => context.push('/scontrino/${s.id}'),
      fondo: Sistem.scheda,
      bordo: Sistem.bordo,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icona(Icone.scontrino),
            const SizedBox(width: 12),
            Expanded(
              child: DueRighe(
                s.titolo,
                [
                  if (s.titolo != s.negozio) s.negozio,
                  if (data != null) giornoEMese(data, oggi),
                  'da confermare',
                ].join(', '),
              ),
            ),
            const SizedBox(width: 12),
            const Icona(Icone.avanti, lato: 18),
          ],
        ),
      ),
    );
  }
}

/// Il prodotto di cui si è cercato il codice a barre: quanto l'hai pagato, dove, fino a quando lo puoi rendere, e lo scontrino da far
/// vedere alla cassa.
class _Prodotto extends ConsumerWidget {
  const _Prodotto(this.trovato, {required this.cercavi, required this.oggi});

  final Trovato trovato;
  final String cercavi;
  final DateTime oggi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = trovato, pezzi = t.quantita ?? 1000;
    // La ricerca dice già se si può rendere. Se lo si è reso, e la garanzia, li sa lo scontrino, che arriva un attimo dopo
    final letto = ref.watch(scontrinoProvider(t.scontrino!)), s = letto.daMostrare;
    final a = s?.articoli.where((a) => t.righe.contains(a.riga)).firstOrNull;
    final tutto = a != null && a.resi > 0 && a.restano == 0;
    final reso = s?.resi.where((r) => r.righe.containsKey(a?.riga)).lastOrNull;
    final entro = s == null ? t.resoEntro : s.resoEntro, aperto = entro != null && !entro.isBefore(oggi);
    // Se la sua garanzia si è tenuta vale quella: parte dalla consegna, e può durare più dei due anni di legge
    final tenuta = ref
        .watch(garanzieDiProvider((scontrino: t.scontrino, spesa: null)))
        .where((g) => eDi(g, t.titolo))
        .firstOrNull;
    final fine = tenuta?.finoAl ?? (siConsuma.contains(s?.categoria) ? null : s?.legge);
    final garanzia = fine == null || fine.isBefore(oggi) || tutto ? null : fine;
    final giorno = giornoEMese(t.data, oggi);
    void apriLo() => apri(context, id: t.spesa, data: t.data, scontrino: t.scontrino, righe: t.righe, cercavi: cercavi);
    const filo = SizedBox(height: 1, child: ColoredBox(color: Sistem.bordoForte));
    return Riquadro(
      margini: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pezzi == 1000 ? t.titolo : '${t.titolo} (${quantita(pezzi)})',
                        style: Stile.titolo(17).copyWith(height: 1.3),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [(t.negozio ?? '').isEmpty ? giorno : '${t.negozio}, $giorno', ?t.progetto].join(' · '),
                        style: Stile.testo(13, colore: Sistem.medio),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(euro(t.importo), style: Stile.numeri(17, alto: 1.3)),
              ],
            ),
          ),
          filo,
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tutto)
                  Text(
                    "L'hai già reso${reso == null ? '' : ' ${ilGiornoEMese(reso.data, oggi)}'}",
                    style: Stile.nome(14),
                  )
                else if (aperto)
                  _fino(entro)
                else if (garanzia != null)
                  QuantoResta.finoAl(garanzia, oggi)
                else if (s != null)
                  Text(
                    entro == null
                        ? 'Nessun limite segnato per il reso'
                        : 'Il reso era possibile fino ${alGiorno(entro, oggi)}',
                    style: Stile.nome(14),
                  )
                else
                  Text(
                    letto.hasError ? 'Fino a quando vale è scritto nello scontrino' : 'Prendo lo scontrino…',
                    style: Stile.testo(14, colore: Sistem.medio),
                  ),
                if (a != null && a.resi > 0 && !tutto)
                  Text(
                    'Ne hai già resi ${quantita(a.resi)} di ${quantita(a.quantita)}',
                    style: Stile.testo(13, colore: Sistem.medio),
                  ),
                const SizedBox(height: 14),
                if (tutto)
                  Pulsante('Apri lo scontrino', primario: false, onTap: apriLo)
                else
                  DuePulsanti(
                    Pulsante(
                      'Mostra alla cassa',
                      stretto: true,
                      onTap: () => context.push('/scontrino/${t.scontrino}/cassa'),
                    ),
                    Pulsante('Apri lo scontrino', stretto: true, primario: false, onTap: apriLo),
                  ),
              ],
            ),
          ),
          if (garanzia != null && aperto) ...[
            filo,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icona(Icone.scudo, lato: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DueRighe(
                      "Poi c'è la garanzia",
                      'Solo se ha un difetto, fino ${alDi(garanzia, oggi)}',
                      colore: Sistem.medio,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fino(DateTime entro) {
    final giorni = giorniTra(oggi, entro);
    final (prima, quando) = staccaGiorno(alGiorno(entro, oggi));
    return QuantoResta(
      'Puoi renderlo fino $prima',
      quando,
      resta: giorni == 0 ? null : (giorni == 1 ? '1 giorno' : '$giorni giorni'),
    );
  }
}

class _Riga extends StatelessWidget {
  const _Riga(this.trovato, {required this.cercavi, required this.oggi});

  final Trovato trovato;
  final String cercavi;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final t = trovato, pezzi = t.quantita;
    final quanti = pezzi == null || pezzi == 1000
        ? ''
        : ' (${pezzi % 1000 == 0 ? pezzi ~/ 1000 : '${pezzi / 1000}'.replaceAll('.', ',')})';
    final giorno = giornoEMese(t.data, oggi);
    return Premibile(
      onTap: () => apri(context, id: t.spesa, data: t.data, scontrino: t.scontrino, righe: t.righe, cercavi: cercavi),
      fondo: Sistem.scheda,
      bordo: Sistem.bordo,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${t.titolo}$quanti', style: Stile.nome(14)),
                  Text(
                    [
                      (t.negozio ?? '').isEmpty || t.negozio == t.titolo ? giorno : '${t.negozio}, $giorno',
                      ?t.progetto,
                      // Se il codice è proprio quello cercato non c'è niente da spiegare
                      if (t.perche != 'Codice ${cercavi.replaceAll(' ', '')}') ?t.perche,
                    ].join(' · '),
                    style: Stile.testo(13, colore: Sistem.tenue),
                  ),
                  if (t.resoEntro case final entro?)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          const Icona(Icone.reso, lato: 14, colore: Sistem.testo),
                          const SizedBox(width: 6),
                          Flexible(child: Text('Reso fino ${alGiorno(entro, oggi)}', style: Stile.testo(13))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(euro(t.importo), style: Stile.numeri(14)),
          ],
        ),
      ),
    );
  }
}
