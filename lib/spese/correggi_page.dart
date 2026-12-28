import 'package:flutter/foundation.dart';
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
import '../garanzie/frasi.dart';
import '../garanzie/garanzia.dart';
import '../garanzie/garanzie.dart';
import '../garanzie/resa.dart';
import '../mese/mese.dart';
import '../progetti/documenti_sheet.dart';
import '../progetti/pezzi.dart' show nomeDocumento;
import '../ricorrenti/frasi.dart' show alDi;
import '../scontrini/parti_scontrino.dart' show RigaIcona;
import 'bozza.dart';
import 'coda.dart';
import 'cornice.dart';
import 'documenti.dart';
import 'fogli.dart';
import 'frase.dart';
import 'spesa.dart';

/// Una spesa che c'è già: si corregge riga per riga, o si toglie. Se non viene da uno scontrino, qui si segna anche il
/// rimborso.
class CorreggiPage extends ConsumerStatefulWidget {
  const CorreggiPage({super.key, required this.mese, required this.id});

  /// Il mese in cui cercarla: sta nell'indirizzo, così la pagina si ritrova anche ricaricandola.
  final AnnoMese mese;
  final String id;

  @override
  ConsumerState<CorreggiPage> createState() => _CorreggiPageState();
}

class _CorreggiPageState extends ConsumerState<CorreggiPage> {
  /// L'ultima volta che c'era. Fatta la correzione non cambia più: la pagina resta com'è mentre se ne va, anche se
  /// la spesa intanto è stata tolta.
  Spesa? _spesa;
  Correzioni? _fatte;
  bool _lavoro = false;
  String? _errore;

  Correzioni get _correzioni {
    final b = ref.read(bozzaProvider);
    return _fatte ?? (b.spesa == widget.id ? b.correzioni : const Correzioni());
  }

  static bool _uguali(Spesa a, Spesa b) => mapEquals(a.corpo(), b.corpo());

  /// La spesa come sarebbe salvandola. Tolta dal suo progetto non ha più niente da detrarre.
  static Spesa _corretta(Spesa s, Correzioni correzioni) {
    final c = correzioni.suSpesa(s);
    return s.progetto != null && c.progetto == null ? c.con(detrazione: false) : c;
  }

  void _correggi(Correzioni nuove) {
    final c = _correzioni.piu(nuove), s = _spesa!;
    if (s.rimborsoDi != null && nuove.progetto != null) {
      return setState(() => _errore = 'Un rimborso resta nel progetto della sua spesa');
    }
    ref
        .read(bozzaProvider.notifier)
        .scrivi(Bozza(spesa: widget.id, correzioni: c, piena: !_uguali(_corretta(s, c), s)));
    if (_errore != null) setState(() => _errore = null);
  }

  Future<void> _fai(Future<void> Function(CodaNotifier coda) che, {required String detto}) async {
    if (_lavoro) return;
    _lavoro = true;
    try {
      await che(ref.read(codaProvider.notifier));
    } catch (e) {
      _lavoro = false;
      if (mounted) setState(() => _errore = fraseErrore(e));
      return;
    }
    if (!mounted) return;
    _fatte = _correzioni;
    ref.read(bozzaProvider.notifier).svuota();
    avvisa(ScaffoldMessenger.of(context), detto);
    esci(context);
  }

  Future<void> _salva() async {
    final s = _spesa;
    if (s == null) return;
    final corretta = _corretta(s, _correzioni);
    if (_uguali(corretta, s) || _troppiRimborsi(corretta)) return;
    // Se ha cambiato mese, nella pagina a cui si torna non c'è più: si dice dov'è finita
    final mese = AnnoMese.di(corretta.data);
    await _fai(
      (coda) => coda.salva(corretta.con(modificata: DateTime.now().millisecondsSinceEpoch), prima: s),
      detto: 'Corretta: ${nomeEImporto(corretta)}${mese == AnnoMese.di(s.data) ? '' : ', ora a ${mese.nome}'}',
    );
  }

  Future<void> _togli() async {
    final s = _spesa!, rimborso = s.rimborsoDi != null;
    final via = switch (_rimborsi) {
      [] => '',
      [final r] => ' Se ne va anche il suo rimborso di ${euro(-r.importo, simbolo: true)}.',
      final tanti => ' Se ne vanno anche i suoi ${tanti.length} rimborsi.',
    };
    final si = await chiedi(
      context,
      domanda: rimborso ? 'Togli questo rimborso?' : 'Togli questa spesa?',
      spiegazione: '${nomeEImporto(s)}, ${quando(s.data, ref.read(oggiProvider))}.$via Non si può tornare indietro.',
      si: rimborso ? 'Toglilo' : 'Toglila',
      no: rimborso ? 'Lascialo' : 'Lasciala',
    );
    if (si && mounted) {
      await _fai((coda) => coda.togli(s), detto: '${rimborso ? 'Tolto il rimborso' : 'Tolta'}: ${nomeEImporto(s)}');
    }
  }

  // ------------------------------------------------------------------ i rimborsi

  /// Quelli di questa spesa, dal più recente.
  List<Spesa> _rimborsi = const [];

  /// Se questa è un rimborso, quanto ne può avere al massimo; null se la sua spesa non si trova.
  int? _massimo;

  /// Falso mentre un mese dove possono essercene sta ancora arrivando: non si sa quanto resta.
  bool _contati = true;

  /// Un rimborso arriva quasi sempre entro qualche settimana: si guarda nei tre mesi dalla spesa e in quello in corso,
  /// invece di chiedere al server anni di spese.
  List<Spesa> _cercaRimborsi(Spesa spesa) {
    final adesso = AnnoMese.di(ref.watch(oggiProvider)), mesi = [adesso];
    for (var m = AnnoMese.di(spesa.data); mesi.length < 4 && m.compareTo(adesso) < 0; m = m.dopo) {
      mesi.add(m);
    }
    final viste = [for (final m in mesi) ref.watch(vistaMeseProvider(m))];
    _contati = viste.every((v) => v.hasValue || v.hasError);
    return [for (final v in viste) ...?v.value?.spese.where((r) => r.rimborsoDi == spesa.id)]
      ..sort((a, b) => b.data.compareTo(a.data));
  }

  /// Quanto resta della sua spesa, senza contare lui. La spesa è di questo mese o di quello prima, se no non si guarda.
  int? _cercaMassimo(Spesa rimborso) {
    final spesa = [widget.mese, widget.mese.prima]
        .expand((m) => ref.watch(vistaMeseProvider(m)).value?.spese ?? const <Spesa>[])
        .where((s) => s.id == rimborso.rimborsoDi)
        .firstOrNull;
    if (spesa == null) return null;
    return _cercaRimborsi(spesa).where((r) => r.id != rimborso.id).fold<int>(spesa.importo, (n, r) => n + r.importo);
  }

  /// Vero se [s], corretta così, varrebbe meno di quello che è tornato indietro.
  bool _troppiRimborsi(Spesa s) => s.rimborsoDi == null
      ? s.importo + _rimborsi.fold<int>(0, (n, r) => n + r.importo) < 0
      : _massimo != null && -s.importo > _massimo!;

  Future<void> _rimborsa(int resta) async {
    final s = _spesa!, messaggero = ScaffoldMessenger.of(context);
    final fatto = await apriFoglio<int>(
      context,
      titolo: 'Segna un rimborso',
      contenuto: (context) => _FoglioRimborso(s, resta: resta),
    );
    if (fatto == null) return;
    avvisa(messaggero, 'Rimborso segnato: ${s.descrizione}, ${euro(fatto, simbolo: true)}');
    // Tornato indietro tutto: quello che si era comprato non c'è più
    if (fatto < resta || !mounted) return;
    await chiediSeToglierle(context, ref, ref.read(garanzieDiProvider((scontrino: null, spesa: s.id))));
  }

  Future<void> _togliRimborso(Spesa r) async {
    final messaggero = ScaffoldMessenger.of(context), quanto = euro(-r.importo, simbolo: true);
    final si = await chiedi(
      context,
      domanda: 'Togli questo rimborso?',
      spiegazione: '$quanto, ${quando(r.data, ref.read(oggiProvider))}. Non si può tornare indietro.',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (!si || !mounted) return;
    try {
      await ref.read(codaProvider.notifier).togli(r);
      avvisa(messaggero, 'Tolto il rimborso di $quanto');
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(bozzaProvider);
    final vista = ref.watch(vistaMeseProvider(widget.mese));
    final operazione = ref.watch(codaProvider).where((o) => o.id == widget.id).firstOrNull;
    if (!_lavoro) {
      // Prima nella coda: una correzione che ha cambiato mese non è più in quello dell'indirizzo
      _spesa = operazione?.dopo ?? vista.value?.spese.where((s) => s.id == widget.id).firstOrNull ?? _spesa;
    }
    final s = _spesa;
    if (s == null) return Cornice(titolo: 'La spesa', corpo: _assente(vista));

    final rimborso = s.rimborsoDi != null, daScontrino = s.scontrino != null;
    if (!_lavoro) {
      _rimborsi = rimborso || daScontrino ? const [] : _cercaRimborsi(s);
      _massimo = rimborso && !daScontrino ? _cercaMassimo(s) : null;
    }
    final corretta = _corretta(s, _correzioni), cambiata = !_uguali(corretta, s), troppi = _troppiRimborsi(corretta);
    return Cornice(
      titolo: rimborso ? 'Correggi il rimborso' : 'Correggi la spesa',
      onSalva: _salva,
      messaggio:
          _errore ??
          (troppi
              ? rimborso
                    ? 'Della sua spesa restano ${euro(_massimo!, simbolo: true)}'
                    : "Ha già dei rimborsi: l'importo non può essere meno di quelli"
              : cambiata
              ? 'Non ancora ${rimborso ? 'salvato' : 'salvata'}'
              : 'Tocca una riga per correggerla'),
      allarme: _errore != null || troppi,
      azioni: Row(
        children: [
          Premibile(
            onTap: _togli,
            etichetta: rimborso ? 'Togli il rimborso' : 'Togli la spesa',
            bordo: Sistem.bordoForte,
            child: const SizedBox.square(dimension: 54, child: Center(child: Icona(Icone.cestino, lato: 22))),
          ),
          const SizedBox(width: 8),
          Expanded(child: Pulsante('Salva le correzioni', alto: 56, onTap: cambiata && !troppi ? _salva : null)),
        ],
      ),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (operazione?.errore case final motivo?) ...[
            Text("Il Raspberry non l'ha accettata. $motivo", style: Stile.testo(14, colore: Sistem.forte)),
            const SizedBox(height: 12),
          ],
          RigheSpesa(
            FraseLetta(
              importo: corretta.importo,
              data: corretta.data,
              descrizione: corretta.descrizione,
              categoria: corretta.categoria,
              ambito: corretta.ambito,
              pagamento: corretta.pagamento,
              progetto: corretta.progetto,
            ),
            // Come in «Nuova spesa»: se ne parla solo per i lavori di casa
            detrazione: corretta.progetto == null || rimborso ? null : corretta.detrazione,
            nota: corretta.nota,
            onCorretta: _correggi,
          ),
          // Se viene da uno scontrino si rende da lì, articolo per articolo; una che il server non ha voluto va prima
          // sistemata, se no non vorrebbe nemmeno il rimborso
          if (!rimborso && !daScontrino && s.importo > 0 && operazione?.errore == null) ...[
            if (operazione == null) _Documenti(s, mese: widget.mese),
            const SizedBox(height: 16),
            _Rimborsi(
              _rimborsi,
              resta: s.importo + _rimborsi.fold<int>(0, (n, r) => n + r.importo),
              oggi: ref.watch(oggiProvider),
              onRimborsa: _contati ? _rimborsa : null,
              onTogli: _togliRimborso,
            ),
            // Una che il server non ha ancora non si può legare a una garanzia, né a un documento
            if (operazione == null) ...[_Garanzie(s, mese: widget.mese), _PrimoDocumento(s)],
          ],
        ],
      ),
    );
  }

  Widget _assente(AsyncValue<VistaMese> vista) => vista.hasValue
      ? Messaggio(
          titolo: "Questa spesa non c'è più",
          testo: 'È stata tolta, oppure spostata in un altro mese.',
          azione: 'Torna al mese',
          onAzione: () => context.go('/spese/${widget.mese}'),
        )
      : vista.hasError
      ? Messaggio(
          titolo: 'La spesa non arriva',
          testo: fraseErrore(vista.error),
          azione: 'Riprova',
          onAzione: () => ref.read(aggiornaProvider)(widget.mese),
        )
      : Text('Cerco la spesa…', style: Stile.testo(14, colore: Sistem.tenue));
}

/// Quello che è già tornato indietro, e «Segna un rimborso» finché resta qualcosa.
class _Rimborsi extends StatelessWidget {
  const _Rimborsi(
    this.rimborsi, {
    required this.resta,
    required this.oggi,
    required this.onRimborsa,
    required this.onTogli,
  });

  final List<Spesa> rimborsi;
  final int resta;
  final DateTime oggi;

  /// Null finché non si sa quanto [resta] davvero.
  final ValueChanged<int>? onRimborsa;
  final ValueChanged<Spesa> onTogli;

  @override
  Widget build(BuildContext context) => Scheda(
    righe: [
      for (final r in rimborsi)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 0, 4),
          child: Row(
            children: [
              const Icona(Icone.reso, lato: 18, colore: Sistem.forte),
              const SizedBox(width: 12),
              Expanded(child: DueRighe('Rimborso', maiuscola(quando(r.data, oggi)))),
              const SizedBox(width: 12),
              Text(euro(r.importo), style: Stile.numeri(14)),
              PulsanteIcona(
                Icone.cestino,
                etichetta: 'Togli il rimborso di ${euro(-r.importo, simbolo: true)}',
                lato: 18,
                onTap: () => onTogli(r),
              ),
            ],
          ),
        ),
      if (resta > 0)
        Premibile(
          onTap: onRimborsa == null ? null : () => onRimborsa!(resta),
          raggio: 0,
          anelloDentro: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  if (rimborsi.isEmpty) ...[
                    const Icona(Icone.reso, lato: 18, colore: Sistem.forte),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      rimborsi.isEmpty ? 'Segna un rimborso' : 'Segna un altro rimborso',
                      style: Stile.testo(14),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icona(Icone.avanti, lato: 18, colore: Sistem.forte),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// I documenti di questa spesa: si aprono da qui. Finché non si sa se ce ne sono, o se non c'è rete, non si dice niente.
class _Documenti extends ConsumerWidget {
  const _Documenti(this.spesa, {required this.mese});

  final Spesa spesa;
  final AnnoMese mese;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documenti = ref.watch(documentiSpesaProvider(spesa.id)).value ?? const <Documento>[];
    if (documenti.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Titoletto('Documenti', sopra: 14, azione: 'Aggiungi', onAzione: () => apriDocumentiSpesa(context, spesa)),
        Scheda(
          righe: [
            for (final d in documenti)
              RigaIcona(
                d.pdf ? Icone.documento : Icone.immagine,
                maiuscola(nomeDocumento(d.genere, spesa.pagamento)),
                sotto: d.nome,
                dopo: const Icona(Icone.avanti, lato: 18),
                onTap: () => context.push('/spesa/$mese/${spesa.id}/file/${d.id}'),
              ),
          ],
        ),
      ],
    );
  }
}

/// «Aggiungi un documento», in fondo, finché non ce n'è uno.
class _PrimoDocumento extends ConsumerWidget {
  const _PrimoDocumento(this.spesa);

  final Spesa spesa;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(documentiSpesaProvider(spesa.id)).value?.isEmpty ?? false
      ? Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Scheda(
            righe: [
              RigaIcona(
                Icone.documento,
                'Aggiungi un documento',
                sotto: 'Fattura, ricevuta o altro',
                dopo: const Icona(Icone.avanti, lato: 18),
                onTap: () => apriDocumentiSpesa(context, spesa),
              ),
            ],
          ),
        )
      : const SizedBox.shrink();
}

/// Le garanzie nate da questa spesa, e «Tieni la garanzia» finché non ce n'è una. Di quello che si consuma non si parla.
class _Garanzie extends ConsumerWidget {
  const _Garanzie(this.spesa, {required this.mese});

  final Spesa spesa;
  final AnnoMese mese;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenute = ref.watch(garanzieDiProvider((scontrino: null, spesa: spesa.id))), oggi = ref.watch(oggiProvider);
    if (tenute.isEmpty && siConsuma.contains(spesa.categoria)) return const SizedBox.shrink();
    const freccia = Icona(Icone.avanti, lato: 18);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Scheda(
        righe: [
          for (final g in tenute)
            RigaIcona(
              Icone.scudo,
              g.nome,
              sotto: g.finita(oggi) ? fraseFinita(g, oggi) : 'In garanzia fino ${alDi(g.finoAl, oggi)}',
              dopo: freccia,
              onTap: () => context.push('/garanzie/${g.id}'),
            ),
          if (tenute.isEmpty)
            RigaIcona(
              Icone.scudo,
              'Tieni la garanzia',
              sotto: 'Due anni per i difetti, dalla consegna',
              dopo: freccia,
              onTap: () => context.push(
                Uri(path: '/garanzie/nuova', queryParameters: {'spesa': spesa.id, 'mese': '$mese'}).toString(),
              ),
            ),
        ],
      ),
    );
  }
}

/// Quanto è tornato indietro e quando. Torna l'importo, in centesimi, quando il rimborso è al sicuro sul telefono.
class _FoglioRimborso extends ConsumerStatefulWidget {
  const _FoglioRimborso(this.spesa, {required this.resta});

  final Spesa spesa;

  /// Quanto se ne può ancora avere indietro.
  final int resta;

  @override
  ConsumerState<_FoglioRimborso> createState() => _FoglioRimborsoState();
}

class _FoglioRimborsoState extends ConsumerState<_FoglioRimborso> {
  /// Sempre lo stesso, anche se si riprova: il rimborso non entra due volte.
  final _id = nuovoId();

  // Quello che si può avere al massimo, tutto selezionato: chi ne ha avuto meno lo riscrive
  late final _testo = TextEditingController.fromValue(
    TextEditingValue(
      text: euro(widget.resta),
      selection: TextSelection(baseOffset: 0, extentOffset: euro(widget.resta).length),
    ),
  );
  final _fuoco = FocusNode();
  late DateTime _giorno = ref.read(oggiProvider);
  bool _lavoro = false;
  String? _errore;

  @override
  void dispose() {
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  int? get _importo => switch (centesimi(_testo.text)) {
    null || 0 => null,
    final c => c,
  };

  /// Perché così non si può segnare, o null.
  String? _sbagliato() {
    final importo = _importo, s = widget.spesa;
    if (importo == null) return 'Scrivi un importo, per esempio 42,50';
    if (importo > widget.resta) return 'Al massimo ${euro(widget.resta, simbolo: true)}: è quello che resta';
    if (_giorno.isBefore(s.data)) return 'La spesa è più recente: ${giornoIntero(s.data, ref.read(oggiProvider))}';
    return null;
  }

  Future<void> _segna() async {
    if (_lavoro) return;
    if (_sbagliato() case final perche?) return setState(() => _errore = perche);
    final s = widget.spesa, importo = _importo!;
    _lavoro = true;
    try {
      await ref
          .read(codaProvider.notifier)
          .salva(
            Spesa(
              id: _id,
              importo: -importo,
              data: _giorno,
              descrizione: s.descrizione,
              categoria: s.categoria,
              ambito: s.ambito,
              pagamento: s.pagamento,
              progetto: s.progetto,
              rimborsoDi: s.id,
              modificata: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      if (mounted) Navigator.pop(context, importo);
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
    } finally {
      _lavoro = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final oggi = ref.watch(oggiProvider), importo = _importo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Quanto è tornato indietro',
          child: TextField(
            controller: _testo,
            focusNode: _fuoco,
            autofocus: true,
            style: Stile.numeri(26, alto: 1.25),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            autocorrect: false,
            inputFormatters: [LengthLimitingTextInputFormatter(12)],
            onChanged: (_) => setState(() => _errore = null),
            onSubmitted: (_) => _segna(),
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: _errore != null,
          child: Text(
            _errore ??
                (widget.resta == widget.spesa.importo
                    ? 'La spesa era di ${euro(widget.resta, simbolo: true)}'
                    : 'Restano ${euro(widget.resta, simbolo: true)} di ${euro(widget.spesa.importo)}'),
            style: Stile.testo(14, colore: _errore == null ? Sistem.medio : Sistem.forte),
          ),
        ),
        const SizedBox(height: 12),
        Scheda(
          righe: [
            RigaValore(
              'Quando',
              giornoIntero(_giorno, oggi),
              icona: Icone.calendario,
              onTap: () async {
                final scelto = await chiediGiorno(context, _giorno, oggi);
                if (scelto != null && mounted) {
                  setState(() {
                    _giorno = scelto;
                    _errore = null;
                  });
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Pulsante(
          importo == null || importo > widget.resta
              ? 'Segna il rimborso'
              : 'Segna il rimborso di ${euro(importo, simbolo: true)}',
          onTap: _segna,
        ),
      ],
    );
  }
}
