import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/condividi_pulsante.dart';
import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../mese/riquadri.dart';
import '../spese/apri.dart';
import '../spese/avvio.dart';
import '../spese/righe.dart';
import '../spese/spesa.dart';
import 'dettaglio.dart';
import 'documenti_sheet.dart';
import 'pezzi.dart';
import 'progetti.dart';
import 'progetto.dart';
import 'progetto_sheet.dart';

/// Un lavoro: quanto resta, che cosa si può ancora rendere, le spese di tutti gli anni, i documenti per la detrazione.
class ProgettoPage extends ConsumerStatefulWidget {
  const ProgettoPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<ProgettoPage> createState() => _ProgettoPageState();
}

class _ProgettoPageState extends ConsumerState<ProgettoPage> {
  bool _provo = false;

  Future<void> _riprova() async {
    setState(() => _provo = true);
    await ref.read(progettiProvider).rileggi(widget.id);
    if (mounted) setState(() => _provo = false);
  }

  void _indietro() => context.canPop() ? context.pop() : context.go('/progetti');

  @override
  Widget build(BuildContext context) {
    final vista = ref.watch(vistaProgettoProvider(widget.id)), v = vista.value;
    // Il nome e il budget il telefono li sa già dalla lista: si vedono mentre arriva il resto, o se non arriva
    final p = sparito(vista.error)
        ? null
        : v?.dati.progetto ?? ref.watch(avvioProvider.select((a) => a.value?.progetto(widget.id)));
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(progettiProvider).rileggi(widget.id),
        child: SingleChildScrollView(
          primary: true,
          physics: const AlwaysScrollableScrollPhysics(),
          child: Colonna(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Testata(p, onIndietro: _indietro),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [if (p != null) _Budget(p), if (v == null) _assente(vista) else _Pagina(v)],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _assente(AsyncValue<VistaProgetto> vista) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 0),
    child: !vista.hasError
        ? DopoUnAttimo(
            child: Text('Leggo il progetto…', style: Stile.testo(14, colore: Sistem.tenue)),
          )
        : sparito(vista.error)
        ? Messaggio(
            titolo: 'Il progetto non si trova',
            testo: fraseErrore(vista.error),
            azione: 'Vai ai progetti',
            onAzione: () => context.go('/progetti'),
          )
        : Messaggio(
            titolo: 'Il progetto non arriva',
            testo: fraseErrore(vista.error),
            azione: _provo ? 'Provo…' : 'Riprova',
            onAzione: _provo ? null : _riprova,
          ),
  );
}

/// La freccia, il nome grande, a che punto è, la matita. Se il nome è lungo, lo stato va sotto.
class _Testata extends StatelessWidget {
  const _Testata(this.progetto, {required this.onIndietro});

  final Progetto? progetto;
  final VoidCallback onIndietro;

  @override
  Widget build(BuildContext context) {
    final p = progetto;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 12, 8),
      child: Row(
        children: [
          PulsanteIcona(Icone.indietro, etichetta: 'Indietro', lato: 22, onTap: onIndietro),
          const SizedBox(width: 4),
          Expanded(
            child: p == null
                ? const SizedBox()
                : Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Semantics(header: true, child: Text(p.nome, style: Stile.titolo(28))),
                      Text(p.stato.nome, style: Stile.testo(14, colore: Sistem.tenue)),
                    ],
                  ),
          ),
          if (p != null) ...[
            const SizedBox(width: 4),
            PulsanteIcona(
              Icone.matita,
              etichetta: 'Modifica il progetto',
              onTap: () => apriSchedaProgetto(context, progetto: p),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tutto quello che sta sotto il budget.
class _Pagina extends ConsumerWidget {
  const _Pagina(this.vista);

  final VistaProgetto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oggi = ref.watch(oggiProvider);
    final DettaglioProgetto(progetto: p, :spese, :documenti) = vista.dati;
    // Senza rete i dati possono essere di giorni fa, e il tempo per rendere intanto finito
    final resi = [
      for (final r in vista.dati.resi)
        if (!r.entro.isBefore(oggi)) r,
    ];
    void nuova() => context.push(Uri(path: '/nuova', queryParameters: {'progetto': p.id}).toString());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: DatiDiPrima(vista.vecchia ? 'Il Raspberry non risponde: dati ${diQuando(vista.quando, oggi)}' : null),
        ),
        if (p.nota.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text(p.nota, style: Stile.testo(14, colore: Sistem.medio)),
          ),
        if (resi.isNotEmpty) ...[
          const Titoletto('Si può ancora rendere'),
          Scheda(
            righe: [
              for (final r in resi)
                _Riga(
                  onTap: () => context.push('/scontrino/${r.scontrino}/spesa'),
                  icona: Icone.reso,
                  sopra: r.titolo,
                  sotto: '${r.negozio.isEmpty ? 'Fino' : '${r.negozio}, fino'} ${alGiorno(r.entro, oggi)}',
                  dopo: Text(_mancano(giorniTra(oggi, r.entro)), style: Stile.numeri(14)),
                ),
            ],
          ),
        ],
        Titoletto('Spese', azione: 'Aggiungi', onAzione: nuova),
        Scheda(
          righe: [
            if (spese.isEmpty)
              _Riga(
                onTap: nuova,
                sopra: 'Ancora nessuna spesa',
                sotto: 'Scrivi la prima come la diresti: «vernice 38»',
                dopo: const Icona(Icone.avanti, colore: Sistem.forte),
              ),
            for (final s in spese)
              _Riga(
                onTap: () => apriSpesa(context, s),
                sopra: s.descrizione,
                sotto: _nota(s, oggi),
                dopo: ImportoSpesa(s),
              ),
          ],
        ),
        if (documenti.isNotEmpty) ...[
          const Titoletto('Per la detrazione'),
          Scheda(
            righe: [
              for (final d in documenti)
                _Riga(
                  // In contanti non c'è documento che basti: si può solo correggere la spesa
                  onTap: d.pagamento == Pagamento.contanti
                      ? () => apriSpesa(context, spese.firstWhere((s) => s.id == d.spesa))
                      : () => apriDocumenti(context, progetto: p.id, spesa: d),
                  icona: d.mancano.isEmpty ? Icone.fatto : Icone.manca,
                  sopra: d.descrizione,
                  sotto: fraseDocumenti(d),
                  dopo: d.mancano.isEmpty || d.pagamento == Pagamento.contanti ? null : const Sottolineata('Aggiungi'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          PulsanteRaccogli(
            'Raccogli tutto in una cartella',
            che: (
              percorso: '/progetti/${p.id}/documenti.zip',
              contenuto: [
                for (final d in documenti) ...[d.spesa, for (final f in d.presenti) f.id],
              ].join(' '),
            ),
            nome: '${p.nome} - documenti.zip',
            dentro: fraseCartella(documenti),
            icona: Icone.raccogli,
            alto: 56,
          ),
        ],
      ],
    );
  }

  /// «7 gennaio, bonifico»: come si è pagato si dice solo se non è la carta.
  static String _nota(Spesa s, DateTime oggi) =>
      '${giornoEMese(s.data, oggi)}${s.pagamento == Pagamento.carta ? '' : ', ${s.pagamento.nome.toLowerCase()}'}';

  static String _mancano(int giorni) => giorni == 0 ? 'oggi' : (giorni == 1 ? '1 giorno' : '$giorni giorni');
}

/// Quanto resta, in grande; sotto, lo speso e il budget.
class _Budget extends StatelessWidget {
  const _Budget(this.progetto);

  final Progetto progetto;

  @override
  Widget build(BuildContext context) {
    final p = progetto, resta = p.resta;
    final (titolo, importo) = switch (resta) {
      null => ('Speso', p.speso),
      final r when r < 0 => ('Oltre il budget', -r),
      final r => (p.stato == StatoProgetto.finito ? 'Avanzati' : 'Restano', r),
    };
    Widget voce(String nome, String valore) => Text.rich(
      TextSpan(
        text: '$nome ',
        children: [TextSpan(text: valore, style: Stile.numeri(14))],
      ),
      style: Stile.testo(14, colore: Sistem.medio),
    );
    return Riquadro(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titolo, style: Stile.testo(14, colore: Sistem.medio)),
          SuUnaRiga(euro(importo, simbolo: true), stile: Stile.numeri(38, alto: 1.2)),
          const SizedBox(height: 14),
          if (p.parte case final parte?) ...[
            BarraBudget(parte, alta: 12, fondo: Sistem.n600),
            const SizedBox(height: 14),
          ],
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              children: resta == null
                  ? [
                      Text(
                        p.spese == 0 ? 'Nessuna spesa' : quanteSpese(p.spese),
                        style: Stile.testo(14, colore: Sistem.medio),
                      ),
                      Text('Senza budget', style: Stile.testo(14, colore: Sistem.medio)),
                    ]
                  : [voce('Speso', euro(p.speso)), voce('Budget', euro(p.budget!))],
            ),
          ),
        ],
      ),
    );
  }
}

class _Riga extends StatelessWidget {
  const _Riga({required this.onTap, this.icona, required this.sopra, required this.sotto, this.dopo});

  final VoidCallback onTap;
  final Icone? icona;
  final String sopra, sotto;
  final Widget? dopo;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    raggio: 0,
    anelloDentro: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          if (icona != null) ...[Icona(icona!, colore: Sistem.testo), const SizedBox(width: 12)],
          Expanded(child: DueRighe(sopra, sotto)),
          if (dopo != null) ...[const SizedBox(width: 12), dopo!],
        ],
      ),
    ),
  );
}
