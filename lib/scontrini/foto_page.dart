import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/condividi.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/cornice.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// La foto dello scontrino, a tutto schermo.
class FotoPage extends ConsumerWidget {
  const FotoPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scontrino = ref.watch(scontrinoProvider(id)), foto = scontrino.daMostrare?.foto;
    final inPiedi = MediaQuery.orientationOf(context) == Orientation.portrait;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => esci(context)},
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: foto == null || foto.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: scontrino.hasError
                                ? Messaggio(
                                    titolo: 'La foto non arriva',
                                    testo: fraseErrore(scontrino.error),
                                    azione: 'Riprova',
                                    onAzione: () => ref.invalidate(scontrinoProvider(id)),
                                  )
                                : Text(
                                    foto == null
                                        ? 'Prendo la foto…'
                                        : 'Questo scontrino è stato scritto a mano, senza foto.',
                                    textAlign: TextAlign.center,
                                    style: Stile.testo(14, colore: Sistem.medio),
                                  ),
                          ),
                        )
                      // Alla cassa lo scontrino va fatto vedere tutto: la crocetta gli sta accanto, e non sopra
                      : VistaFoto(
                          foto,
                          margine: inPiedi
                              ? const EdgeInsets.fromLTRB(12, 68, 12, 12)
                              : const EdgeInsets.symmetric(horizontal: 68, vertical: 12),
                        ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Sistem.fondo.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: PulsanteIcona(Icone.chiudi, etichetta: 'Chiudi', lato: 22, onTap: () => esci(context)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// I pezzi di uno scontrino da guardare da vicino: si ingrandiscono con due dita, con la rotella o toccando due volte, e
/// se sono più d'uno si sfogliano.
class VistaFoto extends ConsumerStatefulWidget {
  const VistaFoto(this.foto, {super.key, this.larga = false, this.nome = 'scontrino', this.margine = EdgeInsets.zero});

  final List<FotoScontrino> foto;

  /// Come si chiama un PDF quando lo si apre fuori da qui.
  final String nome;

  /// Larga quanto il posto che ha, e si scorre: serve mentre si ricopiano i dati. Se no si vede intera.
  final bool larga;

  /// Il vuoto che le resta intorno quando si vede intera. Da ingrandita prende tutto lo spazio.
  final EdgeInsets margine;

  @override
  ConsumerState<VistaFoto> createState() => _VistaFotoState();
}

class _VistaFotoState extends ConsumerState<VistaFoto> {
  final _pagine = PageController();
  int _quale = 0;
  bool _ingrandita = false;

  @override
  void dispose() {
    _pagine.dispose();
    super.dispose();
  }

  void _vai(int quale) => _pagine.animateToPage(
    quale,
    duration: durata(context, Sistem.normale) + const Duration(milliseconds: 1),
    curve: Sistem.curva,
  );

  @override
  Widget build(BuildContext context) {
    final quante = widget.foto.length;
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pagine,
            // Da ingrandita il dito sposta la foto, non la pagina
            physics: _ingrandita ? const NeverScrollableScrollPhysics() : null,
            itemCount: quante,
            onPageChanged: (i) => setState(() {
              _quale = i;
              _ingrandita = false;
            }),
            itemBuilder: (context, i) => _Pezzo(
              widget.foto[i],
              nome: quante > 1
                  ? 'Pezzo ${i + 1} di $quante'
                  : (widget.nome == 'scontrino' ? 'La foto dello scontrino' : widget.nome),
              file: widget.nome,
              larga: widget.larga,
              margine: widget.margine,
              onIngrandita: (si) => setState(() => _ingrandita = si),
            ),
          ),
        ),
        if (quante > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PulsanteIcona(
                Icone.indietro,
                etichetta: 'Pezzo prima',
                onTap: _quale == 0 ? null : () => _vai(_quale - 1),
              ),
              Text('${_quale + 1} di $quante', style: Stile.numeri(13, colore: Sistem.medio)),
              PulsanteIcona(
                Icone.avanti,
                etichetta: 'Pezzo dopo',
                onTap: _quale == quante - 1 ? null : () => _vai(_quale + 1),
              ),
            ],
          ),
      ],
    );
  }
}

class _Pezzo extends ConsumerStatefulWidget {
  const _Pezzo(
    this.foto, {
    required this.nome,
    required this.file,
    required this.larga,
    required this.margine,
    required this.onIngrandita,
  });

  final FotoScontrino foto;
  final String nome, file;
  final bool larga;
  final EdgeInsets margine;
  final ValueChanged<bool> onIngrandita;

  @override
  ConsumerState<_Pezzo> createState() => _PezzoState();
}

class _PezzoState extends ConsumerState<_Pezzo> {
  static const _massimo = 6.0, _dueTocchi = 2.5;

  final _vista = TransformationController();
  Offset _dove = Offset.zero;
  bool _ingrandita = false;
  String? _errore;

  @override
  void dispose() {
    _vista.dispose();
    super.dispose();
  }

  void _guarda() {
    final si = _vista.value.getMaxScaleOnAxis() > 1.01;
    if (si == _ingrandita) return;
    _ingrandita = si;
    widget.onIngrandita(si);
  }

  /// Due tocchi ingrandiscono il punto toccato, altri due tornano indietro.
  void _gira() {
    final qui = _vista.toScene(_dove);
    _vista.value = _ingrandita
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(_dove.dx - qui.dx * _dueTocchi, _dove.dy - qui.dy * _dueTocchi, 0, 1)
            ..scaleByDouble(_dueTocchi, _dueTocchi, 1, 1));
    _guarda();
  }

  Future<void> _apri(Uint8List byte) async {
    try {
      // Prima di ogni attesa: siamo ancora dentro il tocco
      await ref.read(condividiProvider)(byte, '${widget.file}.pdf', 'application/pdf');
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = ref.watch(fileProvider(widget.foto.id)), byte = file.value;
    if (byte == null || widget.foto.pdf) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: file.hasError
              ? Messaggio(
                  titolo: 'La foto non arriva',
                  testo: fraseErrore(file.error),
                  azione: 'Riprova',
                  onAzione: () => ref.invalidate(fileProvider(widget.foto.id)),
                )
              : byte == null
              ? Text('Prendo la foto…', style: Stile.testo(14, colore: Sistem.medio))
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Column(
                    children: [
                      const Icona(Icone.documento, lato: 40, colore: Sistem.forte),
                      const SizedBox(height: 12),
                      Text(
                        _errore ?? 'È un PDF: si apre fuori da qui.',
                        textAlign: TextAlign.center,
                        style: Stile.testo(14, colore: _errore == null ? Sistem.medio : Sistem.forte),
                      ),
                      const SizedBox(height: 16),
                      Pulsante('Apri il PDF', primario: false, onTap: () => _apri(byte)),
                    ],
                  ),
                ),
        ),
      );
    }
    Widget rovinata(BuildContext context, Object _, StackTrace? _) => Center(
      child: Text('Questa foto non si apre.', style: Stile.testo(14, colore: Sistem.medio)),
    );
    return Semantics(
      image: true,
      label: widget.nome,
      child: GestureDetector(
        onDoubleTapDown: (d) => _dove = d.localPosition,
        onDoubleTap: _gira,
        child: LayoutBuilder(
          builder: (context, c) => InteractiveViewer(
            transformationController: _vista,
            maxScale: _massimo,
            minScale: 1,
            constrained: !widget.larga,
            onInteractionUpdate: (_) => _guarda(),
            onInteractionEnd: (_) => _guarda(),
            child: widget.larga
                ? SizedBox(
                    width: c.maxWidth,
                    child: Image.memory(byte, fit: BoxFit.fitWidth, excludeFromSemantics: true, errorBuilder: rovinata),
                  )
                : SizedBox.expand(
                    child: Padding(
                      padding: widget.margine,
                      child: Image.memory(
                        byte,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: rovinata,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
