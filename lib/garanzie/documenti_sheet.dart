import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/file.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../scontrini/parti_scontrino.dart';
import '../spese/fogli.dart';
import '../spese/manda_documento.dart';
import 'frasi.dart';
import 'garanzia.dart';
import 'garanzie.dart';

/// I documenti di una garanzia: quelli che ci sono, e quelli da aggiungere.
Future<void> apriDocumentiGaranzia(BuildContext context, Garanzia garanzia) =>
    apriFoglio<void>(context, titolo: 'Documenti', contenuto: (_) => _Documenti(garanzia));

/// L'icona di ogni genere di documento.
Icone iconaDocumento(String genere) => switch (genere) {
  'libretto' => Icone.libretto,
  'etichetta' => Icone.foto,
  'prova' => Icone.scontrino,
  _ => Icone.documento,
};

class _Documenti extends ConsumerStatefulWidget {
  const _Documenti(this.iniziale);

  final Garanzia iniziale;

  @override
  ConsumerState<_Documenti> createState() => _DocumentiState();
}

class _DocumentiState extends ConsumerState<_Documenti> with MandaDocumento {
  Garanzie get _garanzie => ref.read(garanzieProvider);

  @override
  Future<void> manda(FileScelto file, {required String id, required String genere}) =>
      _garanzie.aggiungi(file, id: id, genere: genere, garanzia: widget.iniziale.id);

  Future<void> _togli(String nome, Future<void> Function() come) async {
    final si = await chiedi(
      context,
      domanda: 'Togli «$nome»?',
      spiegazione: 'Si cancella anche dal Raspberry.',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (si && mounted) await fai(come);
  }

  Future<void> _indirizzo(Garanzia g) async {
    final pagina = await chiediPagina(context, titolo: 'Indirizzo del libretto', attuale: g.libretto);
    if (pagina == null || !mounted) return;
    await fai(() => _garanzie.salva(g.con(libretto: pagina, modificata: dopoDi(ref, g))));
  }

  @override
  Widget build(BuildContext context) {
    final g = ref.watch(garanziaProvider(widget.iniziale.id)).value ?? widget.iniziale;
    bool ha(String genere) => g.di(genere).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Scheda(
          righe: [
            for (final genere in const ['libretto', 'etichetta', 'prova', 'altro'])
              for (final d in g.di(genere)) _presente(d),
            if (g.libretto.isNotEmpty)
              RigaIcona(
                Icone.collegamento,
                'Indirizzo del libretto',
                sotto: g.libretto,
                onTap: lavoro ? null : () => _indirizzo(g),
                dopo: _cestino(
                  'Togli il collegamento al libretto',
                  () => _togli(
                    'Indirizzo del libretto',
                    () => _garanzie.salva(g.con(libretto: '', modificata: dopoDi(ref, g))),
                  ),
                ),
              ),
            if (!ha('libretto')) _daAggiungere('libretto', 'Un PDF o una foto, fino a 25 MB'),
            if (g.libretto.isEmpty && !ha('libretto'))
              RigaIcona(
                Icone.collegamento,
                'Indirizzo del libretto',
                sotto: 'Una pagina, se non hai il file',
                dopo: const Sottolineata('Aggiungi'),
                onTap: lavoro ? null : () => _indirizzo(g),
              ),
            if (!ha('etichetta')) _daAggiungere('etichetta', 'Una foto: ci sono modello e matricola'),
            if (!ha('prova') && g.scontrino == null) _daAggiungere('prova', 'Lo scontrino o la fattura'),
            _daAggiungere('altro', 'Un certificato, una ricevuta, una seconda foto'),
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

  Widget _presente(DocumentoGaranzia d) => RigaIcona(
    iconaDocumento(d.genere),
    nomeDelDocumento(d.genere),
    sotto: d.nome,
    dopo: _cestino('Togli ${d.nome}', () => _togli(d.nome, () => _garanzie.togliDocumento(d.id))),
  );

  Widget _cestino(String etichetta, VoidCallback togli) =>
      PulsanteIcona(Icone.cestino, etichetta: etichetta, lato: 18, onTap: lavoro ? null : togli);

  Widget _daAggiungere(String genere, String spiega) {
    final daMandare = this.daMandare?.genere == genere ? this.daMandare : null;
    return RigaIcona(
      genere == 'altro' ? Icone.piu : iconaDocumento(genere),
      nomeDelDocumento(genere),
      sotto: daMandare == null ? spiega : '${lavoro ? 'Mando' : 'Non ancora mandato:'} ${daMandare.file.nome}',
      dopo: daMandare != null && lavoro ? null : Sottolineata(daMandare == null ? 'Aggiungi' : 'Riprova'),
      onTap: lavoro
          ? null
          : daMandare == null
          ? () => scegliDocumento(genere, massimo: genere == 'libretto' ? pesoLibretto : pesoMassimo)
          : mandaScelto,
    );
  }
}
