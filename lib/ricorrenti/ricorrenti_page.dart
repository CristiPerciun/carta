import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/avvio.dart';
import '../spese/spesa.dart';
import 'frasi.dart';
import 'ricorrente.dart';
import 'ricorrenti.dart';

/// Bollette e abbonamenti: quanto costano, gli importi da scrivere, che cosa arriva e fino a quando si può disdire.
class RicorrentiPage extends ConsumerStatefulWidget {
  const RicorrentiPage({super.key});

  @override
  ConsumerState<RicorrentiPage> createState() => _RicorrentiPageState();
}

class _RicorrentiPageState extends ConsumerState<RicorrentiPage> {
  /// Le scadenze scritte da quando si è qui: al posto del campo resta la conferma.
  final _scritte = <String, (DaScrivere, int)>{};

  /// Un segno per ogni scadenza, con la sua chiave: serve a portarla sullo schermo.
  final _campi = <String, GlobalKey<_DaScrivereState>>{};

  /// La voce di cui scrivere l'importo, quando si arriva da «Ti aspettano»: `/ricorrenti?scrivi=id`.
  String? _cerca;

  bool _qui = false, _mostraFinite = false;

  /// Da quanti giorni prima si ricorda che si può disdire.
  static const _quandoDisdire = 30;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tornati = !_qui;
    _qui = TickerMode.valuesOf(context).enabled;
    final scrivi = GoRouterState.of(context).uri.queryParameters['scrivi'];
    if (!_qui) return _scritte.clear();
    if (!tornati && scrivi == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (scrivi != null) {
        _cerca = scrivi;
        // Vale una volta: tornando qui dalla barra la pagina resta com'era
        Router.neglect(context, () => context.go('/ricorrenti'));
      }
      _mostra();
      // Mentre non si era qui può essere cambiato qualcosa
      ref.read(ricorrentiProvider.notifier).aggiorna().whenComplete(() {
        _mostra();
        _cerca = null; // l'importo non serve più: qualcuno l'ha già scritto
      });
    });
  }

  /// Porta sullo schermo il campo da riempire, appena si sa qual è.
  void _mostra() {
    if (_cerca == null || !mounted) return;
    final dovute = ref.read(ricorrentiProvider).value?.dati.daScrivere ?? const [];
    final questa = dovute.where((d) => d.ricorrente == _cerca).firstOrNull;
    if (questa == null) return;
    _cerca = null;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _campi[questa.chiave]?.currentState?.mostra())
      ..scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final oggi = ref.watch(oggiProvider);
    final vista = ref.watch(ricorrentiProvider);
    ref.listen(ricorrentiProvider, (_, _) => _mostra());
    Future<void> aggiorna() => ref.read(ricorrentiProvider.notifier).aggiorna();
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: aggiorna,
        child: SingleChildScrollView(
          primary: true,
          physics: const AlwaysScrollableScrollPhysics(),
          child: Colonna(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SuUnaRiga('Ricorrenti', stile: Stile.titolo(28)),
                          ),
                        ),
                      ),
                      PulsanteIcona(
                        Icone.piu,
                        etichetta: 'Nuova voce ricorrente',
                        onTap: () => context.push('/ricorrenti/nuova'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  child: switch (vista) {
                    AsyncValue(:final value?) => _contenuto(value, oggi),
                    AsyncError(:final error) => Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                      child: Messaggio(
                        titolo: 'Le ricorrenti non arrivano',
                        testo: fraseErrore(error),
                        azione: 'Riprova',
                        onAzione: aggiorna,
                      ),
                    ),
                    _ => Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                      child: Text('Leggo le ricorrenti…', style: Stile.testo(14, colore: Sistem.tenue)),
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _contenuto(VistaRicorrenti vista, DateTime oggi) {
    final dati = vista.dati;
    final inCorso = dati.voci.where((v) => !v.finita).toList(), finite = dati.voci.where((v) => v.finita).toList();
    // Dove si aspetta l'importo la voce c'è già, più in alto: in arrivo non si ripete
    final dovute = {for (final d in dati.daScrivere) d.chiave};
    final inArrivo = inCorso.where((v) => !dovute.contains(DaScrivere.chiaveDi(v.id, v.prossima!))).toList();
    final daDisdire = [
      for (final v in inCorso)
        if (v.disdireEntro case final d? when giorniTra(oggi, d) >= 0 && giorniTra(oggi, d) <= _quandoDisdire) v,
    ];
    final scadenze = [
      ...dati.daScrivere,
      for (final MapEntry(:key, value: (scadenza, _)) in _scritte.entries)
        if (!dovute.contains(key)) scadenza,
    ]..sort((a, b) => a.data.compareTo(b.data));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Costo(vista, inCorso: inCorso, oggi: oggi),
        for (final (i, s) in scadenze.indexed)
          Padding(
            key: ValueKey(s.chiave),
            padding: EdgeInsets.only(top: i == 0 ? 18 : 8),
            child: _DaScrivere(
              key: _campi.putIfAbsent(s.chiave, GlobalKey.new),
              scadenza: s,
              voce: dati.voce(s.ricorrente),
              oggi: oggi,
              scritto: dovute.contains(s.chiave) ? null : _scritte[s.chiave]?.$2,
              onScritto: (importo) => setState(() => _scritte[s.chiave] = (s, importo)),
            ),
          ),
        if (dati.voci.isEmpty) const _PrimoGiorno(),
        if (daDisdire.isNotEmpty) ...[
          const Titoletto('Se vuoi disdire'),
          Scheda(
            righe: [
              for (final v in daDisdire)
                _Riga(
                  v,
                  prima: const Icona(Icone.disdetta, colore: Sistem.forte),
                  sotto: 'Entro ${ilDi(v.disdireEntro!, oggi)}, poi si rinnova',
                  dopo: giorniRimasti(v.disdireEntro!, oggi),
                ),
            ],
          ),
        ],
        if (inArrivo.isNotEmpty) ...[
          const Titoletto('In arrivo'),
          Scheda(
            righe: [
              for (final v in inArrivo)
                _Riga(
                  v,
                  prima: _Data(v.prossima!, oggi: oggi),
                  sotto: _comeTorna(v, oggi),
                  dopo: v.importo == null ? null : euro(v.importo!),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(_comeSiRegistrano(inArrivo), style: Stile.testo(13, colore: Sistem.tenue)),
          ),
        ],
        if (finite.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _Quieta(
              _mostraFinite ? 'Nascondi quelle finite' : 'Quelle finite (${finite.length})',
              onTap: () => setState(() => _mostraFinite = !_mostraFinite),
            ),
          ),
          if (_mostraFinite)
            Scheda(
              righe: [
                for (final v in finite)
                  _Riga(
                    v,
                    sotto: v.fine == null ? 'Finita' : 'Finita ${ilDi(v.fine!, oggi)}',
                    dopo: v.importo == null ? null : euro(v.importo!),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

/// «Da novembre costa 2 euro in più», «Ogni mese», «Ogni mese, fino al 5 giugno», «Ogni 2 mesi, l'importo cambia»
String _comeTorna(Ricorrente v, DateTime oggi) => switch (v) {
  Ricorrente(:final variazione?) => cambioDiPrezzo(variazione, oggi),
  Ricorrente(:final fine?) => '${ogniQuanto(v.cadenza)}, fino ${alDi(fine, oggi)}',
  Ricorrente(variabile: true) => "${ogniQuanto(v.cadenza)}, l'importo cambia",
  _ => ogniQuanto(v.cadenza),
};

String _comeSiRegistrano(List<Ricorrente> voci) {
  final cambiano = voci.where((v) => v.variabile).length;
  return cambiano == voci.length
      ? "L'importo te lo chiedo una settimana prima della scadenza."
      : cambiano > 0
      ? "Si registrano da sole alla scadenza. Se l'importo cambia te lo chiedo una settimana prima."
      : voci.length == 1
      ? 'Questa si registra da sola alla scadenza.'
      : 'Queste si registrano da sole alla scadenza.';
}

/// Quanto costano al mese e all'anno, e di quando sono i dati se il server non risponde.
class _Costo extends StatelessWidget {
  const _Costo(this.vista, {required this.inCorso, required this.oggi});

  final VistaRicorrenti vista;
  final List<Ricorrente> inCorso;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final cambiano = inCorso.any((v) => v.variabile), fisse = inCorso.any((v) => !v.variabile);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Di quelle che cambiano non si sa quanto costeranno: da sole non fanno un totale
          if (fisse) ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  text: '${euro(vista.dati.mese, simbolo: true)} ',
                  style: Stile.numeri(34, alto: 1.25),
                  children: [
                    TextSpan(
                      text: 'al mese',
                      style: Stile.testo(16, colore: Sistem.tenue),
                    ),
                  ],
                ),
                softWrap: false,
              ),
            ),
            Text.rich(
              TextSpan(
                text: euro(vista.dati.anno),
                style: Stile.numeri(14, colore: Sistem.testo),
                children: [
                  TextSpan(
                    text: " all'anno${cambiano ? ', senza le bollette' : ''}",
                    style: Stile.testo(14, colore: Sistem.tenue),
                  ),
                ],
              ),
            ),
          ],
          if (vista.vecchia)
            Text(
              'Il Raspberry non risponde${vista.lette == null ? '' : ': dati ${diQuando(vista.lette!, oggi)}'}',
              style: Stile.testo(13, colore: Sistem.medio),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------- gli importi da scrivere

/// Una scadenza di cui manca l'importo: si scrive qui, o si salta.
class _DaScrivere extends ConsumerStatefulWidget {
  const _DaScrivere({
    super.key,
    required this.scadenza,
    required this.voce,
    required this.oggi,
    required this.scritto,
    required this.onScritto,
  });

  final DaScrivere scadenza;

  /// Null se è sparita dopo aver scritto l'importo.
  final Ricorrente? voce;
  final DateTime oggi;

  /// L'importo appena scritto: resta solo la conferma.
  final int? scritto;
  final ValueChanged<int> onScritto;

  @override
  ConsumerState<_DaScrivere> createState() => _DaScrivereState();
}

class _DaScrivereState extends ConsumerState<_DaScrivere> {
  late final TextEditingController _testo;
  final _fuoco = FocusNode();

  /// L'id della spesa che nascerà: lo stesso anche riprovando, così non diventa doppia.
  final _spesa = nuovoId();
  bool _lavoro = false;
  String? _errore;

  @override
  void initState() {
    super.initState();
    _testo = TextEditingController(text: ref.read(importiScrittiProvider)[widget.scadenza.chiave]);
  }

  @override
  void dispose() {
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  /// Sullo schermo, e pronta da scrivere.
  void mostra() {
    if (widget.scritto != null) return;
    _fuoco.requestFocus();
    // Dopo il fuoco, che da solo porterebbe il campo al bordo dello schermo e non più su
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(context, alignment: .3, duration: durata(context, Sistem.normale), curve: Sistem.curva);
    });
  }

  int? get _importo => switch (centesimi(_testo.text)) {
    null || 0 => null,
    // il server si ferma prima del milione di euro
    final c => c < 100000000 ? c : null,
  };

  /// Quello che è scritto resta nel campo finché il server non ha detto di sì.
  Future<bool> _fai(Future<void> Function(RicorrentiNotifier ricorrenti) che) async {
    if (_lavoro) return false;
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    final scritti = ref.read(importiScrittiProvider.notifier);
    String? errore;
    try {
      await che(ref.read(ricorrentiProvider.notifier));
      scritti.scrivi(widget.scadenza.chiave, '');
    } catch (e) {
      errore = fraseErrore(e);
    }
    if (mounted) {
      setState(() {
        _lavoro = false;
        _errore = errore;
      });
    }
    return errore == null;
  }

  Future<void> _salva() async {
    final importo = _importo, onScritto = widget.onScritto;
    if (importo == null) return _fuoco.requestFocus();
    if (await _fai((r) => r.scriviImporto(widget.scadenza, importo, spesa: _spesa))) onScritto(importo);
  }

  Future<void> _salta() async {
    final s = widget.scadenza, messaggero = ScaffoldMessenger.of(context);
    final si = await chiedi(
      context,
      domanda: 'Salti questa volta?',
      spiegazione:
          '${s.nome}: la scadenza ${delDi(s.data, widget.oggi)} non si registra, e non te la chiedo più. '
          'Quelle dopo restano.',
      si: 'Saltala',
      no: 'Lasciala',
    );
    if (si && mounted && await _fai((r) => r.salta(s))) {
      avvisa(messaggero, 'Saltata: ${s.nome}, ${ilDi(s.data, widget.oggi)}');
    }
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Sistem.riquadro, borderRadius: BorderRadius.circular(Sistem.raggio)),
    // Quando l'importo è scritto il riquadro si chiude piano sulla conferma
    child: FaPosto(child: widget.scritto == null ? _campo() : _Scritto(widget.scadenza.nome, widget.scritto!)),
  );

  Widget _campo() {
    final s = widget.scadenza, voce = widget.voce;
    final categoria = ref.watch(avvioProvider).value?.categoria(voce?.categoria);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Premibile(
            onTap: voce == null ? null : () => context.push('/ricorrenti/${voce.id}'),
            raggio: 6,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icona(categoria == null ? Icone.fulmine : Icone.diCategoria(categoria.icona), colore: Sistem.forte),
                  const SizedBox(width: 12),
                  Expanded(
                    // Su uno schermo stretto la data va sotto il nome
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(s.nome, style: Stile.titolo(16)),
                        Text(quandoScade(s.data, widget.oggi), style: Stile.testo(13, colore: Sistem.medio)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  label: 'Importo di ${s.nome}',
                  child: TextField(
                    controller: _testo,
                    focusNode: _fuoco,
                    enabled: !_lavoro,
                    style: Stile.numeri(18, alto: 1.25),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    inputFormatters: [LengthLimitingTextInputFormatter(12)],
                    decoration: InputDecoration(
                      hintText: '0,00',
                      hintStyle: Stile.numeri(18, colore: Sistem.n500, alto: 1.25),
                      fillColor: Sistem.fondo,
                      prefixIconConstraints: const BoxConstraints(minHeight: 48),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                        child: Center(
                          widthFactor: 1,
                          child: ExcludeSemantics(
                            child: Text('€', style: Stile.numeri(16, colore: Sistem.tenue)),
                          ),
                        ),
                      ),
                    ),
                    onChanged: (testo) {
                      ref.read(importiScrittiProvider.notifier).scrivi(s.chiave, testo);
                      setState(() => _errore = null);
                    },
                    onSubmitted: (_) => _salva(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 96, child: Pulsante('Salva', onTap: _importo == null || _lavoro ? null : _salva)),
            ],
          ),
          if (_errore != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(_errore!, style: Stile.testo(14, colore: Sistem.forte)),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                s.ultima == null ? 'È la prima volta' : "L'ultima volta era ${euro(s.ultima!)}",
                style: Stile.testo(13, colore: Sistem.medio),
              ),
              _Quieta('Salta questa volta', onTap: _lavoro ? null : _salta),
            ],
          ),
        ],
      ),
    );
  }
}

/// «Luce registrata», con quanto.
class _Scritto extends StatelessWidget {
  const _Scritto(this.nome, this.importo);

  final String nome;
  final int importo;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icona(Icone.fatto, colore: Sistem.forte),
          const SizedBox(width: 12),
          Expanded(child: Text('$nome registrata', style: Stile.nome(14))),
          const SizedBox(width: 12),
          Text(euro(importo), style: Stile.numeri(14)),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------- gli elenchi

/// Una voce: toccandola si cambia o si chiude.
class _Riga extends StatelessWidget {
  const _Riga(this.voce, {this.prima, required this.sotto, required this.dopo});

  final Ricorrente voce;
  final Widget? prima;
  final String sotto;
  final String? dopo;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: () => context.push('/ricorrenti/${voce.id}'),
    raggio: 0,
    anelloDentro: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          if (prima != null) ...[prima!, const SizedBox(width: 12)],
          Expanded(child: DueRighe(voce.nome, sotto)),
          if (dopo != null) ...[const SizedBox(width: 12), Text(dopo!, style: Stile.numeri(14))],
        ],
      ),
    ),
  );
}

/// «22 gen», con l'anno sotto se manca più di un anno o quasi: «3 mar» da solo sembrerebbe il prossimo.
class _Data extends StatelessWidget {
  const _Data(this.giorno, {required this.oggi});

  final DateTime giorno, oggi;

  @override
  Widget build(BuildContext context) {
    final mese = mesi[giorno.month - 1], lontana = giorniTra(oggi, giorno) > 330;
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(50),
      child: Text(
        '${giorno.day} ${mese.substring(0, 3)}${lontana ? '\n${giorno.year}' : ''}',
        semanticsLabel: '${giorno.day} $mese${lontana ? ' ${giorno.year}' : ''}',
        style: Stile.numeri(12, colore: Sistem.tenue, alto: 1.35),
      ),
    );
  }
}

/// Una cosa che si può fare ma non si chiede: piccola da vedere, non da toccare.
class _Quieta extends StatelessWidget {
  const _Quieta(this.scritta, {required this.onTap});

  final String scritta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    raggio: 6,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      child: Center(widthFactor: 1, heightFactor: 1, child: Sottolineata(scritta)),
    ),
  );
}

/// Quando non c'è ancora niente: a che cosa serve questa pagina, e il primo passo.
class _PrimoGiorno extends StatelessWidget {
  const _PrimoGiorno();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
        child: Text(
          'Qui stanno le spese che tornano: le scrivi una volta, e poi ci penso io.',
          style: Stile.testo(16, colore: Sistem.medio),
        ),
      ),
      Scheda(
        righe: [
          for (final (icona, nome, spiegazione) in const [
            (Icone.ricorrente, 'Importo fisso', 'Affitto, palestra, internet: si registra da sola alla scadenza.'),
            (Icone.fulmine, 'Importo che cambia', 'Come una bolletta: una settimana prima ti chiedo quanto.'),
            (Icone.disdetta, 'Abbonamenti', "Vedi quanto costano all'anno, e fino a quando puoi disdire."),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icona(icona, colore: Sistem.forte),
                  const SizedBox(width: 12),
                  Expanded(child: DueRighe(nome, spiegazione)),
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Pulsante('Aggiungi la prima', alto: 56, onTap: () => context.push('/ricorrenti/nuova')),
    ],
  );
}
