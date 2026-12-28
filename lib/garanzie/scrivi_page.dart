import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/file.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import '../mese/mese.dart';
import '../ricorrenti/fogli_voce.dart';
import '../ricorrenti/frasi.dart' show alDi;
import '../scontrini/parti_scontrino.dart';
import '../scontrini/scontrino.dart';
import '../scontrini/scontrino_aperto.dart';
import '../spese/cornice.dart';
import '../spese/fogli.dart';
import '../spese/spesa.dart';
import 'bozza_garanzia.dart';
import 'frasi.dart';
import 'garanzia.dart';
import 'garanzie.dart';

/// Da dove viene una garanzia nuova: come lo si dice in alto, e gli articoli tra cui scegliere, dal più caro, ognuno con la
/// sua spesa.
typedef _Origine = ({String sopra, String sotto, List<({Articolo articolo, String spesa})> articoli});

/// Una garanzia nuova, da uno [scontrino], da una [spesa] di un [mese] o scritta da zero; oppure da correggere, se c'è [id].
class ScriviGaranziaPage extends ConsumerStatefulWidget {
  const ScriviGaranziaPage({super.key, this.id, this.scontrino, this.spesa, this.mese});

  final String? id, scontrino, spesa;
  final AnnoMese? mese;

  @override
  ConsumerState<ScriviGaranziaPage> createState() => _ScriviGaranziaPageState();
}

class _ScriviGaranziaPageState extends ConsumerState<ScriviGaranziaPage> {
  /// Com'era quando si è aperta la pagina: resta quella, anche se intanto si rilegge qualcosa.
  (Garanzia, _Origine?)? _partenza;

  String get _pagina => [widget.id, widget.scontrino, widget.spesa].join('/');

  @override
  Widget build(BuildContext context) {
    final titolo = widget.id == null ? 'Nuova garanzia' : 'Modifica la garanzia';
    if (_partenza case (final g, final origine)?) return _Modulo(g, titolo: titolo, pagina: _pagina, origine: origine);

    final oggi = ref.watch(oggiProvider);
    final (AsyncValue<Object?> letto, (Garanzia, _Origine?)? partenza) = switch (widget) {
      ScriviGaranziaPage(:final id?) => _daCorreggere(ref.watch(garanziaProvider(id))),
      ScriviGaranziaPage(:final scontrino?) => _daScontrino(ref.watch(scontrinoProvider(scontrino)), oggi),
      ScriviGaranziaPage(:final spesa?, :final mese?) => _daSpesa(ref.watch(vistaMeseProvider(mese)), spesa, oggi),
      _ => (const AsyncData(null), (Garanzia.nuova(id: nuovoId(), consegnata: oggi), null)),
    };
    if (partenza != null) {
      _partenza = partenza;
      return _Modulo(partenza.$1, titolo: titolo, pagina: _pagina, origine: partenza.$2);
    }
    return Pagina(
      titolo: titolo,
      altrimenti: '/garanzie',
      corpo: letto.hasError
          ? Messaggio(
              titolo: widget.id == null ? 'La spesa non arriva' : 'La garanzia non arriva',
              testo: fraseErrore(letto.error),
              azione: 'Riprova',
              onAzione: () => switch (widget) {
                ScriviGaranziaPage(:final scontrino?) => ref.invalidate(scontrinoProvider(scontrino)),
                ScriviGaranziaPage(:final mese?) => ref.read(aggiornaProvider)(mese),
                _ => ref.read(garanzieProvider).rileggi(),
              },
            )
          : letto.isLoading
          ? Text('Un attimo…', style: Stile.testo(14, colore: Sistem.tenue))
          : Messaggio(
              titolo: widget.id == null ? "Questa spesa non c'è più" : "Questa garanzia non c'è più",
              testo: widget.id == null ? 'La garanzia la puoi scrivere lo stesso, a mano.' : 'È stata tolta.',
              azione: widget.id == null ? 'Scrivila a mano' : 'Vai alle garanzie',
              onAzione: () => widget.id == null ? context.pushReplacement('/garanzie/nuova') : context.go('/garanzie'),
            ),
    );
  }

  (AsyncValue<Object?>, (Garanzia, _Origine?)?) _daCorreggere(AsyncValue<Garanzia?> letta) =>
      (letta, letta.value == null ? null : (letta.value!, null));

  /// L'articolo più caro che non è già tra le garanzie: di solito è la cosa che si vuole tenere.
  (AsyncValue<Object?>, (Garanzia, _Origine?)?) _daScontrino(AsyncValue<Scontrino> letto, DateTime oggi) {
    final s = letto.daMostrare;
    if (s == null || s.stato != StatoScontrino.confermato) return (letto, null);
    final piene = s.spesePiene.toList(), data = s.data ?? oggi;
    final gia = {for (final g in ref.read(garanzieDiProvider((scontrino: s.id, spesa: null)))) g.nome};
    final articoli = [
      for (final a in s.articoli)
        if (a.restano > 0 && a.parte < piene.length) (articolo: a, spesa: piene[a.parte].id),
    ]..sort((a, b) => b.articolo.importo.compareTo(a.articolo.importo));
    final proposto = articoli.where((a) => !gia.contains(nomeCorto(a.articolo.descrizione))).firstOrNull;
    return (
      letto,
      (
        Garanzia.nuova(
          id: nuovoId(),
          nome: proposto == null ? '' : nomeCorto(proposto.articolo.descrizione),
          negozio: s.nome ?? '',
          comprata: s.data,
          consegnata: data,
          spesa: proposto?.spesa ?? piene.firstOrNull?.id,
        ),
        (
          sopra: 'Dallo scontrino${s.nome == null ? '' : ' di ${s.nome}'}',
          sotto: '${giornoEMese(data, oggi)}, ${euro(s.totale ?? 0, simbolo: true)}',
          articoli: articoli,
        ),
      ),
    );
  }

  /// Una spesa scritta a mano dice di solito il negozio: che cosa si è comprato lo si scrive qui.
  (AsyncValue<Object?>, (Garanzia, _Origine?)?) _daSpesa(AsyncValue<VistaMese> letto, String id, DateTime oggi) {
    final s = letto.value?.spese.where((s) => s.id == id).firstOrNull;
    if (s == null) return (letto, null);
    return (
      letto,
      (
        Garanzia.nuova(id: nuovoId(), negozio: s.descrizione, comprata: s.data, consegnata: s.data, spesa: s.id),
        (
          sopra: 'Dalla spesa «${s.descrizione}»',
          sotto: '${giornoEMese(s.data, oggi)}, ${euro(s.importo, simbolo: true)}',
          articoli: const [],
        ),
      ),
    );
  }
}

class _Modulo extends ConsumerStatefulWidget {
  const _Modulo(this.partenza, {required this.titolo, required this.pagina, required this.origine});

  final Garanzia partenza;
  final String titolo, pagina;

  /// Null se la si scrive da zero, o se la si corregge.
  final _Origine? origine;

  @override
  ConsumerState<_Modulo> createState() => _ModuloState();
}

class _ModuloState extends ConsumerState<_Modulo> {
  final _suNome = FocusNode();
  bool _lavoro = false;
  String? _errore;

  /// Quella appena salvata: la pagina la mostra ancora, mentre se ne va.
  BozzaGaranzia? _finita;

  BozzaGaranzia get _bozza {
    final b = _finita ?? ref.read(bozzaGaranziaProvider);
    if (b != null && b.pagina == widget.pagina) return b;
    return BozzaGaranzia(
      pagina: widget.pagina,
      prima: widget.partenza,
      adesso: widget.partenza,
      nuova: widget.partenza.modificata == 0,
    );
  }

  @override
  void initState() {
    super.initState();
    senzaFrasi(context);
  }

  @override
  void dispose() {
    _suNome.dispose();
    super.dispose();
  }

  void _scrivi(BozzaGaranzia b) {
    ref.read(bozzaGaranziaProvider.notifier).scrivi(b);
    if (_errore != null) setState(() => _errore = null);
  }

  void _cambia(Garanzia Function(Garanzia g) come) => _scrivi(_bozza.con(adesso: come(_bozza.adesso)));

  /// Che cosa manca per poterla salvare, o null.
  static String? _manca(Garanzia g) => g.nome.trim().isEmpty
      ? "Scrivi che cos'è"
      : g.fine != null && g.fine!.isBefore(g.consegnata)
      ? 'La garanzia finisce prima della consegna'
      : g.riparata != null && g.riparata!.isBefore(g.consegnata)
      ? 'La riparazione è prima della consegna'
      : null;

  /// Prima la garanzia, poi i suoi documenti, uno alla volta: quello che è arrivato non si rimanda.
  Future<void> _salva() async {
    if (_lavoro) return;
    if (_manca(_bozza.adesso) != null) return _suNome.requestFocus();
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    final garanzie = ref.read(garanzieProvider), notifier = ref.read(bozzaGaranziaProvider.notifier);
    String? errore;
    try {
      if (_bozza.nuova || _bozza.diversa) {
        final g = _bozza.adesso;
        final pulita = g.con(
          nome: g.nome.trim(),
          negozio: g.negozio.trim(),
          assistenza: g.assistenza.trim(),
          modello: g.modello.trim(),
          matricola: g.matricola.trim(),
          nota: g.nota.trim(),
          modificata: dopoDi(ref, g),
        );
        await garanzie.salva(pulita);
        if (mounted) notifier.scrivi(_bozza.con(prima: pulita, adesso: pulita, nuova: false));
      }
      for (final MapEntry(key: genere, value: a) in _bozza.allegati.entries.toList()) {
        if (!mounted) return;
        try {
          await garanzie.aggiungi(a.file, id: a.id, genere: genere, garanzia: _bozza.adesso.id);
          if (mounted) notifier.scrivi(_bozza.allega(genere, null));
        } on ErroreRete catch (e) {
          errore =
              'La garanzia è salvata, ma ${genere == 'libretto' ? 'il libretto' : "l'etichetta"} no. ${e.messaggio}';
          // Rifiutato: rimandarlo uguale non serve
          if (!e.passa && mounted) notifier.scrivi(_bozza.allega(genere, null));
        }
      }
    } catch (e) {
      errore = fraseErrore(e);
    }
    if (!mounted) return;
    if (errore != null) {
      return setState(() {
        _lavoro = false;
        _errore = errore;
      });
    }
    _via();
  }

  void _via() {
    final b = _finita = _bozza, g = b.adesso, nuova = widget.partenza.modificata == 0;
    ref.read(bozzaGaranziaProvider.notifier).svuota();
    avvisa(
      ScaffoldMessenger.of(context),
      '${nuova ? 'Salvata' : 'Cambiata'}: ${g.nome}, fino ${alDi(g.finoAl, ref.read(oggiProvider))}',
    );
    // Una nuova si guarda subito; una corretta è sotto questa pagina
    nuova ? context.pushReplacement('/garanzie/${g.id}') : esci(context, '/garanzie/${g.id}');
  }

  // ------------------------------------------------------------------ le scelte

  Future<void> _altroArticolo() async {
    final articoli = widget.origine!.articoli, adesso = _bozza.adesso.nome;
    final scelto = await scegli<int?>(
      context,
      titolo: 'Che cosa tieni?',
      attuale: articoli.where((a) => nomeCorto(a.articolo.descrizione) == adesso).firstOrNull?.articolo.riga,
      voci: [
        for (final (:articolo, spesa: _) in articoli)
          (valore: articolo.riga, nome: articolo.descrizione, nota: euro(articolo.importo, simbolo: true), segno: null),
      ],
    );
    if (scelto == null || !mounted) return;
    final a = articoli.firstWhere((a) => a.articolo.riga == scelto.$1);
    _suNome.unfocus();
    _cambia((g) => g.con(nome: nomeCorto(a.articolo.descrizione), spesa: a.spesa));
  }

  Future<void> _consegnata(DateTime oggi) async {
    final g = _bozza.adesso;
    final scelta = await chiediData(context, titolo: 'Consegnata il', attuale: g.consegnata, oggi: oggi);
    if (scelta?.$1 case final quando? when mounted) _cambia((g) => g.con(consegnata: quando));
  }

  Future<void> _altraData(DateTime oggi) async {
    final g = _bozza.adesso;
    final scelta = await chiediData(
      context,
      titolo: 'In garanzia fino al',
      attuale: g.finoAl.isBefore(g.consegnata) ? g.consegnata : g.finoAl,
      oggi: oggi,
      dal: g.consegnata,
    );
    if (scelta?.$1 case final fine? when mounted) _cambia((g) => g.con(durata: (mesi: null, fine: fine)));
  }

  /// Un file, o l'indirizzo di una pagina. La scelta del file parte dentro il tocco: se no iPhone non apre niente.
  Future<void> _libretto() async {
    Future<FileScelto?>? file;
    final scelto = await apriFoglio<bool>(
      context,
      titolo: 'Il libretto',
      contenuto: (context) => Scheda(
        righe: [
          RigaIcona(
            Icone.libretto,
            'Un PDF o una foto',
            sotto: 'Resta in Carta, fino a 25 MB',
            dopo: const Icona(Icone.avanti, lato: 18),
            onTap: () {
              // Se non va lo si dice dopo, quando il foglio si è chiuso e qualcuno lo aspetta
              file = ref.read(prendiFileProvider)(massimo: pesoLibretto)..ignore();
              Navigator.pop(context, true);
            },
          ),
          RigaIcona(
            Icone.collegamento,
            "L'indirizzo di una pagina",
            sotto: 'Si apre dal sito della marca',
            dopo: const Icona(Icone.avanti, lato: 18),
            onTap: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (scelto == null || !mounted) return;
    if (scelto) return _allega('libretto', file!);
    final pagina = await chiediPagina(context, titolo: 'Indirizzo del libretto', attuale: _bozza.adesso.libretto);
    if (pagina != null && mounted) _cambia((g) => g.con(libretto: pagina));
  }

  Future<void> _allega(String genere, Future<FileScelto?> scelta) async {
    if (_errore != null) setState(() => _errore = null);
    try {
      final file = await scelta;
      if (file != null && mounted) _scrivi(_bozza.allega(genere, (file: file, id: nuovoId())));
    } on ErroreFile catch (e) {
      if (mounted) setState(() => _errore = e.messaggio);
    }
  }

  // ------------------------------------------------------------------ la pagina

  @override
  Widget build(BuildContext context) {
    ref.watch(bozzaGaranziaProvider);
    final oggi = ref.watch(oggiProvider);
    final b = _bozza, g = b.adesso, origine = widget.origine, manca = _manca(g);
    final daSalvare = b.nuova ? manca == null : b.cambiata && manca == null;
    // La garanzia è arrivata e un documento no: si può riprovare, o andare avanti senza
    final aMeta = !b.nuova && widget.partenza.modificata == 0;
    return Pagina(
      titolo: widget.titolo,
      altrimenti: '/garanzie',
      piede: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FraseInFondo(_errore ?? (b.cambiata || b.nuova ? manca : null), allarme: _errore != null),
          Pulsante(
            _lavoro
                ? 'Salvo…'
                : aMeta
                ? b.cambiata
                      ? 'Riprova'
                      : 'Vai alla garanzia'
                : b.nuova
                ? 'Salva'
                : 'Salva le modifiche',
            alto: 56,
            onTap: _lavoro
                ? null
                : aMeta && !b.cambiata
                ? _via
                : daSalvare
                ? _salva
                : null,
          ),
        ],
      ),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (origine != null) ...[
            Scheda(righe: [RigaIcona(Icone.scontrino, origine.sopra, sotto: origine.sotto)]),
          ],
          _Campo(
            "Che cos'è",
            azione: (origine?.articoli.length ?? 0) > 1 ? 'Un altro articolo' : null,
            onAzione: _altroArticolo,
            child: _Testo(
              nome: "Che cos'è",
              valore: g.nome,
              fuoco: _suNome,
              subito: b.nuova && g.nome.isEmpty,
              vuoto: 'Lavastoviglie, trapano…',
              lunghezza: 60,
              onCambiato: (t) => _cambia((g) => g.con(nome: t)),
              onFatto: _salva,
            ),
          ),
          // Da uno scontrino il negozio si sa già
          if (origine == null || origine.articoli.isEmpty) ...[
            _Campo(
              'Negozio',
              sotto: 'Per due anni risponde lui.',
              child: _Testo(
                nome: 'Negozio',
                valore: g.negozio,
                vuoto: 'Euronics, Tecnomat…',
                lunghezza: 120,
                onCambiato: (t) => _cambia((g) => g.con(negozio: t)),
                onFatto: _salva,
              ),
            ),
          ],
          _Campo(
            'Consegnata il',
            sotto: "La garanzia parte da qui, non da quando l'hai pagata.",
            child: Premibile(
              onTap: () => _consegnata(oggi),
              fondo: Sistem.scheda,
              bordo: Sistem.bordoForte,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${g.consegnata.day} ${mesi[g.consegnata.month - 1]} ${g.consegnata.year}',
                          style: Stile.testo(16, colore: Sistem.forte),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Icona(Icone.calendario, lato: 18),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _Campo(
            'Quanto dura',
            azione: "Un'altra data",
            onAzione: () => _altraData(oggi),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    for (final anni in const [2, 3, 5, 10]) ...[
                      if (anni > 2) const SizedBox(width: 8),
                      Expanded(
                        child: _Anni(
                          anni,
                          scelti: g.mesi == anni * 12,
                          onTap: () => _cambia((g) => g.con(durata: (mesi: anni * 12, fine: null))),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Semantics(
                    liveRegion: true,
                    child: Text.rich(
                      TextSpan(
                        text: 'Fino ',
                        children: [
                          TextSpan(text: alDi(g.finoAl, oggi), style: Stile.nome(14)),
                          TextSpan(text: '. ${fraseDurata(g)}'),
                        ],
                      ),
                      style: Stile.testo(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Titoletto('Se li hai sotto mano'),
          Scheda(
            righe: [
              // Di una che c'è già i documenti stanno nella sua pagina
              if (widget.partenza.modificata == 0) ...[
                _allegabile(
                  Icone.libretto,
                  'Libretto',
                  "Un PDF, una foto o l'indirizzo di una pagina",
                  c: b.allegati['libretto']?.file.nome ?? g.libretto,
                  onTap: _libretto,
                  onTogli: () => _scrivi(b.allega('libretto', null).con(adesso: g.con(libretto: ''))),
                ),
                _allegabile(
                  Icone.foto,
                  'Etichetta',
                  'Una foto: ci sono modello e matricola',
                  c: b.allegati['etichetta']?.file.nome ?? '',
                  onTap: () => _allega('etichetta', ref.read(prendiFileProvider)()),
                  onTogli: () => _scrivi(b.allega('etichetta', null)),
                ),
              ],
              CampoRiga(
                'Modello',
                valore: g.modello,
                lunghezza: 60,
                maiuscole: TextCapitalization.characters,
                onCambiato: (t) => _cambia((g) => g.con(modello: t)),
              ),
              CampoRiga(
                'Matricola',
                valore: g.matricola,
                lunghezza: 60,
                maiuscole: TextCapitalization.characters,
                onCambiato: (t) => _cambia((g) => g.con(matricola: t)),
              ),
              CampoRiga(
                'Assistenza',
                valore: g.assistenza,
                vuoto: 'Numero, email o sito',
                lunghezza: 200,
                righe: 2,
                onCambiato: (t) => _cambia((g) => g.con(assistenza: t)),
              ),
              CampoRiga(
                'Nota',
                valore: g.nota,
                lunghezza: 2000,
                righe: 5,
                maiuscole: TextCapitalization.sentences,
                ultimo: true,
                onCambiato: (t) => _cambia((g) => g.con(nota: t)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Una riga con un documento da scegliere, o quello scelto [c] da togliere.
  Widget _allegabile(
    Icone icona,
    String nome,
    String spiega, {
    required String c,
    required VoidCallback onTap,
    required VoidCallback onTogli,
  }) => RigaIcona(
    icona,
    nome,
    sotto: c.isEmpty ? spiega : c,
    dopo: c.isEmpty
        ? const Icona(Icone.avanti, lato: 18)
        : PulsanteIcona(Icone.chiudi, etichetta: 'Togli: $nome', lato: 18, onTap: _lavoro ? null : onTogli),
    onTap: _lavoro ? null : onTap,
  );
}

/// Un nome sopra e quello che gli sta sotto, con un'altra strada a destra se c'è: «Quanto dura» e «Un'altra data».
class _Campo extends StatelessWidget {
  const _Campo(this.nome, {required this.child, this.sotto, this.azione, this.onAzione});

  final String nome;
  final Widget child;
  final String? sotto, azione;
  final VoidCallback? onAzione;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // La scritta da toccare a destra porta già il suo spazio
      SizedBox(height: azione == null ? 16 : 3),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Text(nome, style: Stile.testo(14, colore: Sistem.medio)),
            ),
          ),
          if (azione != null)
            Premibile(
              onTap: onAzione,
              raggio: 6,
              child: Container(
                // La scritta è piccola, il posto da toccare no
                constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
                alignment: Alignment.bottomRight,
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Sottolineata(azione!),
              ),
            ),
        ],
      ),
      child,
      if (sotto != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
          child: Text(sotto!, style: Stile.testo(13, colore: Sistem.tenue)),
        ),
    ],
  );
}

/// Dove si scrive. Se il testo cambia da un'altra parte, per esempio scegliendo un articolo, si vede qui.
class _Testo extends StatefulWidget {
  const _Testo({
    required this.nome,
    required this.valore,
    required this.vuoto,
    required this.lunghezza,
    required this.onCambiato,
    required this.onFatto,
    this.fuoco,
    this.subito = false,
  });

  final String nome, valore, vuoto;
  final int lunghezza;
  final ValueChanged<String> onCambiato;
  final VoidCallback onFatto;
  final FocusNode? fuoco;
  final bool subito;

  @override
  State<_Testo> createState() => _TestoState();
}

class _TestoState extends State<_Testo> {
  late final _testo = TextEditingController(text: widget.valore);

  @override
  void didUpdateWidget(_Testo prima) {
    super.didUpdateWidget(prima);
    if (widget.valore != _testo.text) _testo.text = widget.valore;
  }

  @override
  void dispose() {
    _testo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.nome,
    child: TextField(
      controller: _testo,
      focusNode: widget.fuoco,
      autofocus: widget.subito,
      style: Stile.testo(16, colore: Sistem.forte),
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      // Un nome non è un errore di battitura
      autocorrect: false,
      enableSuggestions: false,
      inputFormatters: [LengthLimitingTextInputFormatter(widget.lunghezza)],
      decoration: InputDecoration(hintText: widget.vuoto, contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 12)),
      onChanged: widget.onCambiato,
      // Invio sul computer salva; sul telefono chiude solo la tastiera, così si vede il resto prima di salvare
      onSubmitted: (_) => invioSalva ? widget.onFatto() : FocusScope.of(context).unfocus(),
    ),
  );
}

/// «5 anni»: una delle durate solite. Quella presa è chiara.
class _Anni extends StatelessWidget {
  const _Anni(this.anni, {required this.scelti, required this.onTap});

  final int anni;
  final bool scelti;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    selezionato: scelti,
    raggio: 8,
    fondo: scelti ? Sistem.azione : Sistem.scheda,
    fondoSopra: scelti ? Sistem.azioneSopra : null,
    fondoPremuto: scelti ? Sistem.azionePremuta : null,
    bordo: scelti ? Sistem.azione : Sistem.bordoForte,
    child: SizedBox(
      height: 44,
      child: Center(
        // Le quattro stanno sempre su una riga: se le scritte sono grandi si stringono
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$anni anni',
              style: Stile.testo(14, colore: scelti ? Sistem.suAzione : Sistem.testo, peso: FontWeight.w500),
            ),
          ),
        ),
      ),
    ),
  );
}
