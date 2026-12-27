import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../accesso/sessione.dart';
import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../progetti/progetto.dart';
import '../spese/avvio.dart';
import '../spese/cornice.dart';
import '../spese/fogli.dart';
import '../spese/spesa.dart';
import 'bozza_voce.dart';
import 'fogli_voce.dart';
import 'frasi.dart';
import 'ricorrente.dart';
import 'ricorrenti.dart';

/// Una voce ricorrente nuova, o da cambiare se c'è [id].
class VocePage extends ConsumerStatefulWidget {
  const VocePage({super.key, this.id});

  final String? id;

  @override
  ConsumerState<VocePage> createState() => _VocePageState();
}

class _VocePageState extends ConsumerState<VocePage> {
  /// Com'era quando si è aperta la pagina. Resta quella anche dopo aver salvato o chiuso, mentre la pagina se ne va.
  Ricorrente? _voce;

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    if (id == null) return const _Modulo(null);
    final vista = ref.watch(ricorrentiProvider);
    _voce ??= vista.value?.dati.voce(id);
    if (_voce case final voce?) return _Modulo(voce);
    return Cornice(
      titolo: 'La voce',
      corpo: switch (vista) {
        AsyncValue(hasValue: true) => Messaggio(
          titolo: "Questa voce non c'è più",
          testo: 'È stata eliminata.',
          azione: 'Torna alle ricorrenti',
          onAzione: () => context.go('/ricorrenti'),
        ),
        AsyncError(:final error) => Messaggio(
          titolo: 'La voce non arriva',
          testo: fraseErrore(error),
          azione: 'Riprova',
          onAzione: () => ref.read(ricorrentiProvider.notifier).aggiorna(),
        ),
        _ => Text('Cerco la voce…', style: Stile.testo(14, colore: Sistem.tenue)),
      },
    );
  }
}

/// Chiamata prima di lasciare la pagina, comunque succeda. Vero se si può andare: quello che è scritto non si perde mai
/// senza chiederlo.
Future<bool> lasciaVoce(BuildContext context) async {
  final app = ProviderScope.containerOf(context, listen: false);
  final bozza = app.read(bozzaVoceProvider), notifier = app.read(bozzaVoceProvider.notifier);
  // Se è l'accesso a essere scaduto non si chiede niente: la bozza resta, e si ritrova dopo essere rientrati
  if (app.read(sessioneProvider).value != null) {
    if (notifier.inDomanda) return false;
    if (bozza.piena) {
      notifier.inDomanda = true;
      final nuova = bozza.voce == null;
      final via = await chiedi(
        context,
        domanda: nuova ? 'Butti via quello che hai scritto?' : 'Lasci perdere le modifiche?',
        spiegazione: nuova ? 'La voce non è ancora salvata.' : "La voce resta com'era.",
        si: nuova ? 'Butta via' : 'Lascia perdere',
        no: nuova ? 'Continua a scrivere' : 'Continua a cambiarla',
      );
      notifier.inDomanda = false;
      if (!via) return false;
    }
    notifier.svuota();
  }
  // Nella storia del browser la pagina lascia il posto a quella dopo: con «indietro» non si riapre, vuota
  if (context.mounted) Router.neglect(context, () {});
  return true;
}

class _Modulo extends ConsumerStatefulWidget {
  const _Modulo(this.voce);

  /// Null se è nuova.
  final Ricorrente? voce;

  @override
  ConsumerState<_Modulo> createState() => _ModuloState();
}

class _ModuloState extends ConsumerState<_Modulo> {
  /// Sempre lo stesso, anche se si riprova: la voce non entra due volte.
  late final _id = widget.voce?.id ?? nuovoId();
  late final TextEditingController _nome, _importo;
  final _suNome = FocusNode(), _suImporto = FocusNode();
  bool _lavoro = false;
  String? _errore;

  /// Quella appena salvata: la pagina la mostra ancora, mentre se ne va.
  BozzaVoce? _salvata;

  BozzaVoce get _bozza {
    final BozzaVoce b = _salvata ?? ref.read(bozzaVoceProvider);
    return b.voce == widget.voce?.id ? b : BozzaVoce(voce: widget.voce?.id);
  }

  @override
  void initState() {
    super.initState();
    final b = _bozza, importo = widget.voce?.importo;
    _nome = TextEditingController(text: b.nome ?? widget.voce?.nome);
    _importo = TextEditingController(text: b.importo ?? (importo == null ? '' : euro(importo)));
  }

  @override
  void dispose() {
    _nome.dispose();
    _importo.dispose();
    _suNome.dispose();
    _suImporto.dispose();
    super.dispose();
  }

  Ricorrente _valori(BozzaVoce b, {int modificata = 0}) => b.su(
    widget.voce,
    id: _id,
    avvio: ref.read(avvioProvider).value ?? const Avvio(),
    oggi: ref.read(oggiProvider),
    modificata: modificata,
  );

  void _cambia(BozzaVoce nuova) {
    final voce = widget.voce;
    final uguale = voce == null ? nuova.vuota : mapEquals(_corpo(_valori(nuova)), _corpo(voce));
    ref.read(bozzaVoceProvider.notifier).scrivi(nuova.con(piena: !uguale));
    if (_errore != null) setState(() => _errore = null);
  }

  static Map<String, dynamic> _corpo(Ricorrente v) => v.corpo()..remove('modificata');

  /// Che cosa manca per poter salvare, o null.
  String? _manca(BozzaVoce b, Ricorrente v) {
    if (v.nome.isEmpty) return 'Manca il nome';
    if (!v.variabile && v.importo == null) {
      return (b.importo ?? '').trim().isEmpty ? "Manca l'importo" : "L'importo si scrive così: 42,50";
    }
    if (widget.voce == null && b.inizio == null) return 'Manca il giorno della prima volta';
    return null;
  }

  Future<void> _salva() async {
    final b = _bozza, v = _valori(b), oggi = ref.read(oggiProvider);
    if (_lavoro) return;
    if (!_pronta(b, v)) return v.nome.isEmpty ? _suNome.requestFocus() : null;
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    try {
      // Il server tiene la versione più recente: questa deve esserlo anche se l'orologio del telefono è indietro
      final adesso = max(DateTime.now().millisecondsSinceEpoch, (widget.voce?.modificata ?? 0) + 1);
      await ref.read(ricorrentiProvider.notifier).salva(_valori(b, modificata: adesso));
    } catch (e) {
      return _nonRiuscito(e);
    }
    final prossima = prossimaDopo(v, prima: widget.voce, oggi: oggi);
    _finito(
      widget.voce == null ? 'Salvata: ${v.nome}, la prima volta ${ilDi(prossima!, oggi)}' : 'Cambiata: ${v.nome}',
    );
  }

  /// Se ha già registrato delle spese si può solo chiudere: quelle restano, e lei con loro.
  Future<void> _togli() async {
    final voce = widget.voce!, spese = voce.spese;
    final si = await chiedi(
      context,
      domanda: spese > 0 ? 'Chiudi questa voce?' : 'Elimini questa voce?',
      spiegazione: spese > 0
          ? '${voce.nome}: da oggi non si registra più niente. '
                '${spese == 1 ? 'La spesa già registrata resta.' : 'Le $spese spese già registrate restano.'}'
          : '${voce.nome} non ha ancora registrato spese: sparisce del tutto.',
      si: spese > 0 ? 'Chiudila' : 'Eliminala',
      no: 'Lasciala',
    );
    if (!si || !mounted || _lavoro) return;
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    try {
      final chiusa = await ref.read(ricorrentiProvider.notifier).togli(voce);
      _finito('${chiusa ? 'Chiusa' : 'Eliminata'}: ${voce.nome}');
    } catch (e) {
      _nonRiuscito(e);
    }
  }

  void _nonRiuscito(Object errore) {
    if (!mounted) return;
    setState(() {
      _lavoro = false;
      _errore = fraseErrore(errore);
    });
  }

  void _finito(String detto) {
    if (!mounted) return;
    _salvata = _bozza;
    ref.read(bozzaVoceProvider.notifier).svuota();
    avvisa(ScaffoldMessenger.of(context), detto);
    context.canPop() ? context.pop() : context.go('/ricorrenti');
  }

  /// Vero se si può salvare: c'è tutto, qualcosa è cambiato, e almeno una scadenza ci sarà.
  bool _pronta(BozzaVoce b, Ricorrente v) =>
      _manca(b, v) == null && (widget.voce == null ? prossimaDopo(v, oggi: ref.read(oggiProvider)) != null : b.piena);

  @override
  Widget build(BuildContext context) {
    ref
      ..watch(bozzaVoceProvider)
      ..watch(avvioProvider);
    final oggi = ref.watch(oggiProvider);
    final voce = widget.voce, b = _bozza, v = _valori(b), manca = _manca(b, v);
    // Con la tastiera aperta il posto è poco: la frase intera torna quando si chiude
    final stretto = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Cornice(
      titolo: voce == null ? 'Nuova voce' : 'Modifica la voce',
      onSalva: _salva,
      messaggio:
          _errore ??
          (voce == null && b.vuota
              ? 'Affitto, bollette, abbonamenti: quello che torna'
              : manca ?? (stretto ? '' : cheSuccede(v, prima: voce, oggi: oggi))),
      allarme: _errore != null,
      azioni: Row(
        children: [
          if (voce != null && (voce.spese == 0 || !voce.finita)) ...[
            Premibile(
              onTap: _lavoro ? null : _togli,
              etichetta: voce.spese == 0 ? 'Elimina la voce' : 'Chiudi la voce',
              bordo: Sistem.bordoForte,
              child: const SizedBox.square(dimension: 54, child: Center(child: Icona(Icone.cestino, lato: 22))),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Pulsante(
              _lavoro
                  ? 'Salvo…'
                  : voce == null
                  ? 'Salva la voce'
                  : 'Salva le modifiche',
              alto: 56,
              onTap: _pronta(b, v) && !_lavoro ? _salva : null,
            ),
          ),
        ],
      ),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: 'Nome',
            child: TextField(
              controller: _nome,
              focusNode: _suNome,
              autofocus: voce == null,
              style: Stile.testo(19, colore: Sistem.forte),
              textCapitalization: TextCapitalization.sentences,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: v.variabile ? TextInputAction.done : TextInputAction.next,
              inputFormatters: [LengthLimitingTextInputFormatter(120)],
              decoration: InputDecoration(
                hintText: 'Palestra, luce, affitto…',
                hintStyle: Stile.testo(19, colore: Sistem.n500),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15.75),
              ),
              onChanged: (testo) => _cambia(_bozza.con(nome: testo)),
              onSubmitted: (_) => _invio(v.variabile ? null : _suImporto),
            ),
          ),
          FaPosto(child: v.variabile ? const SizedBox(width: double.infinity) : _campoImporto()),
          const SizedBox(height: 12),
          _Scelte([
            Pillola('Sempre uguale', scelta: !v.variabile, onTap: () => _cambia(_bozza.con(variabile: false))),
            Pillola('Cambia ogni volta', scelta: v.variabile, onTap: () => _cambia(_bozza.con(variabile: true))),
          ]),
          const Titoletto('Ogni quanto'),
          _quanto(v.cadenza),
          const SizedBox(height: 16),
          _righe(b, v, oggi),
        ],
      ),
    );
  }

  /// Invio nei campi: al campo dopo, se c'è. Dall'ultimo sul computer si salva, sul telefono si chiude la tastiera.
  void _invio([FocusNode? dopo]) => dopo != null
      ? dopo.requestFocus()
      : invioSalva
      ? _salva()
      : FocusScope.of(context).unfocus();

  Widget _campoImporto() => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Semantics(
      label: 'Importo',
      child: TextField(
        controller: _importo,
        focusNode: _suImporto,
        style: Stile.numeri(19, alto: 1.25),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        autocorrect: false,
        inputFormatters: [LengthLimitingTextInputFormatter(12)],
        decoration: InputDecoration(
          hintText: '0,00',
          hintStyle: Stile.numeri(19, colore: Sistem.n500, alto: 1.25),
          prefixIconConstraints: const BoxConstraints(minHeight: 48),
          prefixIcon: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
            child: Center(
              widthFactor: 1,
              child: ExcludeSemantics(
                child: Text('€', style: Stile.numeri(16, colore: Sistem.tenue)),
              ),
            ),
          ),
        ),
        onChanged: (testo) => _cambia(_bozza.con(importo: testo)),
        onSubmitted: (_) => _invio(),
      ),
    ),
  );

  static const _soliti = [
    Cadenza(1, Unita.settimana),
    Cadenza.mensile,
    Cadenza(2, Unita.mese),
    Cadenza(3, Unita.mese),
    Cadenza(6, Unita.mese),
    Cadenza(1, Unita.anno),
  ];

  Widget _quanto(Cadenza cadenza) {
    final solita = _soliti.contains(cadenza);
    // «mese», «2 mesi»: «ogni» lo dice già il titolo
    String nome(Cadenza c) => ogniQuanto(c).substring('Ogni '.length);
    return _Scelte([
      for (final c in _soliti)
        Pillola(
          maiuscola(nome(c)),
          scelta: c == cadenza,
          onTap: () => _cambia(_bozza.con(cadenza: c)),
        ),
      Pillola(
        solita ? 'Altro' : nome(cadenza),
        scelta: !solita,
        onTap: () async {
          final altra = await chiediCadenza(context, cadenza);
          if (altra != null && mounted) _cambia(_bozza.con(cadenza: altra));
        },
      ),
    ]);
  }

  Widget _righe(BozzaVoce b, Ricorrente v, DateTime oggi) {
    final avvio = ref.read(avvioProvider).value ?? const Avvio();
    final conInizio = widget.voce != null || b.inizio != null;

    Future<void> scelto<T>(Future<T?> domanda, BozzaVoce Function(T risposta) come) async {
      final risposta = await domanda;
      if (risposta != null && mounted) _cambia(come(risposta));
    }

    return Scheda(
      righe: [
        RigaValore(
          'La prima volta',
          conInizio ? _giorno(v.inizio, oggi) : 'Da scegliere',
          icona: Icone.calendario,
          onTap: () => scelto(
            chiediData(context, titolo: 'La prima volta', attuale: v.inizio, oggi: oggi),
            (d) => _bozza.con(inizio: d.$1),
          ),
        ),
        RigaValore(
          'Fino a',
          v.fine == null ? 'Non finisce' : _giorno(v.fine!, oggi),
          icona: Icone.calendario,
          onTap: () => scelto(
            chiediData(
              context,
              titolo: 'Fino a',
              attuale: v.fine ?? (v.inizio.isAfter(oggi) ? v.inizio : oggi),
              oggi: oggi,
              dal: v.inizio,
              senza: 'Non finisce',
            ),
            (d) => _bozza.con(fine: d),
          ),
        ),
        RigaValore(
          'Per disdire',
          comeSiDisdice(v.abbonamento, v.preavviso),
          onTap: () => scelto(
            chiediDisdetta(context, (v.abbonamento, v.preavviso)),
            (scelta) => _bozza.con(abbonamento: scelta),
          ),
        ),
        RigaValore(
          'Categoria',
          avvio.categoria(v.categoria)?.nome ?? 'Da scegliere',
          onTap: () => scelto(
            scegli<String>(
              context,
              titolo: 'Categoria',
              attuale: v.categoria,
              voci: [
                for (final c in avvio.categorie)
                  (valore: c.id, nome: c.nome, nota: null, segno: Icona(Icone.diCategoria(c.icona))),
              ],
            ),
            (scelta) => _bozza.con(categoria: scelta.$1),
          ),
        ),
        RigaValore(
          'Pagato con',
          v.pagamento.nome,
          onTap: () => scelto(
            scegli<Pagamento>(
              context,
              titolo: 'Pagato con',
              attuale: v.pagamento,
              voci: [for (final p in Pagamento.values) (valore: p, nome: p.nome, nota: null, segno: null)],
            ),
            (scelta) => _bozza.con(pagamento: scelta.$1),
          ),
        ),
        RigaValore(
          'È una spesa',
          v.ambito.nome,
          onTap: () => _cambia(_bozza.con(ambito: v.ambito == Ambito.casa ? Ambito.personale : Ambito.casa)),
        ),
        // Un progetto finito si propone solo se la voce è già sua
        if (avvio.progetti.any((p) => p.stato != StatoProgetto.finito || p.id == v.progetto))
          RigaValore(
            'Progetto',
            avvio.progetto(v.progetto)?.nome ?? 'Nessuno',
            onTap: () => scelto(
              scegli<String?>(
                context,
                titolo: 'Progetto',
                attuale: v.progetto,
                voci: [
                  (valore: null, nome: 'Nessuno', nota: null, segno: null),
                  for (final p in avvio.progetti)
                    if (p.stato != StatoProgetto.finito || p.id == v.progetto)
                      (
                        valore: p.id,
                        nome: p.nome,
                        nota: p.stato == StatoProgetto.inCorso ? null : p.stato.nome,
                        segno: null,
                      ),
                ],
              ),
              (scelta) => _bozza.con(progetto: scelta),
            ),
          ),
      ],
    );
  }
}

/// «oggi, sabato 16 gennaio» non serve: qui conta il giorno del mese. «venerdì 5 febbraio», «giovedì 5 marzo 2026»
String _giorno(DateTime d, DateTime oggi) =>
    '${nomeGiorno(d)} ${d.day} ${mesi[d.month - 1]}${d.year == oggi.year ? '' : ' ${d.year}'}';

/// Le pillole una accanto all'altra, a capo quando non ci stanno.
class _Scelte extends StatelessWidget {
  const _Scelte(this.pillole);

  final List<Widget> pillole;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: pillole);
}
