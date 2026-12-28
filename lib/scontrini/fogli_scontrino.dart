// I fogli con cui si corregge uno scontrino: un articolo, i giorni per il reso, la categoria.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/spesa.dart';
import 'conti.dart';
import 'scontrino.dart';

// ---------------------------------------------------------------------- un articolo

/// Che cosa si è deciso: com'è adesso, o null se va tolto. Null, senza record, se si è chiuso il foglio.
Future<(Articolo?,)?> correggiArticolo(BuildContext context, Articolo articolo, {required bool nuovo}) =>
    apriFoglio<(Articolo?,)>(
      context,
      titolo: nuovo ? 'Un articolo in più' : 'Articolo',
      contenuto: (context) => _FoglioArticolo(articolo, nuovo: nuovo),
    );

class _FoglioArticolo extends StatefulWidget {
  const _FoglioArticolo(this.articolo, {required this.nuovo});

  final Articolo articolo;
  final bool nuovo;

  @override
  State<_FoglioArticolo> createState() => _FoglioArticoloState();
}

class _FoglioArticoloState extends State<_FoglioArticolo> {
  /// Com'è con quello che si è scritto finora: i numeri si rincorrono, e tornano sempre tra loro.
  late Articolo _adesso = widget.articolo;
  late final _descrizione = TextEditingController(text: widget.articolo.descrizione);
  late final _quanti = TextEditingController(text: quantita(widget.articolo.quantita));
  late final _prezzo = TextEditingController(text: widget.nuovo ? '' : _senzaSegno(prezzoDi(widget.articolo)));
  late final _importo = TextEditingController(text: widget.nuovo ? '' : _senzaSegno(widget.articolo.importo));
  String? _errore;

  /// La riga di uno sconto si toglie dal totale. Si dice con un interruttore: la tastiera dei numeri di iPhone non ha il
  /// segno meno.
  late bool _toglie = widget.articolo.importo < 0;

  static String _senzaSegno(int importo) => euro(importo.abs());

  @override
  void dispose() {
    for (final c in [_descrizione, _quanti, _prezzo, _importo]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _letto(String testo) => switch (centesimi(testo)) {
    final c? => _toglie ? -c : c,
    null => null,
  };

  /// Il resto viene dietro a [scritto], tranne il campo in cui si sta scrivendo.
  void _segui(Articolo scritto, TextEditingController qui) => setState(() {
    _errore = null;
    _adesso = scritto;
    if (qui != _prezzo) _prezzo.text = _senzaSegno(prezzoDi(scritto));
    if (qui != _importo) _importo.text = _senzaSegno(scritto.importo);
  });

  void _giraSegno() => setState(() {
    _toglie = !_toglie;
    _adesso = _adesso.con(prezzo: -prezzoDi(_adesso), importo: -_adesso.importo);
  });

  void _fatto() {
    final nome = _descrizione.text.trim();
    final perche = nome.isEmpty
        ? "Scrivi che cos'è"
        : millesimi(_quanti.text) == null
        ? 'Scrivi quanti sono, per esempio 2 oppure 1,5'
        : _letto(_importo.text) == null
        ? "Scrivi l'importo, per esempio 12,90"
        : null;
    if (perche != null) return setState(() => _errore = perche);
    // Chi l'ha guardato ha tolto il dubbio, anche lasciandolo com'era
    Navigator.pop(context, (_adesso.con(descrizione: nome, dubbio: () => null),));
  }

  @override
  Widget build(BuildContext context) {
    const numeri = TextInputType.numberWithOptions(decimal: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.articolo.dubbio case final dubbio?) ...[
          Text(dubbio, style: Stile.testo(14, colore: Sistem.forte)),
          const SizedBox(height: 12),
        ],
        _Campo(
          'Che cosa',
          controller: _descrizione,
          subito: widget.nuovo,
          maiuscole: TextCapitalization.sentences,
          onCambiato: (_) => setState(() => _errore = null),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 3,
              child: _Campo(
                'Quanti',
                controller: _quanti,
                tastiera: numeri,
                numero: true,
                onCambiato: (testo) => switch (millesimi(testo)) {
                  final q? => _segui(conQuantita(_adesso, q), _quanti),
                  null => setState(() => _errore = null),
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: _Campo(
                'Prezzo di uno',
                controller: _prezzo,
                tastiera: numeri,
                numero: true,
                onCambiato: (testo) => switch (_letto(testo)) {
                  final c? => _segui(conPrezzo(_adesso, c), _prezzo),
                  null => setState(() => _errore = null),
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: _Campo(
                'Importo',
                controller: _importo,
                tastiera: numeri,
                numero: true,
                ultimo: true,
                onCambiato: (testo) => switch (_letto(testo)) {
                  final c? => _segui(conImporto(_adesso, c), _importo),
                  null => setState(() => _errore = null),
                },
                onFatto: _fatto,
              ),
            ),
          ],
        ),
        if (widget.nuovo || widget.articolo.importo < 0)
          Premibile(
            onTap: _giraSegno,
            selezionato: _toglie,
            raggio: 6,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text('È uno sconto: si toglie dal totale', style: Stile.testo(14, colore: Sistem.medio)),
                  ),
                  const SizedBox(width: 12),
                  Interruttore(acceso: _toglie),
                ],
              ),
            ),
          ),
        if (_errore ?? _sconto case final frase?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: _errore != null,
              child: Text(frase, style: Stile.testo(14, colore: _errore == null ? Sistem.medio : Sistem.forte)),
            ),
          ),
        const SizedBox(height: 16),
        Pulsante('Fatto', onTap: _fatto),
        if (!widget.nuovo) ...[
          const SizedBox(height: 8),
          Pulsante("Togli l'articolo", primario: false, onTap: () => Navigator.pop(context, (null,))),
        ],
      ],
    );
  }

  String? get _sconto => _adesso.sconto == 0 ? null : 'Già tolto lo sconto di ${euro(_adesso.sconto, simbolo: true)}';
}

/// Un campo con il suo nome sopra.
class _Campo extends StatelessWidget {
  const _Campo(
    this.nome, {
    required this.controller,
    required this.onCambiato,
    this.subito = false,
    this.numero = false,
    this.ultimo = false,
    this.tastiera,
    this.maiuscole = TextCapitalization.none,
    this.onFatto,
  });

  final String nome;
  final TextEditingController controller;
  final ValueChanged<String> onCambiato;
  final bool subito, numero, ultimo;
  final TextInputType? tastiera;
  final TextCapitalization maiuscole;
  final VoidCallback? onFatto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(
        child: Text(nome, style: Stile.testo(13, colore: Sistem.medio)),
      ),
      const SizedBox(height: 4),
      Semantics(
        label: nome,
        child: TextField(
          controller: controller,
          autofocus: subito,
          style: numero ? Stile.numeri(16) : Stile.testo(16, colore: Sistem.forte),
          keyboardType: tastiera,
          textCapitalization: maiuscole,
          textInputAction: ultimo ? TextInputAction.done : TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [LengthLimitingTextInputFormatter(numero ? 12 : 200)],
          onChanged: onCambiato,
          onSubmitted: onFatto == null ? null : (_) => onFatto!(),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------- i giorni per il reso

/// Quanti giorni; 0 se non si può rendere. Null se si è chiuso il foglio. [termine]: quello che il negozio dichiara, se si sa.
Future<int?> chiediGiorniReso(BuildContext context, int? attuali, {Termine? termine}) => apriFoglio<int>(
  context,
  titolo: 'Giorni per il reso',
  contenuto: (context) => _FoglioGiorniReso(attuali, termine: termine),
);

class _FoglioGiorniReso extends StatefulWidget {
  const _FoglioGiorniReso(this.attuali, {required this.termine});

  final int? attuali;
  final Termine? termine;

  @override
  State<_FoglioGiorniReso> createState() => _FoglioGiorniResoState();
}

class _FoglioGiorniResoState extends State<_FoglioGiorniReso> {
  static const _soliti = [14, 30, 60, 90];

  final _testo = TextEditingController();
  bool _sbagliato = false;

  @override
  void dispose() {
    _testo.dispose();
    super.dispose();
  }

  void _fatto() {
    final n = int.tryParse(_testo.text);
    if (n != null && n > 0 && n <= 3650) return Navigator.pop(context, n);
    setState(() => _sbagliato = true);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        widget.termine == null
            ? 'Di solito è scritto in fondo allo scontrino. La prossima volta, nello stesso negozio, te li propongo uguali.'
            : '${widget.termine!.frase} Se sul tuo scontrino è scritto altro, vale quello.',
        style: Stile.testo(14, colore: Sistem.medio),
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final n in {
            ..._soliti,
            if ((widget.attuali ?? 0) > 0) widget.attuali!,
            ?widget.termine?.giorni,
          }.toList()..sort())
            _Giorni('$n giorni', scelti: n == widget.attuali, onTap: () => Navigator.pop(context, n)),
          _Giorni('Non si rende', scelti: widget.attuali == 0, onTap: () => Navigator.pop(context, 0)),
        ],
      ),
      const SizedBox(height: 16),
      _Campo(
        'Oppure scrivili tu',
        controller: _testo,
        numero: true,
        ultimo: true,
        tastiera: TextInputType.number,
        onCambiato: (_) => setState(() => _sbagliato = false),
        onFatto: _fatto,
      ),
      if (_sbagliato)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Text('Scrivi un numero di giorni, per esempio 30', style: Stile.testo(14, colore: Sistem.forte)),
          ),
        ),
      const SizedBox(height: 16),
      Pulsante('Fatto', onTap: _testo.text.isEmpty ? null : _fatto),
    ],
  );
}

/// Come [Pillola], ma sopra un foglio, che ha già il fondo delle pillole: il bordo la stacca.
class _Giorni extends StatelessWidget {
  const _Giorni(this.scritta, {required this.scelti, required this.onTap});

  final String scritta;
  final bool scelti;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    selezionato: scelti,
    fondo: scelti ? Sistem.azione : Colors.transparent,
    bordo: scelti ? Sistem.azione : Sistem.bordoForte,
    raggio: 999,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 42),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(scritta, style: Stile.testo(14, colore: scelti ? Sistem.suAzione : Sistem.testo)),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------- la categoria

/// La categoria, e se è una spesa di casa o personale. Quello che si tocca vale subito; scelta la categoria si chiude.
Future<void> scegliCategoria(
  BuildContext context, {
  required List<Categoria> categorie,
  required String attuale,
  required Ambito ambito,
  required ValueChanged<String> onCategoria,
  required ValueChanged<Ambito> onAmbito,
}) => apriFoglio<void>(
  context,
  titolo: 'Categoria',
  contenuto: (context) {
    var adesso = ambito;
    return StatefulBuilder(
      builder: (context, ridisegna) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in const [Ambito.casa, Ambito.personale])
                _Giorni(
                  a.nome,
                  scelti: a == adesso,
                  onTap: () {
                    onAmbito(a);
                    ridisegna(() => adesso = a);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final c in categorie)
            Premibile(
              onTap: () {
                onCategoria(c.id);
                Navigator.pop(context);
              },
              selezionato: c.id == attuale,
              raggio: 6,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      Icona(Icone.diCategoria(c.icona)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(c.nome, style: Stile.testo(16, colore: Sistem.forte)),
                      ),
                      if (c.id == attuale) const Icona(Icone.fatto, colore: Sistem.forte),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  },
);
