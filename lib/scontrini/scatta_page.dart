import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/file.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../mese/riquadri.dart';
import '../spese/avvio.dart';
import '../spese/cornice.dart';
import 'coda_foto.dart';
import 'parti_scontrino.dart';
import 'scatto.dart';

/// Lo scontrino appena fotografato: si guarda se si legge, si sceglie il progetto, e via. La fotocamera l'ha già aperta
/// chi ha portato qui (scatto.dart); se la si annulla restano le due strade, scattare o scegliere un file.
class ScattaPage extends ConsumerStatefulWidget {
  const ScattaPage({super.key});

  @override
  ConsumerState<ScattaPage> createState() => _ScattaPageState();
}

class _ScattaPageState extends ConsumerState<ScattaPage> {
  bool _salvo = false;

  /// Quello appena salvato: la pagina lo mostra ancora, mentre se ne va.
  Scatto? _salvato;

  ScattoNotifier get _scatto => ref.read(scattoProvider.notifier);

  Future<void> _vaBene() async {
    final s = ref.read(scattoProvider);
    if (_salvo || s.pezzi.isEmpty || s.inArrivo) return;
    setState(() => _salvo = true);
    final messaggero = ScaffoldMessenger.of(context), router = GoRouter.of(context);
    _salvato = s;
    if (await _scatto.salva()) {
      avvisa(messaggero, 'Foto al sicuro. Tra poco la trovi in «Ti aspettano».');
      router.go('/');
    } else if (mounted) {
      setState(() {
        _salvo = false;
        _salvato = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final adesso = ref.watch(scattoProvider), s = _salvato ?? adesso;
    final avvio = ref.watch(avvioProvider).value;
    final quanti = s.pezzi.length, reso = s.originale != null;
    final (frase, daGuardare) = _comeVa(s.pezzi);
    return Cornice(
      titolo: reso ? 'Scontrino del reso' : 'Scontrino',
      onSalva: _vaBene,
      messaggio: s.errore ?? (s.inArrivo ? 'Preparo la foto…' : frase),
      allarme: s.errore != null || daGuardare && !s.inArrivo,
      azioni: quanti == 0 ? null : Pulsante('Va bene', alto: 56, onTap: _salvo || s.inArrivo ? null : _vaBene),
      corpo: quanti == 0
          ? _Inizio(
              inArrivo: s.inArrivo,
              errore: s.errore,
              reso: reso,
              onPrendi: (fotocamera) => _scatto.prendi(fotocamera: fotocamera),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InGrande(s.pezzi[s.scelto].file, quale: s.scelto + 1, quanti: quanti),
                _sottoLaFoto(s),
                if (quanti > 1) ...[_Pezzi(s, onScelto: _scatto.guarda), const SizedBox(height: 8)],
                DuePulsanti(
                  Pulsante('Rifai', primario: false, onTap: _salvo ? null : () => _rifai(s)),
                  quanti < pezziMassimi
                      ? Pulsante('Aggiungi un pezzo', primario: false, onTap: _salvo ? null : () => _aggiungi(s))
                      : Pulsante('Togli questo', primario: false, onTap: _salvo ? null : () => _scatto.togli(s.scelto)),
                ),
                // Di un reso è quello dello scontrino originale
                if (avvio != null && !reso) ...[
                  const Titoletto('Progetto', sopra: 14),
                  SceltaProgetto(scelto: s.progetto, onScelto: _scatto.scegliProgetto),
                ],
              ],
            ),
    );
  }

  /// Quello che si può fare al pezzo che si guarda. Un PDF non si taglia.
  Widget _sottoLaFoto(Scatto s) {
    final quanti = s.pezzi.length, siTaglia = s.pezzi[s.scelto].file.taglio != null;
    final siToglie = quanti > 1 && quanti < pezziMassimi;
    // Con più pezzi lo stesso posto c'è sempre: guardandone un altro la fila qui sotto non si sposta
    if (!siTaglia && !siToglie) return SizedBox(height: quanti > 1 ? 44 : 8);
    return Wrap(
      alignment: siTaglia ? WrapAlignment.spaceBetween : WrapAlignment.end,
      children: [
        if (siTaglia)
          Collegamento('Sistema il taglio', onTap: _salvo || s.inArrivo ? null : () => context.push('/scatta/taglio')),
        if (siToglie) Collegamento('Togli il pezzo ${s.scelto + 1}', onTap: () => _scatto.togli(s.scelto)),
      ],
    );
  }

  /// Dalla stessa parte da cui era arrivato: la fotocamera, o la scelta dei file.
  void _rifai(Scatto s) => _scatto.prendi(fotocamera: s.pezzi[s.scelto].fotocamera, alPosto: s.scelto);
  void _aggiungi(Scatto s) => _scatto.prendi(fotocamera: s.pezzi.last.fotocamera);
}

/// La frase sotto la foto, e se dice di guardare un taglio. È un avviso: si può andare avanti lo stesso.
(String, bool) _comeVa(List<Pezzo> pezzi) {
  if (pezzi.length > 1) {
    final quali = [
      for (final (i, p) in pezzi.indexed)
        if (_daGuardare(p.file.taglio, primo: i == 0, ultimo: i == pezzi.length - 1)) '${i + 1}',
    ];
    final controlla = switch (quali) {
      [] => '',
      [final uno] => '. Controlla il taglio del pezzo $uno',
      [...final primi, final ultimo] => '. Controlla il taglio dei pezzi ${primi.join(', ')} e $ultimo',
    };
    return ("${pezzi.length} pezzi, dall'alto in basso$controlla", quali.isNotEmpty);
  }
  return switch (pezzi.firstOrNull?.file.taglio?.esito) {
    EsitoTaglio.forse => ('Il taglio può essere sbagliato: controlla che ci sia tutto', true),
    EsitoTaglio.alBordo => ('Lo scontrino arriva al bordo della foto: può mancarne un pezzo', true),
    EsitoTaglio.intera => ('Non trovo i bordi dello scontrino: la foto resta intera', true),
    EsitoTaglio.bene || EsitoTaglio.aMano || null => ('Si legge tutto? Se è lungo, aggiungi un pezzo', false),
  };
}

/// Se il taglio di uno di tanti pezzi va guardato. Che arrivi al bordo della foto dalla parte dove lo scontrino continua in un
/// altro è normale; da un'altra parte no, lì può mancare qualcosa.
bool _daGuardare(Taglio? taglio, {required bool primo, required bool ultimo}) {
  if (taglio == null) return false;
  final [a, b, c, d] = taglio.angoli.punti;
  return switch (taglio.esito) {
    EsitoTaglio.bene || EsitoTaglio.aMano => false,
    EsitoTaglio.forse || EsitoTaglio.intera => true,
    EsitoTaglio.alBordo =>
      primo && max(a.dy, b.dy) < .01 ||
          ultimo && min(c.dy, d.dy) > .99 ||
          max(a.dx, d.dx) < .01 ||
          min(b.dx, c.dx) > .99,
  };
}

/// Senza ancora una foto: come farla bene, e le due strade.
class _Inizio extends StatelessWidget {
  const _Inizio({required this.inArrivo, required this.errore, required this.reso, required this.onPrendi});

  final bool inArrivo;
  final String? errore;

  /// Vero se è lo scontrino di un reso: la ricevuta della carta non c'entra.
  final bool reso;
  final void Function(bool fotocamera) onPrendi;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          errore ??
              (inArrivo
                  ? 'Preparo la foto…'
                  : "Inquadralo tutto, dritto e con una buona luce. Se è lungo fotografalo a pezzi, dall'alto in basso: "
                        'fino a quattro.'
                        '${reso ? '' : ' Se hai pagato con la carta, come ultimo pezzo fotografa la ricevuta della carta: '
                                  'per un reso certi negozi vogliono anche quella.'}'),
          style: Stile.testo(14, colore: errore == null ? Sistem.medio : Sistem.forte),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: Tessera(Icone.foto, 'Scatta', primaria: true, onTap: () => onPrendi(true))),
          const SizedBox(width: 8),
          Expanded(child: Tessera(Icone.documento, 'Scegli un file', onTap: () => onPrendi(false))),
        ],
      ),
    ],
  );
}

/// Il pezzo che si sta guardando, intero e grande quanto si può: qui si vede se si legge.
class _InGrande extends StatelessWidget {
  const _InGrande(this.file, {required this.quale, required this.quanti});

  final FileScelto file;
  final int quale, quanti;

  @override
  Widget build(BuildContext context) {
    final alto = max(200.0, MediaQuery.sizeOf(context).height * .46);
    return Semantics(
      image: true,
      label: quanti == 1 ? 'La foto dello scontrino' : 'Il pezzo $quale di $quanti',
      child: Container(
        height: alto,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Sistem.riquadro, borderRadius: BorderRadius.circular(Sistem.raggio)),
        child: file.tipo == 'application/pdf'
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icona(Icone.documento, lato: 40, colore: Sistem.forte),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        file.nome,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Stile.testo(14),
                      ),
                    ),
                  ],
                ),
              )
            : LayoutBuilder(
                builder: (context, c) => Image.memory(
                  file.byte,
                  fit: BoxFit.contain,
                  cacheHeight: (alto * MediaQuery.devicePixelRatioOf(context)).round(),
                  // Rifacendola resta quella di prima finché non c'è la nuova
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
      ),
    );
  }
}

/// I pezzi in fila, dal primo: toccandone uno lo si guarda in grande.
class _Pezzi extends StatelessWidget {
  const _Pezzi(this.scatto, {required this.onScelto});

  final Scatto scatto;
  final ValueChanged<int> onScelto;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, p) in scatto.pezzi.indexed)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Premibile(
            onTap: () => onScelto(i),
            etichetta: 'Pezzo ${i + 1}',
            selezionato: i == scatto.scelto,
            bordo: i == scatto.scelto ? Sistem.forte : Colors.transparent,
            raggio: 8,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Miniatura(
                byte: p.file.byte,
                pdf: p.file.tipo == 'application/pdf',
                largo: 48,
                alto: 64,
                raggio: 5,
              ),
            ),
          ),
        ),
    ],
  );
}
