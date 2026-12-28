import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import '../garanzie/frasi.dart';
import '../garanzie/garanzia.dart';
import '../garanzie/garanzie.dart';
import '../ricorrenti/frasi.dart' show alDi;
import '../spese/apri.dart';
import '../spese/cornice.dart';
import 'cerca.dart';

/// Un campo solo: il negozio, quello che si è comprato, un importo, un mese, un progetto.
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
                            ? const SizedBox(width: 14)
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
                  child: _Riga(trovati[i], cercavi: r.corretto ?? r.risposta, oggi: oggi),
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
      r.testo.isEmpty
          ? 'Prova con «silicone», «conad» o «29,80»'
          : cerco
          ? 'Cerco…'
          : r.niente
          ? 'Niente con queste parole. Prova con il nome del negozio, o con una parola sola.'
          : r.corretto != null
          ? 'Niente con «${r.risposta}». Ecco «${r.corretto}»: ${_quanti(r)}'
          : _quanti(r),
      style: Stile.testo(13, colore: Sistem.tenue),
    );
    return Semantics(
      // Una riga nuova ogni volta: in quella che è rimasta vuota Flutter sul web non scrive più, e VoiceOver non la leggerebbe
      key: ValueKey(cerco),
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
                      ?t.perche,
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
