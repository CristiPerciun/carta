import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/file.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/documenti.dart';
import '../spese/manda_documento.dart';
import '../spese/spesa.dart';
import 'dettaglio.dart';
import 'pezzi.dart';
import 'progetti.dart';

/// I documenti di una spesa in detrazione, dal suo progetto: quelli che ci sono, e quelli che mancano.
Future<void> apriDocumenti(BuildContext context, {required String progetto, required SpesaDetraibile spesa}) =>
    apriFoglio<void>(
      context,
      titolo: spesa.descrizione,
      contenuto: (_) => _Documenti(
        spesa: spesa.spesa,
        pagamento: spesa.pagamento,
        progetto: progetto,
        detrazione: true,
        dalProgetto: spesa,
      ),
    );

/// Quelli di una spesa qualunque, dalla sua pagina.
Future<void> apriDocumentiSpesa(BuildContext context, Spesa spesa) => apriFoglio<void>(
  context,
  titolo: 'Documenti',
  contenuto: (_) =>
      _Documenti(spesa: spesa.id, pagamento: spesa.pagamento, progetto: spesa.progetto, detrazione: spesa.detrazione),
);

class _Documenti extends ConsumerStatefulWidget {
  const _Documenti({
    required this.spesa,
    required this.pagamento,
    required this.progetto,
    required this.detrazione,
    this.dalProgetto,
  });

  /// L'id.
  final String spesa;
  final Pagamento pagamento;
  final String? progetto;

  /// Se va in detrazione la fattura e la prova del pagamento non sono in più: mancano.
  final bool detrazione;

  /// Com'era nella pagina del progetto, se si arriva da lì.
  final SpesaDetraibile? dalProgetto;

  @override
  ConsumerState<_Documenti> createState() => _DocumentiState();
}

class _DocumentiState extends ConsumerState<_Documenti> with MandaDocumento {
  @override
  Future<void> manda(FileScelto file, {required String id, required String genere}) async {
    await ref
        .read(progettiProvider)
        .aggiungi(file, id: id, genere: genere, spesa: widget.spesa, progetto: widget.progetto);
    if (mounted) ref.invalidate(documentiSpesaProvider(widget.spesa));
  }

  Future<void> _togli(Documento d) async {
    final si = await chiedi(
      context,
      domanda: 'Togli «${d.nome}»?',
      spiegazione: 'Si cancella anche dal Raspberry.',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (!si || !mounted) return;
    await fai(() => ref.read(progettiProvider).togli(d, progetto: widget.progetto));
    if (mounted) ref.invalidate(documentiSpesaProvider(widget.spesa));
  }

  (List<Documento> presenti, List<String> mancano) _guarda() {
    if (widget.dalProgetto case final iniziale?) {
      final vista = ref.watch(vistaProgettoProvider(widget.progetto!)).value;
      final d = vista?.dati.documenti.where((d) => d.spesa == widget.spesa).firstOrNull ?? iniziale;
      return (d.presenti, d.mancano);
    }
    final presenti = ref.watch(documentiSpesaProvider(widget.spesa)).value ?? const <Documento>[];
    return (
      presenti,
      [
        for (final genere in const ['fattura', 'bonifico'])
          if (!presenti.any((p) => p.genere == genere)) genere,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final (presenti, mancano) = _guarda();
    // Prima quelli che servono, e in fondo gli altri che ci sono
    final generi = {
      'fattura',
      'bonifico',
      for (final p in presenti)
        if (p.genere != 'altro') p.genere,
      'altro',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.detrazione
              ? 'Per la detrazione servono la fattura e la prova del pagamento. Vanno bene una foto o un PDF.'
              : 'Una foto o un PDF: resta con la spesa, e lo riapri da lì.',
          style: Stile.testo(14, colore: Sistem.medio),
        ),
        const SizedBox(height: 16),
        Scheda(
          righe: [
            for (final genere in generi) ...[
              for (final p in presenti.where((p) => p.genere == genere)) _presente(p, widget.pagamento),
              if (mancano.contains(genere) || genere == 'altro') _daAggiungere(genere, widget.pagamento),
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
      icona: altro || !widget.detrazione ? Icone.piu : Icone.manca,
      sopra: maiuscola(nomeDocumento(genere, pagamento)),
      sotto: daMandare != null
          ? '${lavoro ? 'Mando' : 'Non ancora mandato:'} ${daMandare.file.nome}'
          : altro
          ? "Un'altra pagina, una dichiarazione"
          : widget.detrazione
          ? 'Manca'
          : genere == 'fattura'
          ? 'O la ricevuta del lavoro'
          : 'La prova che hai pagato',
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
