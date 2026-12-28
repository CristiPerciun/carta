// I fogli con cui si corregge una riga della spesa: un testo, un giorno, una voce di un elenco.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../comune/euro.dart';
import '../comune/fuori.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';

/// In centesimi e senza segno. Null se si è chiuso il foglio.
Future<int?> chiediImporto(BuildContext context, int? attuale) => apriFoglio<int>(
  context,
  titolo: 'Importo',
  contenuto: (context) => _FoglioTesto<int>(
    iniziale: attuale == null ? '' : euro(attuale.abs()),
    leggi: (testo) => switch (centesimi(testo)) {
      null || 0 => null,
      // il server si ferma prima del milione di euro
      final c => c < 100000000 ? c : null,
    },
    aiuto: 'Scrivi un importo, per esempio 42,50',
    stile: Stile.numeri(26, alto: 1.25),
    tastiera: const TextInputType.numberWithOptions(decimal: true),
  ),
);

Future<String?> chiediDescrizione(BuildContext context, String attuale) => apriFoglio<String>(
  context,
  titolo: 'Dove o cosa',
  contenuto: (context) => _FoglioTesto<String>(
    iniziale: attuale,
    leggi: (testo) => testo.trim().isEmpty ? null : testo.trim(),
    aiuto: 'Scrivi il negozio o che cosa hai comprato',
    stile: Stile.testo(19, colore: Sistem.forte),
    maiuscole: TextCapitalization.sentences,
  ),
);

/// La nota di una spesa, anche vuota per toglierla. Null se si è chiuso il foglio.
Future<String?> chiediNota(BuildContext context, String attuale) => apriFoglio<String>(
  context,
  titolo: 'Nota',
  contenuto: (context) => _FoglioTesto<String>(
    iniziale: attuale,
    leggi: (testo) => testo.trim(),
    aiuto: '',
    stile: Stile.testo(16, colore: Sistem.forte),
    maiuscole: TextCapitalization.sentences,
    lunghezza: 2000,
    righe: 5,
  ),
);

/// L'indirizzo di una pagina, com'è scritto. Null se si è chiuso il foglio.
Future<String?> chiediPagina(BuildContext context, {required String titolo, required String attuale}) =>
    apriFoglio<String>(
      context,
      titolo: titolo,
      contenuto: (context) => _FoglioTesto<String>(
        iniziale: attuale,
        leggi: (testo) => switch (indirizzoDi(testo)) {
          final Uri u when u.isScheme('http') || u.isScheme('https') => testo.trim(),
          _ => null,
        },
        aiuto: 'Copialo dalla barra del browser, per esempio www.esempio.it/libretto',
        stile: Stile.testo(16, colore: Sistem.forte),
        tastiera: TextInputType.url,
        lunghezza: 500,
      ),
    );

class _FoglioTesto<T extends Object> extends StatefulWidget {
  const _FoglioTesto({
    required this.iniziale,
    required this.leggi,
    required this.aiuto,
    required this.stile,
    this.tastiera,
    this.maiuscole = TextCapitalization.none,
    this.lunghezza = 120,
    this.righe = 1,
  });

  final String iniziale;

  /// Null se il testo non va bene così.
  final T? Function(String testo) leggi;

  /// Che cosa ci si aspetta: compare se si conferma qualcosa che non va.
  final String aiuto;
  final TextStyle stile;
  final TextInputType? tastiera;
  final TextCapitalization maiuscole;
  final int lunghezza;

  /// Più d'una per un testo da continuare: Invio va a capo, e non conferma.
  final int righe;

  @override
  State<_FoglioTesto<T>> createState() => _FoglioTestoState<T>();
}

class _FoglioTestoState<T extends Object> extends State<_FoglioTesto<T>> {
  // Tutto selezionato: chi corregge di solito riscrive. Un testo lungo invece si continua, dal fondo
  late final _testo = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.iniziale,
      selection: TextSelection(
        baseOffset: widget.righe > 1 ? widget.iniziale.length : 0,
        extentOffset: widget.iniziale.length,
      ),
    ),
  );
  final _fuoco = FocusNode();
  bool _sbagliato = false;

  @override
  void dispose() {
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  void _conferma() {
    final valore = widget.leggi(_testo.text);
    if (valore != null) return Navigator.pop(context, valore);
    setState(() => _sbagliato = true);
    _fuoco.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _testo,
        focusNode: _fuoco,
        autofocus: true,
        style: widget.stile,
        minLines: widget.righe,
        maxLines: widget.righe > 1 ? 8 : 1,
        keyboardType: widget.righe > 1 ? TextInputType.multiline : widget.tastiera,
        textCapitalization: widget.maiuscole,
        textInputAction: widget.righe > 1 ? TextInputAction.newline : TextInputAction.done,
        autocorrect: widget.righe > 1,
        inputFormatters: [LengthLimitingTextInputFormatter(widget.lunghezza)],
        onChanged: (_) {
          if (_sbagliato) setState(() => _sbagliato = false);
        },
        onSubmitted: widget.righe > 1 ? null : (_) => _conferma(),
      ),
      if (_sbagliato)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Text(widget.aiuto, style: Stile.testo(14, colore: Sistem.forte)),
          ),
        ),
      const SizedBox(height: 16),
      Pulsante('Fatto', onTap: _conferma),
    ],
  );
}

/// Dopo oggi non si va: una spesa è già stata fatta.
Future<DateTime?> chiediGiorno(BuildContext context, DateTime attuale, DateTime oggi) => apriFoglio<DateTime>(
  context,
  titolo: 'Quando',
  // Più largo degli altri: su un telefono stretto ogni giorno ha bisogno di tutto il posto che c'è
  margini: const EdgeInsets.fromLTRB(8, 0, 8, 20),
  contenuto: (context) => _FoglioGiorno(attuale, oggi: oggi),
);

class _FoglioGiorno extends StatefulWidget {
  const _FoglioGiorno(this.attuale, {required this.oggi});

  final DateTime attuale, oggi;

  @override
  State<_FoglioGiorno> createState() => _FoglioGiornoState();
}

class _FoglioGiornoState extends State<_FoglioGiorno> {
  late DateTime _scelto = widget.attuale;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Il foglio non si chiude da solo al tocco: il calendario avvisa anche quando si sceglie solo l'anno
      CalendarDatePicker(
        initialDate: _scelto,
        firstDate: DateTime(2000),
        lastDate: widget.attuale.isAfter(widget.oggi) ? widget.attuale : widget.oggi,
        currentDate: widget.oggi,
        onDateChanged: (giorno) => _scelto = giorno,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Pulsante('Fatto', onTap: () => Navigator.pop(context, _scelto)),
      ),
    ],
  );
}

/// Una voce di un elenco da cui sceglierne una.
typedef Scelta<T> = ({T valore, String nome, String? nota, Widget? segno});

/// La voce scelta, in un record: «nessuna» è una scelta anche lei. Null se si è chiuso il foglio.
Future<(T,)?> scegli<T>(
  BuildContext context, {
  required String titolo,
  required List<Scelta<T>> voci,
  required T attuale,
}) => apriFoglio<(T,)>(
  context,
  titolo: titolo,
  contenuto: (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (voci.isEmpty) Text('Arrivano appena il Raspberry risponde.', style: Stile.testo(14, colore: Sistem.medio)),
      for (final v in voci)
        Premibile(
          onTap: () => Navigator.pop(context, (v.valore,)),
          selezionato: v.valore == attuale,
          raggio: 6,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  if (v.segno != null) ...[v.segno!, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.nome, style: Stile.testo(16, colore: Sistem.forte)),
                        if (v.nota != null) Text(v.nota!, style: Stile.testo(13, colore: Sistem.medio)),
                      ],
                    ),
                  ),
                  if (v.valore == attuale) const Icona(Icone.fatto, colore: Sistem.forte),
                ],
              ),
            ),
          ),
        ),
    ],
  ),
);
