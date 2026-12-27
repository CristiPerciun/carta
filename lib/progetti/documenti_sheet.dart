import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/file.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import '../spese/spesa.dart';
import 'dettaglio.dart';
import 'pezzi.dart';
import 'progetti.dart';

/// I documenti di una spesa in detrazione: quelli che ci sono, e quelli da aggiungere.
Future<void> apriDocumenti(BuildContext context, {required String progetto, required SpesaDetraibile spesa}) =>
    apriFoglio<void>(
      context,
      titolo: spesa.descrizione,
      contenuto: (_) => _Documenti(progetto: progetto, iniziale: spesa),
    );

class _Documenti extends ConsumerStatefulWidget {
  const _Documenti({required this.progetto, required this.iniziale});

  final String progetto;
  final SpesaDetraibile iniziale;

  @override
  ConsumerState<_Documenti> createState() => _DocumentiState();
}

class _DocumentiState extends ConsumerState<_Documenti> {
  /// Quello che si sta mandando, o che non è partito: riprovando non va scelto di nuovo. L'id resta lo stesso, così non
  /// entra due volte.
  ({FileScelto file, String genere, String id})? _daMandare;
  bool _lavoro = false;

  /// Che cosa non è andato.
  String? _errore;

  Future<void> _scegli(String genere) async {
    // Subito, dentro il tocco: se no iPhone non apre niente
    final scelta = ref.read(prendiFileProvider)();
    setState(() {
      _daMandare = null;
      _errore = null;
    });
    try {
      final file = await scelta;
      if (file == null || !mounted) return;
      _daMandare = (file: file, genere: genere, id: nuovoId());
    } on ErroreFile catch (e) {
      if (mounted) setState(() => _errore = e.messaggio);
      return;
    }
    await _manda();
  }

  Future<void> _manda() async {
    final d = _daMandare!, spesa = widget.iniziale.spesa, progetto = widget.progetto;
    final errore = await _fai(
      (progetti) => progetti.aggiungi(d.file, id: d.id, genere: d.genere, spesa: spesa, progetto: progetto),
    );
    // Rifiutato: rimandarlo uguale non serve, va scelto un altro file
    if (mounted && (errore == null || !errore.passa)) setState(() => _daMandare = null);
  }

  Future<void> _togli(Documento d) async {
    final si = await chiedi(
      context,
      domanda: 'Togli «${d.nome}»?',
      spiegazione: 'Si cancella anche dal Raspberry.',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (si && mounted) await _fai((progetti) => progetti.togli(d, progetto: widget.progetto));
  }

  /// L'errore, se non è andata: la frase si legge sotto le righe.
  Future<ErroreRete?> _fai(Future<void> Function(Progetti progetti) che) async {
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    ErroreRete? errore;
    try {
      await che(ref.read(progettiProvider));
    } on ErroreRete catch (e) {
      errore = e;
    }
    if (mounted) {
      setState(() {
        _lavoro = false;
        _errore = errore?.messaggio;
      });
    }
    return errore;
  }

  @override
  Widget build(BuildContext context) {
    final vista = ref.watch(vistaProgettoProvider(widget.progetto)).value;
    final d = vista?.dati.documenti.where((d) => d.spesa == widget.iniziale.spesa).firstOrNull ?? widget.iniziale;
    // Prima quelli che servono, e in fondo gli altri che ci sono
    final generi = {
      'fattura',
      'bonifico',
      for (final p in d.presenti)
        if (p.genere != 'altro') p.genere,
      'altro',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Per la detrazione servono la fattura e la prova del pagamento. Vanno bene una foto o un PDF.',
          style: Stile.testo(14, colore: Sistem.medio),
        ),
        const SizedBox(height: 16),
        Scheda(
          righe: [
            for (final genere in generi) ...[
              for (final p in d.presenti.where((p) => p.genere == genere)) _presente(p, d.pagamento),
              if (d.mancano.contains(genere) || genere == 'altro') _daAggiungere(genere, d.pagamento),
            ],
          ],
        ),
        if (_errore != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(_errore!, style: Stile.testo(14, colore: Sistem.forte)),
            ),
          ),
      ],
    );
  }

  Widget _presente(Documento p, Pagamento pagamento) => _Riga(
    icona: Icone.fatto,
    sopra: maiuscola(nomeDocumento(p.genere, pagamento)),
    sotto: p.nome,
    // La foto di uno scontrino sta con lo scontrino: si toglie da lì
    dopo: p.genere == 'foto'
        ? null
        : PulsanteIcona(Icone.cestino, etichetta: 'Togli ${p.nome}', onTap: _lavoro ? null : () => _togli(p)),
  );

  Widget _daAggiungere(String genere, Pagamento pagamento) {
    final daMandare = _daMandare?.genere == genere ? _daMandare : null, altro = genere == 'altro';
    return _Riga(
      icona: altro ? Icone.piu : Icone.manca,
      sopra: maiuscola(nomeDocumento(genere, pagamento)),
      sotto: daMandare != null
          ? '${_lavoro ? 'Mando' : 'Non ancora mandato:'} ${daMandare.file.nome}'
          : altro
          ? "Un'altra pagina, una dichiarazione"
          : 'Manca',
      dopo: daMandare != null && _lavoro ? null : Sottolineata(daMandare == null ? 'Aggiungi' : 'Riprova'),
      onTap: _lavoro ? null : (daMandare == null ? () => _scegli(genere) : _manda),
    );
  }
}

class _Riga extends StatelessWidget {
  const _Riga({required this.icona, required this.sopra, required this.sotto, this.dopo, this.onTap});

  final Icone icona;
  final String sopra, sotto;
  final Widget? dopo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final riga = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: EdgeInsets.fromLTRB(14, 7, dopo is PulsanteIcona ? 6 : 14, 7),
      child: Row(
        children: [
          Icona(icona, colore: Sistem.testo),
          const SizedBox(width: 12),
          Expanded(child: DueRighe(sopra, sotto)),
          if (dopo != null) ...[const SizedBox(width: 12), dopo!],
        ],
      ),
    );
    return onTap == null ? riga : Premibile(onTap: onTap, raggio: 0, anelloDentro: true, child: riga);
  }
}
