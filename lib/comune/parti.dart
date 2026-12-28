// I pezzi che tornano in tutte le pagine: quello che si tocca, i pulsanti, le schede, i fogli, i messaggi.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icone.dart';
import 'rete.dart';
import 'tema.dart';

/// Tutta la larghezza sul telefono, una colonna al centro sul computer.
class Colonna extends StatelessWidget {
  const Colonna({super.key, required this.child});

  static const larghezza = 480.0;

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: larghezza),
      child: child,
    ),
  );
}

/// Una scritta che non va mai a capo: se non ci sta si rimpicciolisce. Un importo spezzato su due righe si legge male.
class SuUnaRiga extends StatelessWidget {
  const SuUnaRiga(this.scritta, {super.key, required this.stile});

  final String scritta;
  final TextStyle stile;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(scritta, style: stile, softWrap: false),
  );
}

/// In cima alle pagine del mese: il nome grande, una riga piccola sotto, i pulsanti a destra.
class Testata extends StatelessWidget {
  const Testata({super.key, required this.titolo, required this.sotto, required this.azioni, this.spazio = 14});

  final String titolo, sotto;
  final List<Widget> azioni;

  /// Quello che la stacca dal resto della pagina.
  final double spazio;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 16, 16, spazio),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SuUnaRiga(titolo, stile: Stile.titolo(28)),
                Text(
                  sotto.toUpperCase(),
                  // chi ascolta non deve sentirsela dire lettera per lettera
                  semanticsLabel: sotto,
                  style: Stile.numeri(12, colore: Sistem.tenue).copyWith(letterSpacing: .06 * 12),
                ),
              ],
            ),
          ),
        ),
        ...azioni,
      ],
    ),
  );
}

/// Una superficie che si tocca: cambia fondo sotto il puntatore e alla pressione, e mostra il contorno a chi ci
/// arriva da tastiera. Invio e Spazio valgono un tocco.
class Premibile extends StatefulWidget {
  const Premibile({
    super.key,
    required this.onTap,
    required this.child,
    this.fondo = Colors.transparent,
    this.fondoSopra,
    this.fondoPremuto,
    this.raggio = Sistem.raggio,
    this.bordo,
    this.anelloDentro = false,
    this.margine = EdgeInsets.zero,
    this.etichetta,
    this.selezionato,
  });

  /// Null: spento.
  final VoidCallback? onTap;
  final Widget child;

  /// Il fondo da fermo. Gli altri due, se mancano, sono lo stesso con un velo.
  final Color fondo;
  final Color? fondoSopra, fondoPremuto;
  final double raggio;
  final Color? bordo;

  /// Per le righe dentro una scheda, che taglierebbe un contorno disegnato fuori.
  final bool anelloDentro;

  /// Lo spazio vuoto intorno, che si tocca lo stesso: una pillola bassa resta facile da prendere.
  final EdgeInsets margine;

  /// Quello che si sente al posto del contenuto: serve a chi mostra solo un'icona.
  final String? etichetta;
  final bool? selezionato;

  @override
  State<Premibile> createState() => _PremibileState();
}

class _PremibileState extends State<Premibile> {
  static const _tasti = {
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  bool _sopra = false, _giu = false, _fuoco = false;
  Timer? _rilascio;

  void _premi(TapDownDetails _) {
    _rilascio?.cancel();
    setState(() => _giu = true);
  }

  /// Un tocco veloce dura meno di un fotogramma: il fondo premuto resta quel tanto che serve a vederlo.
  void _lascia() => _rilascio = Timer(Sistem.rapida, () => setState(() => _giu = false));

  @override
  void dispose() {
    _rilascio?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final acceso = widget.onTap != null;
    final fondo = !acceso
        ? widget.fondo
        : _giu
        ? widget.fondoPremuto ?? Color.alphaBlend(Sistem.premuto, widget.fondo)
        : _sopra
        ? widget.fondoSopra ?? Color.alphaBlend(Sistem.sopra, widget.fondo)
        : widget.fondo;
    final angoli = BorderRadius.circular(widget.raggio);
    return Semantics(
      container: true,
      button: true,
      enabled: acceso,
      selected: widget.selezionato,
      label: widget.etichetta,
      child: FocusableActionDetector(
        enabled: acceso,
        mouseCursor: acceso ? SystemMouseCursors.click : MouseCursor.defer,
        shortcuts: _tasti,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        onShowHoverHighlight: (v) => setState(() => _sopra = v),
        onShowFocusHighlight: (v) => setState(() => _fuoco = v),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: acceso ? _premi : null,
          onTapUp: acceso ? (_) => _lascia() : null,
          onTapCancel: acceso ? _lascia : null,
          child: Padding(
            padding: widget.margine,
            child: AnimatedContainer(
              duration: durata(context, Sistem.rapida),
              curve: Sistem.curva,
              decoration: BoxDecoration(
                color: fondo,
                borderRadius: angoli,
                border: widget.bordo == null ? null : Border.all(color: widget.bordo!),
              ),
              foregroundDecoration: _fuoco
                  ? BoxDecoration(
                      borderRadius: angoli,
                      border: Border.all(
                        color: Sistem.anello,
                        width: 2,
                        // fuori dal bordo, a due punti di distanza
                        strokeAlign: widget.anelloDentro ? BorderSide.strokeAlignInside : 3,
                      ),
                    )
                  : null,
              child: widget.etichetta == null ? widget.child : ExcludeSemantics(child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un pulsante fatto della sola icona, sempre abbastanza grande per un dito. Il nome compare tenendoci sopra il
/// puntatore, o il dito.
class PulsanteIcona extends StatelessWidget {
  const PulsanteIcona(this.icona, {super.key, required this.etichetta, required this.onTap, this.lato = 20});

  final Icone icona;
  final String etichetta;
  final VoidCallback? onTap;
  final double lato;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? .35 : 1,
    child: Tooltip(
      message: etichetta,
      child: Premibile(
        onTap: onTap,
        etichetta: etichetta,
        raggio: 6,
        child: SizedBox.square(
          dimension: 48,
          child: Center(child: Icona(icona, lato: lato)),
        ),
      ),
    ),
  );
}

/// Il pulsante grande. [primario] è l'azione della pagina, chiaro; l'altro ha solo il bordo.
class Pulsante extends StatelessWidget {
  const Pulsante(
    this.scritta, {
    super.key,
    required this.onTap,
    this.primario = true,
    this.alto = 48,
    this.icona,
    this.stretto = false,
  });

  final String scritta;
  final VoidCallback? onTap;
  final bool primario;
  final double alto;

  /// Davanti alla scritta, se serve.
  final Icone? icona;

  /// Per due pulsanti accanto dentro un riquadro: la scritta è appena più piccola e arriva più vicino ai bordi.
  final bool stretto;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? .45 : 1,
    child: Premibile(
      onTap: onTap,
      fondo: primario ? Sistem.azione : Colors.transparent,
      fondoSopra: primario ? Sistem.azioneSopra : null,
      fondoPremuto: primario ? Sistem.azionePremuta : null,
      bordo: primario ? null : Sistem.bordoForte,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: alto, minWidth: double.infinity),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: stretto ? 8 : 16, vertical: 8),
          child: Center(
            heightFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icona != null) ...[
                  Icona(icona!, colore: primario ? Sistem.suAzione : Sistem.forte),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    scritta,
                    textAlign: TextAlign.center,
                    style: Stile.testo(
                      stretto ? 15 : 16,
                      colore: primario ? Sistem.suAzione : Sistem.forte,
                      peso: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Una scritta piccola e sottolineata, che si tocca: «Aggiungi».
class Sottolineata extends StatelessWidget {
  const Sottolineata(this.scritta, {super.key});

  final String scritta;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Sistem.bordoForte)),
    ),
    child: Text(scritta, style: Stile.testo(13, colore: Sistem.forte)),
  );
}

/// Una scritta grande che va a capo tra una parola e l'altra, mai a metà di una: se la più lunga non ci sta, si stringono tutte.
class ParoleIntere extends StatelessWidget {
  const ParoleIntere(this.scritta, {super.key, required this.stile, this.righe});

  final String scritta;
  final TextStyle stile;

  /// Quante righe al massimo; null se quante ne servono.
  final int? righe;

  @override
  Widget build(BuildContext context) {
    final scala = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        var larga = 0.0;
        for (final parola in scritta.split(' ')) {
          final p = TextPainter(
            text: TextSpan(text: parola, style: stile),
            textDirection: TextDirection.ltr,
            textScaler: scala,
          )..layout();
          larga = max(larga, p.width);
          p.dispose();
        }
        final parte = larga > c.maxWidth ? c.maxWidth / larga * .98 : 1.0;
        return Text(
          scritta,
          style: stile.copyWith(fontSize: stile.fontSize! * parte, letterSpacing: (stile.letterSpacing ?? 0) * parte),
          maxLines: righe,
          overflow: righe == null ? null : TextOverflow.ellipsis,
        );
      },
    );
  }
}

/// Il nome di una parte della pagina, con un'azione a destra se serve: «Spese» e «Aggiungi». [sotto]: una riga che la spiega.
class Titoletto extends StatelessWidget {
  const Titoletto(this.scritta, {super.key, this.sotto, this.azione, this.onAzione, this.sopra = 20});

  final String scritta;
  final String? sotto;
  final String? azione;
  final VoidCallback? onAzione;

  /// Lo spazio che lo stacca da quello che viene prima.
  final double sopra;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: 26 + sopra),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(4, sopra, 4, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(scritta, style: Stile.titolo(16))),
                if (sotto != null) Text(sotto!, style: Stile.testo(13, colore: Sistem.tenue)),
              ],
            ),
          ),
        ),
        if (azione != null)
          Premibile(
            onTap: onAzione,
            raggio: 6,
            child: Container(
              // La scritta è piccola, il posto da toccare no
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6.5),
              child: Sottolineata(azione!),
            ),
          ),
      ],
    ),
  );
}

/// Poche viste della stessa pagina, una accanto all'altra. Quella che si guarda ha il fondo.
class Linguette<T> extends StatelessWidget {
  const Linguette(this.voci, {super.key, required this.scelta, required this.onScelta});

  /// Ognuna con il suo nome, nell'ordine in cui si vedono.
  final Map<T, String> voci;
  final T scelta;
  final ValueChanged<T> onScelta;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 2,
    children: [
      for (final MapEntry(key: voce, value: nome) in voci.entries)
        Premibile(
          onTap: () => onScelta(voce),
          selezionato: voce == scelta,
          fondo: voce == scelta ? Sistem.riquadro : Colors.transparent,
          raggio: 4,
          margine: const EdgeInsets.symmetric(vertical: 4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
            child: Text(
              nome,
              style: Stile.testo(14, colore: voce == scelta ? Sistem.forte : Sistem.tenue, peso: FontWeight.w500),
            ),
          ),
        ),
    ],
  );
}

/// Una scelta tra poche, tutte in vista. Quella presa è chiara.
class Pillola extends StatelessWidget {
  const Pillola(this.scritta, {super.key, required this.scelta, required this.onTap, this.fondo = Sistem.riquadro});

  final String scritta;
  final bool scelta;
  final VoidCallback? onTap;

  /// Quando non è scelta. Su un foglio, che ha già questo colore, ne serve un altro.
  final Color fondo;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    selezionato: scelta,
    fondo: scelta ? Sistem.azione : fondo,
    fondoSopra: scelta ? Sistem.azioneSopra : null,
    fondoPremuto: scelta ? Sistem.azionePremuta : null,
    raggio: 999,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(scritta, style: Stile.testo(14, colore: scelta ? Sistem.suAzione : Sistem.testo)),
        ),
      ),
    ),
  );
}

/// Il nome a sinistra e il valore a destra: toccandola si cambia.
class RigaValore extends StatelessWidget {
  const RigaValore(this.nome, this.valore, {super.key, required this.onTap, this.icona = Icone.scegli});

  final String nome, valore;
  final VoidCallback? onTap;
  final Icone icona;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    raggio: 0,
    anelloDentro: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            Text(nome, style: Stile.testo(14, colore: Sistem.tenue)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                valore,
                textAlign: TextAlign.end,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Stile.testo(14),
              ),
            ),
            const SizedBox(width: 12),
            Icona(icona, lato: 16),
          ],
        ),
      ),
    ),
  );
}

/// Acceso o spento. È solo il disegno: si tocca tutta la riga che lo contiene, che dice anche di che cosa si parla.
class Interruttore extends StatelessWidget {
  const Interruttore({super.key, required this.acceso});

  final bool acceso;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: durata(context, Sistem.normale),
    curve: Sistem.curva,
    width: 38,
    height: 22,
    padding: const EdgeInsets.all(3),
    alignment: acceso ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(color: acceso ? Sistem.azione : Sistem.n700, borderRadius: BorderRadius.circular(999)),
    child: const SizedBox.square(
      dimension: 16,
      child: DecoratedBox(
        decoration: BoxDecoration(color: Sistem.riquadro, shape: BoxShape.circle),
      ),
    ),
  );
}

/// Una scheda bordata, con un filo tra una riga e l'altra.
class Scheda extends StatelessWidget {
  const Scheda({super.key, required this.righe});

  final List<Widget> righe;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Sistem.scheda,
      borderRadius: BorderRadius.circular(Sistem.raggio),
      border: Border.all(color: Sistem.bordo),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, riga) in righe.indexed) ...[if (i > 0) const Filo(), riga],
      ],
    ),
  );
}

class Filo extends StatelessWidget {
  const Filo({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(height: 1, child: ColoredBox(color: Sistem.bordo));
}

/// Il nome sopra e la spiegazione sotto, più piccola.
class DueRighe extends StatelessWidget {
  const DueRighe(this.sopra, this.sotto, {super.key, this.colore = Sistem.tenue});

  final String sopra, sotto;
  final Color colore;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(sopra, style: Stile.nome(14), maxLines: 2, overflow: TextOverflow.ellipsis),
      Text(sotto, style: Stile.testo(13, colore: colore)),
    ],
  );
}

/// Una pagina, o una parte, che ha solo una cosa da dire: un guasto, un vuoto, quello che arriverà.
class Messaggio extends StatelessWidget {
  const Messaggio({super.key, required this.titolo, required this.testo, this.azione, this.onAzione});

  final String titolo, testo;
  final String? azione;
  final VoidCallback? onAzione;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(titolo, style: Stile.nome(16)),
        const SizedBox(height: 4),
        Text(testo, style: Stile.testo(14, colore: Sistem.medio)),
        if (azione != null) ...[const SizedBox(height: 16), Pulsante(azione!, onTap: onAzione, primario: false)],
      ],
    ),
  );
}

/// La frase di un errore: quella del server o della rete, se c'è.
String fraseErrore(Object? errore) => errore is ErroreRete ? errore.messaggio : 'Qualcosa non ha funzionato. Riprova.';

/// Compare solo se dura: una spesa che parte subito non deve far lampeggiare niente.
class DopoUnAttimo extends StatelessWidget {
  const DopoUnAttimo({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: durata(context, const Duration(milliseconds: 1500)),
    curve: const Interval(.85, 1),
    builder: (context, v, child) => Opacity(opacity: v, child: child),
    child: child,
  );
}

/// Quando il contenuto cambia misura, il resto della pagina gli fa posto piano: non salta. Chi ha chiesto meno movimento lo
/// vede subito dove deve stare: AnimatedSize con una durata zero si romperebbe.
class FaPosto extends StatelessWidget {
  const FaPosto({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(duration: Sistem.normale, curve: Sistem.curva, alignment: Alignment.topCenter, child: child);
}

/// Un foglio che sale dal basso, con il titolo e la crocetta. Sta sopra la barra, e sopra la tastiera quando c'è.
/// [chiede]: il contenuto ha un [PopScope] che può non voler chiudere. Allora non lo si chiude trascinandolo, che non
/// passerebbe da lì.
Future<T?> apriFoglio<T>(
  BuildContext context, {
  required String titolo,
  required WidgetBuilder contenuto,
  EdgeInsets margini = const EdgeInsets.fromLTRB(20, 4, 20, 20),
  bool chiede = false,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  enableDrag: !chiede,
  useSafeArea: true,
  backgroundColor: Sistem.riquadro,
  barrierColor: Colors.black54,
  constraints: const BoxConstraints(maxWidth: Colonna.larghezza),
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Sistem.raggioFoglio))),
  clipBehavior: Clip.antiAlias,
  sheetAnimationStyle: AnimationStyle(
    duration: durata(context, Sistem.normale),
    reverseDuration: durata(context, Sistem.normale),
    curve: Sistem.curva,
  ),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(titolo, style: Stile.titolo(18))),
              ),
              PulsanteIcona(
                Icone.chiudi,
                etichetta: 'Chiudi',
                onTap: () => chiede ? Navigator.maybePop(context) : Navigator.pop(context),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(padding: margini, child: contenuto(context)),
        ),
      ],
    ),
  ),
);

/// Chiede prima di fare qualcosa che non torna indietro. Vero solo se si è scelto [si].
Future<bool> chiedi(
  BuildContext context, {
  required String domanda,
  required String spiegazione,
  required String si,
  required String no,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => Dialog(
        backgroundColor: Sistem.riquadro,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sistem.raggioFoglio)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(domanda, style: Stile.titolo(18)),
                const SizedBox(height: 8),
                Text(spiegazione, style: Stile.testo(14, colore: Sistem.medio)),
                const SizedBox(height: 20),
                // In evidenza c'è la scelta che non perde niente: un tocco distratto non deve cancellare
                Pulsante(no, onTap: () => Navigator.pop(context, false)),
                const SizedBox(height: 8),
                Pulsante(si, primario: false, onTap: () => Navigator.pop(context, true)),
              ],
            ),
          ),
        ),
      ),
    ) ??
    false;

/// Il quadratino con la spunta.
class Casella extends StatelessWidget {
  const Casella({super.key, required this.piena, this.spenta = false});

  final bool piena, spenta;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: spenta ? .35 : 1,
    child: AnimatedContainer(
      duration: durata(context, Sistem.rapida),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: piena ? Sistem.azione : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Sistem.tenue, width: 1.5),
      ),
      child: piena ? const Center(child: Icona(Icone.fatto, lato: 16, colore: Sistem.suAzione)) : null,
    ),
  );
}

/// Una frase in basso che se ne va da sola. [messaggero] si prende prima di cambiare pagina.
void avvisa(ScaffoldMessengerState messaggero, String frase, {String? azione, VoidCallback? onAzione}) {
  final largo = MediaQuery.sizeOf(messaggero.context).width;
  messaggero
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        width: min(largo, Colonna.larghezza) - 32,
        content: Text(frase),
        // altrimenti, con un'azione, resterebbe finché non la si tocca
        persist: false,
        action: azione == null ? null : SnackBarAction(label: azione, onPressed: onAzione!),
      ),
    );
}

/// Toglie la frase in basso rimasta dalla pagina di prima. Da chiamare nell'initState di una pagina che in fondo ha il suo
/// pulsante: se no per qualche secondo lo coprirebbe.
void senzaFrasi(BuildContext context) => WidgetsBinding.instance.addPostFrameCallback((_) {
  if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
});
