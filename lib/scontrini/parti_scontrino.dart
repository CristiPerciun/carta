// I pezzi che tornano nelle pagine di uno scontrino: la pagina con la freccia, le sue foto, i progetti tra cui scegliere.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../progetti/progetto.dart';
import '../spese/avvio.dart';
import '../spese/cornice.dart';
import 'conti.dart';

/// Il titolo con la freccia per tornare, il contenuto che scorre, e in fondo quello che si può fare.
class Pagina extends StatelessWidget {
  const Pagina({
    super.key,
    required this.titolo,
    this.azioni = const [],
    required this.corpo,
    this.fisso,
    this.piede,
    this.sottoIlTitolo = 8,
    this.altrimenti = '/',
  });

  final String titolo;
  final List<Widget> azioni;
  final Widget corpo;

  /// Quello che resta in vista mentre il corpo scorre, anche con la tastiera aperta: la foto da cui si copia.
  final Widget? fisso;
  final Widget? piede;
  final double sottoIlTitolo;

  /// Dove porta «Indietro» se la pagina è la prima che si è aperta, per esempio da un avviso.
  final String altrimenti;

  @override
  Widget build(BuildContext context) {
    // Sopra la tastiera il posto è poco: la foto e la riga in cui si scrive contano più dei pulsanti
    final soloScrivere = fisso != null && MediaQuery.viewInsetsOf(context).bottom > 0;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => esci(context, altrimenti)},
      // Tiene il fuoco dentro la pagina: Esc vale anche quando non è scelto niente
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Colonna(
              child: LayoutBuilder(
                builder: (context, c) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(8, 12, 12, sottoIlTitolo),
                      child: Row(
                        children: [
                          PulsanteIcona(
                            Icone.indietro,
                            etichetta: 'Indietro',
                            lato: 22,
                            onTap: () => esci(context, altrimenti),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: ParoleIntere(titolo, stile: Stile.titolo(22), righe: 2),
                            ),
                          ),
                          ...azioni,
                        ],
                      ),
                    ),
                    if (fisso != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SizedBox(height: (c.maxHeight * .36).clamp(90, 320), child: fisso),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        primary: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: corpo,
                      ),
                    ),
                    if (piede != null && !soloScrivere)
                      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 22), child: piede),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La frase sopra i pulsanti in fondo: c'è solo quando ha qualcosa da dire.
class FraseInFondo extends StatelessWidget {
  const FraseInFondo(this.frase, {super.key, this.allarme = false});

  final String? frase;
  final bool allarme;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: FaPosto(
      child: frase == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                frase!,
                textAlign: TextAlign.center,
                style: Stile.testo(13, colore: allarme ? Sistem.forte : Sistem.tenue),
              ),
            ),
    ),
  );
}

/// Due pulsanti alla pari: accanto se le parole ci stanno, se no uno sopra l'altro.
class DuePulsanti extends StatelessWidget {
  const DuePulsanti(this.uno, this.due, {super.key, this.serve = 300});

  final Widget uno, due;

  /// Quanto posto vogliono accanto, con le scritte di misura normale.
  final double serve;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < MediaQuery.textScalerOf(context).scale(serve)
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [uno, const SizedBox(height: 8), due])
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: uno),
                const SizedBox(width: 8),
                Expanded(child: due),
              ],
            ),
          ),
  );
}

/// Un pezzo dello scontrino visto in piccolo, dall'alto: lì c'è il nome del negozio. Un PDF non si può mostrare.
class Miniatura extends StatelessWidget {
  const Miniatura({super.key, required this.byte, this.pdf = false, this.largo = 72, this.alto = 104, this.raggio = 6});

  /// Null: sta arrivando, o non è arrivata.
  final Uint8List? byte;
  final bool pdf;
  final double largo, alto, raggio;

  @override
  Widget build(BuildContext context) => Container(
    width: largo,
    height: alto,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: Sistem.n700, borderRadius: BorderRadius.circular(raggio)),
    child: byte == null || pdf
        ? Center(
            child: Icona(
              pdf ? Icone.documento : Icone.scontrino,
              lato: min(28, largo / 2),
              colore: pdf ? Sistem.forte : Sistem.n600,
            ),
          )
        : Image.memory(
            byte!,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            cacheWidth: (largo * MediaQuery.devicePixelRatioOf(context) * 1.5).round(),
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => Center(
              child: Icona(Icone.immagine, lato: min(28, largo / 2), colore: Sistem.n600),
            ),
          ),
  );
}

/// Una scritta sottolineata da sola, che si tocca facilmente.
class Collegamento extends StatelessWidget {
  const Collegamento(this.scritta, {super.key, required this.onTap});

  final String scritta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    raggio: 6,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Center(widthFactor: 1, heightFactor: 1, child: Sottolineata(scritta)),
    ),
  );
}

/// Una parola in una cornice tonda: il progetto, di casa. Se si tocca porta da qualche parte.
class Etichetta extends StatelessWidget {
  const Etichetta(this.scritta, {super.key, this.icona, this.onTap});

  final String scritta;
  final Icone? icona;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Bassa da vedere, alta abbastanza da toccare
    const margine = EdgeInsets.symmetric(vertical: 6);
    final dentro = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 30),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icona != null) ...[Icona(icona!, lato: 14), const SizedBox(width: 6)],
            Flexible(
              child: Text(scritta, style: Stile.testo(13), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
    return onTap == null
        ? Padding(
            padding: margine,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Sistem.bordoForte),
              ),
              child: Padding(padding: const EdgeInsets.all(1), child: dentro),
            ),
          )
        : Premibile(onTap: onTap, bordo: Sistem.bordoForte, raggio: 999, margine: margine, child: dentro);
  }
}

/// Una riga di una scheda: l'icona, che cos'è, e a destra il valore o la freccia. Senza [onTap] non si tocca.
class RigaIcona extends StatelessWidget {
  const RigaIcona(
    this.icona,
    this.scritta, {
    super.key,
    this.sotto,
    this.dopo,
    this.onTap,
    this.selezionato,
    this.etichetta,
  });

  final Icone icona;
  final String scritta;
  final String? sotto;
  final Widget? dopo;
  final VoidCallback? onTap;
  final bool? selezionato;
  final String? etichetta;

  @override
  Widget build(BuildContext context) {
    final riga = Container(
      constraints: const BoxConstraints(minHeight: 50),
      // Un pulsante ha già il suo spazio intorno: così la sua icona sta in colonna con le frecce delle altre righe
      padding: dopo is PulsanteIcona ? const EdgeInsets.only(left: 14) : const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(
        children: [
          Icona(icona, lato: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(scritta, style: Stile.testo(14)),
                if (sotto != null) Text(sotto!, style: Stile.testo(13, colore: Sistem.tenue)),
              ],
            ),
          ),
          if (dopo != null) ...[const SizedBox(width: 12), dopo!],
        ],
      ),
    );
    return onTap == null
        ? riga
        : Premibile(
            onTap: onTap,
            raggio: 0,
            anelloDentro: true,
            selezionato: selezionato,
            etichetta: etichetta,
            child: riga,
          );
  }
}

/// Quanti pezzi, uno in più o uno in meno alla volta. Le quantità sono in millesimi, e possono avere una parte: 2,5 metri.
class Passi extends StatelessWidget {
  const Passi({
    super.key,
    required this.quanti,
    this.minimo = 1000,
    required this.massimo,
    required this.che,
    required this.onCambiato,
  });

  final int quanti, minimo, massimo;

  /// Di che cosa, per chi ascolta.
  final String che;
  final ValueChanged<int> onCambiato;

  @override
  Widget build(BuildContext context) {
    Widget passo(Icone icona, String nome, int dopo) => Opacity(
      opacity: dopo < minimo || dopo > massimo ? .35 : 1,
      child: Premibile(
        onTap: dopo < minimo || dopo > massimo ? null : () => onCambiato(dopo),
        etichetta: '$nome, $che',
        bordo: Sistem.bordoForte,
        raggio: 8,
        child: SizedBox.square(dimension: 42, child: Center(child: Icona(icona, lato: 18))),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        passo(Icone.meno, 'Un pezzo in meno', quanti - 1000),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 36),
          child: Text(quantita(quanti), textAlign: TextAlign.center, style: Stile.numeri(14)),
        ),
        passo(Icone.piu, 'Un pezzo in più', quanti + 1000),
      ],
    );
  }
}

/// Una riga in cui si scrive: il nome a sinistra, quello che c'è scritto a destra. Si tocca dove si vuole.
class CampoRiga extends StatefulWidget {
  const CampoRiga(
    this.nome, {
    super.key,
    required this.valore,
    required this.onCambiato,
    this.vuoto = '—',
    this.stile,
    this.tastiera,
    this.maiuscole = TextCapitalization.none,
    this.righe = 1,
    this.lunghezza = 120,
    this.ultimo = false,
  });

  final String nome, valore;
  final ValueChanged<String> onCambiato;

  /// Quello che si vede finché non c'è scritto niente.
  final String vuoto;
  final TextStyle? stile;
  final TextInputType? tastiera;
  final TextCapitalization maiuscole;
  final int righe, lunghezza;

  /// Con «fine» si chiude la tastiera, invece di passare alla riga dopo.
  final bool ultimo;

  @override
  State<CampoRiga> createState() => _CampoRigaState();
}

class _CampoRigaState extends State<CampoRiga> {
  late final _testo = TextEditingController(text: widget.valore);
  final _fuoco = FocusNode();

  @override
  void initState() {
    super.initState();
    // Lasciata la riga si vede quello che si è capito: «84,3» diventa «84,30», e un'ora a metà non resta lì per finta
    _fuoco.addListener(() {
      if (!_fuoco.hasFocus && _testo.text != widget.valore) _testo.text = widget.valore;
    });
  }

  @override
  void didUpdateWidget(CampoRiga prima) {
    super.didUpdateWidget(prima);
    // Cambiato da un'altra parte: non si tocca quello che si sta scrivendo proprio adesso
    if (widget.valore != prima.valore && !_fuoco.hasFocus && widget.valore != _testo.text) _testo.text = widget.valore;
  }

  @override
  void dispose() {
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stile = widget.stile ?? Stile.testo(14, colore: Sistem.forte);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _fuoco.requestFocus,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Text(widget.nome, style: Stile.testo(14, colore: Sistem.tenue)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  label: widget.nome,
                  child: TextField(
                    controller: _testo,
                    focusNode: _fuoco,
                    textAlign: TextAlign.end,
                    style: stile,
                    minLines: 1,
                    maxLines: widget.righe,
                    keyboardType: widget.tastiera,
                    textCapitalization: widget.maiuscole,
                    textInputAction: widget.ultimo ? TextInputAction.done : TextInputAction.next,
                    // Un nome o un codice non sono errori di battitura
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: [LengthLimitingTextInputFormatter(widget.lunghezza)],
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                      hintText: widget.vuoto,
                      hintStyle: stile.copyWith(color: Sistem.n500, fontWeight: FontWeight.w400),
                    ),
                    onChanged: widget.onCambiato,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// I progetti tra cui scegliere, tutti in vista: prima quelli in corso. I finiti solo se è già uno di loro.
class SceltaProgetto extends ConsumerWidget {
  const SceltaProgetto({super.key, required this.scelto, required this.onScelto});

  /// L'id, o null per nessuno.
  final String? scelto;
  final ValueChanged<String?> onScelto;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final p in progettiDaScegliere(ref.watch(avvioProvider).value, scelto))
        Pillola(p.nome, scelta: p.id == scelto, onTap: () => onScelto(p.id)),
      Pillola('Nessuno', scelta: scelto == null, onTap: () => onScelto(null)),
    ],
  );
}

List<Progetto> progettiDaScegliere(Avvio? avvio, String? scelto) => [
  for (final stato in const [StatoProgetto.inCorso, StatoProgetto.daFare, StatoProgetto.finito])
    for (final p in avvio?.progetti ?? const <Progetto>[])
      if (p.stato == stato && (stato != StatoProgetto.finito || p.id == scelto)) p,
];
