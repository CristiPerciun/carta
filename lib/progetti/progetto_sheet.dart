import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/eventi.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import '../spese/avvio.dart';
import '../spese/cornice.dart';
import '../spese/spesa.dart';
import 'progetti.dart';
import 'progetto.dart';

/// Un progetto nuovo, oppure nome, budget, stato e nota di [progetto].
Future<void> apriSchedaProgetto(BuildContext context, {Progetto? progetto}) => apriFoglio<void>(
  context,
  titolo: progetto == null ? 'Nuovo progetto' : 'Modifica il progetto',
  chiede: true,
  contenuto: (_) => _SchedaProgetto(progetto, pagina: context),
);

/// Quello che è scritto nel foglio, com'è scritto.
typedef _Scritto = ({String nome, String budget, StatoProgetto stato, String nota});

/// Le modifiche non ancora salvate, per progetto (null: quello nuovo). Stanno qui e non nel foglio: se scade l'accesso il
/// foglio sparisce, e dopo essere rientrati si ritrova quello che si era scritto.
final _bozzeProvider = Provider<Map<String?, _Scritto>>((ref) => {});

class _SchedaProgetto extends ConsumerStatefulWidget {
  const _SchedaProgetto(this.progetto, {required this.pagina});

  final Progetto? progetto;

  /// La pagina sotto il foglio: resta anche quando lui si chiude.
  final BuildContext pagina;

  @override
  ConsumerState<_SchedaProgetto> createState() => _SchedaProgettoState();
}

class _SchedaProgettoState extends ConsumerState<_SchedaProgetto> {
  /// Sempre lo stesso, anche se si riprova: il progetto non nasce due volte.
  late final _id = widget.progetto?.id ?? nuovoId();
  late final _Scritto _prima = _comEra(widget.progetto);
  late final _bozze = ref.read(_bozzeProvider);
  late final _inizio = _bozze[widget.progetto?.id] ?? _prima;
  late final _nome = TextEditingController(text: _inizio.nome);
  late final _budget = TextEditingController(text: _inizio.budget);
  late final _nota = TextEditingController(text: _inizio.nota);
  late StatoProgetto _stato = _inizio.stato;
  bool _lavoro = false;
  String? _errore;

  static _Scritto _comEra(Progetto? p) => (
    nome: p?.nome ?? '',
    budget: p?.budget == null ? '' : _importo(p!.budget!),
    stato: p?.stato ?? StatoProgetto.inCorso,
    nota: p?.nota ?? '',
  );

  static String _importo(int centesimi) => centesimi % 100 == 0 ? euroTondi(centesimi) : euro(centesimi);

  _Scritto get _adesso =>
      (nome: _nome.text.trim(), budget: _budget.text.trim(), stato: _stato, nota: _nota.text.trim());

  bool get _cambiato => _adesso != _prima;

  @override
  void initState() {
    super.initState();
    segnaOccupato('progetto', _cambiato);
  }

  @override
  void dispose() {
    segnaOccupato('progetto', false);
    _nome.dispose();
    _budget.dispose();
    _nota.dispose();
    super.dispose();
  }

  /// Si è scritto o scelto qualcosa.
  void _scritto() => setState(() {
    _errore = null;
    _cambiato ? _bozze[widget.progetto?.id] = _adesso : _bozze.remove(widget.progetto?.id);
    segnaOccupato('progetto', _cambiato);
  });

  void _chiudi() {
    _bozze.remove(widget.progetto?.id);
    Navigator.pop(context);
  }

  /// Chiudere butterebbe via quello che è scritto: si chiede.
  Future<void> _esci() async {
    if (_lavoro) return; // sta già salvando: tra un attimo si chiude da sé
    final nuovo = widget.progetto == null;
    final via = await chiedi(
      context,
      domanda: nuovo ? 'Butti via quello che hai scritto?' : 'Lasci perdere le correzioni?',
      spiegazione: nuovo ? 'Il progetto non è ancora salvato.' : "Il progetto resta com'era.",
      si: nuovo ? 'Butta via' : 'Lascia perdere',
      no: nuovo ? 'Continua a scrivere' : 'Continua a correggere',
    );
    if (via && mounted) _chiudi();
  }

  Progetto _corretto(Progetto p, {_Scritto? con, StatoProgetto? stato}) => p.corretto(
    nome: con?.nome,
    stato: con?.stato ?? stato,
    budget: con == null ? null : () => con.budget.isEmpty ? null : centesimi(con.budget),
    nota: con?.nota,
    oggi: ref.read(oggiProvider),
    adesso: ref.read(oraProvider)().millisecondsSinceEpoch,
  );

  /// Fa una cosa che vuole il server, e chiude il foglio. Se non va lancia, e resta tutto scritto.
  Future<void> _fai(Future<void> Function(Progetti progetti) che, {String? detto}) async {
    final messaggero = ScaffoldMessenger.of(widget.pagina);
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    try {
      await che(ref.read(progettiProvider));
    } catch (_) {
      if (mounted) setState(() => _lavoro = false);
      rethrow;
    }
    if (mounted) _chiudi();
    if (detto != null) avvisa(messaggero, detto);
  }

  void _dillo(Object errore) {
    if (mounted) setState(() => _errore = fraseErrore(errore));
  }

  Future<void> _salva() async {
    final scritto = _adesso, cifre = centesimi(scritto.budget);
    if (_lavoro || scritto.nome.isEmpty || !_cambiato) return;
    // il server si ferma prima dei dieci milioni
    if (scritto.budget.isNotEmpty && (cifre == null || cifre == 0 || cifre >= 1000000000)) {
      return setState(() => _errore = 'Scrivi il budget come un importo, per esempio 4.500');
    }
    final prima = widget.progetto;
    final p = _corretto(
      prima ?? Progetto(id: _id, nome: scritto.nome),
      con: scritto,
    );
    await _fai(
      (progetti) => progetti.salva(p, nuovo: prima == null),
      detto: prima == null ? 'Nuovo progetto: ${p.nome}' : null,
    ).then((_) {}, onError: _dillo);
  }

  Future<void> _elimina() async {
    final p = widget.progetto!, router = GoRouter.of(widget.pagina);
    // Contano anche le spese non ancora partite, che il server non conosce: resterebbero senza il loro progetto
    final spese = ref.read(avvioProvider).value?.progetto(p.id)?.spese ?? p.spese;
    if (spese > 0) {
      return _nonSiPuo('Con lui ${spese == 1 ? 'andrebbe persa' : 'andrebbero perse'} ${quanteSpese(spese)}.');
    }
    final si = await chiedi(
      context,
      domanda: 'Elimini «${p.nome}»?',
      spiegazione: 'Non ha spese. Non si può tornare indietro.',
      si: 'Eliminalo',
      no: 'Lascialo',
    );
    if (!si || !mounted) return;
    try {
      await _fai((progetti) => progetti.elimina(p.id), detto: 'Eliminato: ${p.nome}');
      router.go('/progetti');
    } on ErroreRete catch (e) {
      if (e.tipo != TipoErrore.rifiutata) return _dillo(e);
      if (mounted) await _nonSiPuo('${e.messaggio}.');
    }
  }

  /// Un progetto con delle spese, o con altro legato a lui, non si elimina: al più si segna finito.
  Future<void> _nonSiPuo(String perche) async {
    final p = widget.progetto!;
    if (p.stato == StatoProgetto.finito) return setState(() => _errore = 'Non si può eliminare. $perche');
    final si = await chiedi(
      context,
      domanda: 'Non si può eliminare',
      spiegazione: '$perche Se lo segni finito esce dai lavori in corso, e le spese restano.',
      si: 'Segna come finito',
      no: "Lascialo com'è",
    );
    if (!si || !mounted) return;
    final finito = _corretto(p, stato: StatoProgetto.finito);
    await _fai((progetti) => progetti.salva(finito)).then((_) {}, onError: _dillo);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.progetto, senzaNome = _nome.text.trim().isEmpty;
    final frase = _errore ?? (senzaNome && _cambiato ? 'Manca il nome' : null);
    void invio(String _) => invioSalva ? _salva() : FocusScope.of(context).nextFocus();
    return PopScope(
      canPop: !_cambiato && !_lavoro,
      onPopInvokedWithResult: (uscito, _) {
        if (!uscito) _esci();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Campo(
            'Nome',
            controllo: _nome,
            autofocus: p == null,
            lungo: 60,
            maiuscole: TextCapitalization.sentences,
            onScritto: _scritto,
            onInvio: invio,
          ),
          _Campo(
            'Budget',
            controllo: _budget,
            suggerimento: 'Se ne ha uno',
            lungo: 20,
            tastiera: const TextInputType.numberWithOptions(decimal: true),
            onScritto: _scritto,
            onInvio: invio,
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('A che punto è', style: Stile.testo(14, colore: Sistem.medio)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in StatoProgetto.values)
                Pillola(
                  s.nome,
                  scelta: s == _stato,
                  fondo: Sistem.scheda,
                  onTap: () {
                    _stato = s;
                    _scritto();
                  },
                ),
            ],
          ),
          if (_stato == StatoProgetto.finito && _prima.stato != StatoProgetto.finito)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Prende la data di oggi. Le frasi non lo propongono più, ma le spese restano.',
                style: Stile.testo(13, colore: Sistem.medio),
              ),
            ),
          const SizedBox(height: 16),
          _Campo('Nota', controllo: _nota, lungo: 2000, righe: 4, onScritto: _scritto),
          if (frase != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(frase, style: Stile.testo(14, colore: Sistem.forte)),
              ),
            ),
          Row(
            children: [
              if (p != null) ...[
                Premibile(
                  onTap: _lavoro ? null : _elimina,
                  etichetta: 'Elimina il progetto',
                  bordo: Sistem.bordoForte,
                  child: const SizedBox.square(dimension: 54, child: Center(child: Icona(Icone.cestino, lato: 22))),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Pulsante(
                  _lavoro
                      ? 'Un attimo…'
                      : p == null
                      ? 'Crea il progetto'
                      : 'Salva le modifiche',
                  alto: 56,
                  onTap: _lavoro || senzaNome || !_cambiato ? null : _salva,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo(
    this.nome, {
    required this.controllo,
    required this.lungo,
    required this.onScritto,
    this.onInvio,
    this.suggerimento,
    this.autofocus = false,
    this.righe = 1,
    this.tastiera,
    this.maiuscole = TextCapitalization.none,
  });

  final String nome;
  final TextEditingController controllo;

  /// Quanti caratteri tiene il server.
  final int lungo;
  final VoidCallback onScritto;
  final ValueChanged<String>? onInvio;
  final String? suggerimento;
  final bool autofocus;
  final int righe;
  final TextInputType? tastiera;
  final TextCapitalization maiuscole;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(nome, style: Stile.testo(14, colore: Sistem.medio)),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: nome,
          child: TextField(
            controller: controllo,
            autofocus: autofocus,
            style: Stile.testo(16, colore: Sistem.forte),
            keyboardType: righe > 1 ? TextInputType.multiline : tastiera,
            minLines: righe > 1 ? 2 : 1,
            maxLines: righe,
            textCapitalization: maiuscole,
            textInputAction: righe > 1 ? TextInputAction.newline : TextInputAction.next,
            autocorrect: righe > 1,
            inputFormatters: [LengthLimitingTextInputFormatter(lungo)],
            decoration: InputDecoration(hintText: suggerimento),
            onChanged: (_) => onScritto(),
            onSubmitted: onInvio,
          ),
        ),
      ],
    ),
  );
}
