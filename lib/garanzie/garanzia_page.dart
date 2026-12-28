import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/fuori.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../mese/riquadri.dart';
import '../progetti/pezzi.dart';
import '../ricorrenti/fogli_voce.dart';
import '../scontrini/parti_scontrino.dart';
import '../spese/cornice.dart';
import 'documenti_sheet.dart';
import 'frasi.dart';
import 'garanzia.dart';
import 'garanzie.dart';
import 'pezzi.dart';

/// Una cosa in garanzia, per il giorno in cui si rompe: fino a quando è coperta, da chi andare, lo scontrino da mostrare e il
/// libretto.
class GaranziaPage extends ConsumerStatefulWidget {
  const GaranziaPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<GaranziaPage> createState() => _GaranziaPageState();
}

class _GaranziaPageState extends ConsumerState<GaranziaPage> {
  /// Quella appena tolta: la pagina la mostra ancora, mentre se ne va.
  Garanzia? _tolta;
  bool _lavoro = false;
  String? _errore;

  Garanzie get _garanzie => ref.read(garanzieProvider);

  Future<bool> _fai(Future<void> Function() che) async {
    if (_lavoro) return false;
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    try {
      await che();
      return true;
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
      return false;
    } finally {
      if (mounted) setState(() => _lavoro = false);
    }
  }

  /// Il giorno della riparazione, o nessuno: allora la fine torna quella di prima.
  Future<void> _ripara(Garanzia g, DateTime oggi) async {
    final scelta = await chiediData(
      context,
      titolo: 'Riparata il',
      attuale: g.riparata ?? oggi,
      oggi: oggi,
      dal: g.consegnata,
      al: oggi,
      senza: g.riparata == null ? null : 'Non è stata riparata',
    );
    if (scelta == null || !mounted || scelta.$1 == g.riparata) return;
    await _fai(() => _garanzie.salva(g.con(riparata: () => scelta.$1, modificata: dopoDi(ref, g))));
  }

  Future<void> _togli(Garanzia g) async {
    final messaggero = ScaffoldMessenger.of(context);
    final si = await chiedi(
      context,
      domanda: "Non ce l'hai più?",
      spiegazione: [
        '${g.nome} esce dalle garanzie',
        if (g.documenti.isNotEmpty) ', e i suoi documenti si cancellano',
        '.',
        if (g.spesa != null) ' La spesa resta${g.scontrino == null ? '' : ', con il suo scontrino'}.',
      ].join(),
      si: 'Toglila',
      no: 'Lasciala',
    );
    if (!si || !mounted) return;
    _tolta = g;
    if (!await _fai(() => _garanzie.togli(g.id))) {
      _tolta = null;
      return;
    }
    if (!mounted) return;
    avvisa(messaggero, 'Tolta: ${g.nome}');
    esci(context, '/garanzie');
  }

  @override
  Widget build(BuildContext context) {
    final vista = ref.watch(garanziaProvider(widget.id)), g = _tolta ?? vista.value;
    if (g == null) return Pagina(titolo: 'Garanzia', altrimenti: '/garanzie', corpo: _assente(vista));
    final oggi = ref.watch(oggiProvider), tutte = ref.watch(vistaGaranzieProvider).value;
    return Pagina(
      titolo: g.nome,
      altrimenti: '/garanzie',
      azioni: [
        PulsanteIcona(
          Icone.matita,
          etichetta: 'Modifica',
          onTap: _lavoro ? null : () => context.push('/garanzie/${g.id}/modifica'),
        ),
      ],
      piede: _errore == null ? null : FraseInFondo(_errore, allarme: true),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tutte != null && tutte.vecchia)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: DatiDiPrima('Il Raspberry non risponde: dati ${diQuando(tutte.quando, oggi)}'),
            ),
          _FinoAQuando(g, oggi: oggi, onDocumenti: () => apriDocumentiGaranzia(context, g)),
          const Titoletto('Se si rompe'),
          _SeSiRompe(g, oggi: oggi, onRipara: _lavoro ? null : () => _ripara(g, oggi)),
          Titoletto('Documenti', azione: 'Aggiungi', onAzione: () => apriDocumentiGaranzia(context, g)),
          _Documenti(g, oggi: oggi),
          const SizedBox(height: 14),
          Center(child: Collegamento("Non ce l'ho più", onTap: _lavoro ? null : () => _togli(g))),
        ],
      ),
    );
  }

  Widget _assente(AsyncValue<Garanzia?> vista) => vista.hasError
      ? Messaggio(
          titolo: 'La garanzia non arriva',
          testo: fraseErrore(vista.error),
          azione: _lavoro ? 'Provo…' : 'Riprova',
          onAzione: _lavoro ? null : () => _fai(_garanzie.rileggi),
        )
      : vista.hasValue
      ? Messaggio(
          titolo: "Questa garanzia non c'è più",
          testo: 'È stata tolta.',
          azione: 'Vai alle garanzie',
          onAzione: () => context.go('/garanzie'),
        )
      : DopoUnAttimo(
          child: Text('Cerco la garanzia…', style: Stile.testo(14, colore: Sistem.tenue)),
        );
}

// ---------------------------------------------------------------------- fino a quando

class _FinoAQuando extends ConsumerWidget {
  const _FinoAQuando(this.garanzia, {required this.oggi, required this.onDocumenti});

  final Garanzia garanzia;
  final DateTime oggi;
  final VoidCallback onDocumenti;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = garanzia, prova = provaDi(g), libretto = g.di('libretto').firstOrNull;
    final daIeri = g.consegnata.isAfter(oggi) ? 'Consegna' : 'Consegnata';
    return Riquadro(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QuantoResta.finoAl(g.finoAl, oggi),
          const SizedBox(height: 14),
          BarraResta(g.resta(oggi), alta: 12, passata: Sistem.n500, spazio: 2),
          const SizedBox(height: 6),
          // Ai due lati, o una sotto l'altra se non ci stanno
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text('$daIeri ${ilGiornoEMese(g.consegnata, oggi)}', style: Stile.testo(13, colore: Sistem.medio)),
              Text(quantoDura(g), style: Stile.testo(13, colore: Sistem.medio)),
            ],
          ),
          const SizedBox(height: 14),
          DuePulsanti(
            prova == null
                ? Pulsante('Aggiungi lo scontrino', stretto: true, primario: false, onTap: onDocumenti)
                : Pulsante(mostraProva(g, corto: true), stretto: true, onTap: () => context.push(prova)),
            Pulsante(
              libretto == null && g.libretto.isEmpty ? 'Aggiungi il libretto' : 'Apri il libretto',
              stretto: true,
              primario: false,
              onTap: libretto != null
                  ? () => context.push(fileDi(g, libretto))
                  : g.libretto.isEmpty
                  ? onDocumenti
                  : () => ref.read(apriFuoriProvider)(Uri.parse(g.libretto)),
            ),
            serve: 320,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------- se si rompe

class _SeSiRompe extends ConsumerWidget {
  const _SeSiRompe(this.garanzia, {required this.oggi, required this.onRipara});

  final Garanzia garanzia;
  final DateTime oggi;
  final VoidCallback? onRipara;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = garanzia, dove = indirizzoDi(g.assistenza);
    final (prima, chi, dopo) = daChiAndare(g, oggi);
    return Scheda(
      righe: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text.rich(
            TextSpan(
              text: prima,
              children: [
                TextSpan(text: chi, style: Stile.nome(14)),
                TextSpan(text: dopo),
              ],
            ),
            style: Stile.testo(14),
          ),
        ),
        RigaIcona(
          Icone.telefono,
          'Assistenza della marca',
          sotto: g.assistenza.isEmpty ? 'Scrivi il numero: di solito è sul libretto' : g.assistenza,
          dopo: g.assistenza.isNotEmpty && dove == null ? null : const Icona(Icone.avanti, lato: 18),
          onTap: g.assistenza.isEmpty
              ? () => context.push('/garanzie/${g.id}/modifica')
              : dove == null
              ? null
              : () => ref.read(apriFuoriProvider)(dove),
        ),
        // Finita, o non ancora arrivata: non c'è niente da segnare
        if (g.riparata != null || !g.finita(oggi) && !g.consegnata.isAfter(oggi))
          RigaIcona(
            Icone.chiaveInglese,
            g.riparata == null ? 'Segna una riparazione' : 'Riparata in garanzia',
            sotto: fraseRiparazione(g, oggi),
            dopo: const Icona(Icone.avanti, lato: 18),
            onTap: onRipara,
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------- i documenti

class _Documenti extends ConsumerWidget {
  const _Documenti(this.garanzia, {required this.oggi});

  final Garanzia garanzia;
  final DateTime oggi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const freccia = Icona(Icone.avanti, lato: 18);
    final g = garanzia, data = g.dataSpesa, importo = g.importo, scritta = modelloEMatricola(g);
    final etichette = g.di('etichetta').toList();
    final righe = [
      if (g.spesa != null && data != null && importo != null)
        RigaIcona(
          g.scontrino == null ? Icone.scrivi : Icone.scontrino,
          g.scontrino == null ? 'Spesa' : 'Scontrino',
          sotto: [
            if (g.negozio.isNotEmpty) g.negozio,
            giornoEMese(data, oggi),
            euro(importo, simbolo: true),
          ].join(', '),
          dopo: freccia,
          onTap: () => context.push(
            g.scontrino == null ? '/spesa/${AnnoMese.di(data)}/${g.spesa}' : '/scontrino/${g.scontrino}/spesa',
          ),
        ),
      for (final d in g.di('libretto'))
        RigaIcona(
          Icone.libretto,
          'Libretto',
          sotto: cheFile(d),
          dopo: freccia,
          onTap: () => context.push(fileDi(g, d)),
        ),
      if (g.libretto.isNotEmpty)
        RigaIcona(
          Icone.collegamento,
          'Libretto',
          sotto: Uri.parse(g.libretto).host,
          dopo: freccia,
          onTap: () => ref.read(apriFuoriProvider)(Uri.parse(g.libretto)),
        ),
      for (final (i, d) in etichette.indexed)
        RigaIcona(
          Icone.foto,
          'Etichetta',
          sotto: i == 0 && scritta.isNotEmpty ? scritta : cheFile(d),
          dopo: freccia,
          onTap: () => context.push(fileDi(g, d)),
        ),
      // Scritti a mano, senza la foto
      if (etichette.isEmpty && scritta.isNotEmpty) RigaIcona(Icone.foto, 'Etichetta', sotto: scritta),
      for (final genere in const ['prova', 'altro'])
        for (final d in g.di(genere))
          RigaIcona(
            iconaDocumento(genere),
            nomeDelDocumento(genere),
            sotto: '${d.nome}, ${cheFile(d)}',
            dopo: freccia,
            onTap: () => context.push(fileDi(g, d)),
          ),
      if (g.nota.isNotEmpty) RigaIcona(Icone.scrivi, g.nota),
    ];
    return Scheda(
      righe: righe.isNotEmpty
          ? righe
          : [
              RigaIcona(
                Icone.documento,
                'Ancora niente',
                sotto: "Il libretto, una foto dell'etichetta, la prova d'acquisto",
                dopo: const Sottolineata('Aggiungi'),
                onTap: () => apriDocumentiGaranzia(context, g),
              ),
            ],
    );
  }
}
