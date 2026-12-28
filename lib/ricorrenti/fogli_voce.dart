// I fogli con cui si sceglie una data, ogni quanto torna una voce e quanto prima si disdice.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/fogli.dart';
import 'ricorrente.dart';

/// Un giorno da [dal] in poi, anche lontano, o al massimo [al]. Null se si è chiuso il foglio. Con [senza] c'è anche il tasto per non
/// metterla: per questo la risposta è in un record.
Future<(DateTime?,)?> chiediData(
  BuildContext context, {
  required String titolo,
  required DateTime attuale,
  required DateTime oggi,
  DateTime? dal,
  DateTime? al,
  String? senza,
}) {
  var scelta = attuale;
  return apriFoglio<(DateTime?,)>(
    context,
    titolo: titolo,
    // Più largo degli altri: su un telefono stretto ogni giorno ha bisogno di tutto il posto che c'è
    margini: const EdgeInsets.fromLTRB(8, 0, 8, 20),
    contenuto: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Il foglio non si chiude da solo al tocco: il calendario avvisa anche quando si sceglie solo l'anno
        CalendarDatePicker(
          initialDate: attuale,
          firstDate: dal ?? DateTime(2000),
          lastDate: al ?? DateTime(2099, 12, 31),
          currentDate: oggi,
          onDateChanged: (giorno) => scelta = giorno,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Pulsante('Fatto', onTap: () => Navigator.pop(context, (scelta,))),
              if (senza != null) ...[
                const SizedBox(height: 8),
                Pulsante(senza, primario: false, onTap: () => Navigator.pop<(DateTime?,)>(context, (null,))),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Una cadenza fuori dalle solite: ogni 5 settimane, ogni 2 anni.
Future<Cadenza?> chiediCadenza(BuildContext context, Cadenza attuale) => apriFoglio<Cadenza>(
  context,
  titolo: 'Ogni quanto',
  contenuto: (context) => _FoglioNumero(
    iniziale: attuale.ogni,
    unita: attuale.unita,
    massimo: 60,
    onFatto: (n, unita) => Navigator.pop(context, Cadenza(n, unita!)),
  ),
);

/// «Non è un abbonamento», «Quando si vuole», «30 giorni prima»
String comeSiDisdice(bool abbonamento, int? preavviso) => !abbonamento
    ? 'Non è un abbonamento'
    : preavviso == null
    ? 'Quando si vuole'
    : preavviso == 1
    ? '1 giorno prima'
    : '$preavviso giorni prima';

/// Se la voce è un abbonamento, e quanti giorni prima si deve disdire.
Future<(bool, int?)?> chiediDisdetta(BuildContext context, (bool, int?) attuale) async {
  const altro = (true, -1);
  final solite = <(bool, int?)>{(false, null), (true, null), (true, 7), (true, 15), (true, 30), (true, 60), attuale};
  final scelta = await scegli<(bool, int?)>(
    context,
    titolo: 'Per disdire',
    attuale: attuale,
    voci: [
      for (final (abbonamento, preavviso) in solite)
        (valore: (abbonamento, preavviso), nome: comeSiDisdice(abbonamento, preavviso), nota: null, segno: null),
      (valore: altro, nome: 'Altri giorni prima…', nota: null, segno: null),
    ],
  );
  if (scelta == null || scelta.$1 != altro) return scelta?.$1;
  if (!context.mounted) return null;
  return apriFoglio<(bool, int?)>(
    context,
    titolo: 'Quanti giorni prima',
    contenuto: (context) =>
        _FoglioNumero(iniziale: attuale.$2, massimo: 366, onFatto: (n, _) => Navigator.pop(context, (true, n))),
  );
}

/// Un numero da 1 a [massimo], e accanto di che cosa se c'è da scegliere.
class _FoglioNumero extends StatefulWidget {
  const _FoglioNumero({required this.iniziale, required this.massimo, this.unita, required this.onFatto});

  final int? iniziale;
  final int massimo;
  final Unita? unita;
  final void Function(int numero, Unita? unita) onFatto;

  @override
  State<_FoglioNumero> createState() => _FoglioNumeroState();
}

class _FoglioNumeroState extends State<_FoglioNumero> {
  // Tutto selezionato: chi lo apre lo riscrive
  late final _testo = TextEditingController.fromValue(
    TextEditingValue(
      text: '${widget.iniziale ?? ''}',
      selection: TextSelection(baseOffset: 0, extentOffset: '${widget.iniziale ?? ''}'.length),
    ),
  );
  final _fuoco = FocusNode();
  late Unita? _unita = widget.unita;
  bool _sbagliato = false;

  @override
  void dispose() {
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  void _conferma() {
    final n = int.tryParse(_testo.text) ?? 0;
    if (n >= 1 && n <= widget.massimo) return widget.onFatto(n, _unita);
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
        style: Stile.numeri(26, alto: 1.25),
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
        onChanged: (_) {
          if (_sbagliato) setState(() => _sbagliato = false);
        },
        onSubmitted: (_) => _conferma(),
      ),
      if (_unita != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in Unita.values)
                Pillola(u.tante, scelta: u == _unita, onTap: () => setState(() => _unita = u), fondo: Sistem.scheda),
            ],
          ),
        ),
      if (_sbagliato)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Text('Scrivi un numero da 1 a ${widget.massimo}', style: Stile.testo(14, colore: Sistem.forte)),
          ),
        ),
      const SizedBox(height: 16),
      Pulsante('Fatto', onTap: _conferma),
    ],
  );
}
