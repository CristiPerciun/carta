import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/file.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/manda_documento.dart';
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

class _DocumentiState extends ConsumerState<_Documenti> with MandaDocumento {
  @override
  Future<void> manda(FileScelto file, {required String id, required String genere}) => ref
      .read(progettiProvider)
      .aggiungi(file, id: id, genere: genere, spesa: widget.iniziale.spesa, progetto: widget.progetto);

  Future<void> _togli(Documento d) async {
    final si = await chiedi(
      context,
      domanda: 'Togli «${d.nome}»?',
      spiegazione: 'Si cancella anche dal Raspberry.',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (si && mounted) await fai(() => ref.read(progettiProvider).togli(d, progetto: widget.progetto));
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
        if (errore != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(errore!, style: Stile.testo(14, colore: Sistem.forte)),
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
        : PulsanteIcona(Icone.cestino, etichetta: 'Togli ${p.nome}', onTap: lavoro ? null : () => _togli(p)),
  );

  Widget _daAggiungere(String genere, Pagamento pagamento) {
    final daMandare = this.daMandare?.genere == genere ? this.daMandare : null, altro = genere == 'altro';
    return _Riga(
      icona: altro ? Icone.piu : Icone.manca,
      sopra: maiuscola(nomeDocumento(genere, pagamento)),
      sotto: daMandare != null
          ? '${lavoro ? 'Mando' : 'Non ancora mandato:'} ${daMandare.file.nome}'
          : altro
          ? "Un'altra pagina, una dichiarazione"
          : 'Manca',
      dopo: daMandare != null && lavoro ? null : Sottolineata(daMandare == null ? 'Aggiungi' : 'Riprova'),
      onTap: lavoro ? null : (daMandare == null ? () => scegliDocumento(genere) : mandaScelto),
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
