import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../garanzie/resa.dart';
import '../mese/riquadri.dart';
import '../spese/avvio.dart';
import '../spese/spesa.dart' show nuovoId;
import 'conti.dart';
import 'parti_scontrino.dart';
import 'scatto.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Lo scontrino che il negozio dà quando si rende qualcosa, fotografato: in alto quello originale, sotto che cosa si è reso. Di
/// solito l'originale si trova da solo, e resta solo da confermare. Se no questa stessa pagina chiede quello che manca.
class ResoPage extends ConsumerStatefulWidget {
  const ResoPage(
    this.foglio, {
    super.key,
    required this.cestino,
    this.errore,
    required this.onNonLoE,
    required this.onScarta,
  });

  final Scontrino foglio;
  final Widget cestino;

  /// Perché non è riuscito quello che si è toccato, o null.
  final String? errore;

  /// Non è un reso: lo si controlla come un acquisto.
  final VoidCallback? onNonLoE;
  final VoidCallback? onScarta;

  @override
  ConsumerState<ResoPage> createState() => _ResoPageState();
}

class _ResoPageState extends ConsumerState<ResoPage> {
  /// Quello scelto a mano; e vero se si è detto che quello proposto non è lui, o che non è nessuno di questi.
  String? _scelto;
  bool _unAltro = false, _nessuno = false;

  bool _lavoro = false;
  String? _errore;

  /// L'id del rimborso che nascerà: sempre lo stesso se si riprova, così non entra due volte.
  final _rimborso = nuovoId();

  Scontrino get _foglio => widget.foglio;
  Reso get _reso => _foglio.reso!;
  int get _importo => _foglio.totale ?? somma(_foglio.articoli);

  /// Lo scontrino originale: quello scelto, o quello di cui si è sicuri.
  Acquisto? get _suo => _nessuno
      ? null
      : _reso.acquisti.where((a) => _scelto != null ? a.id == _scelto : !_unAltro && a.sicuro).firstOrNull;

  Future<bool> _fai(Future<void> Function() che) async {
    if (_lavoro) return false;
    setState(() {
      _lavoro = true;
      _errore = null;
    });
    try {
      await che();
      return true;
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
      return false;
    } finally {
      if (mounted) setState(() => _lavoro = false);
    }
  }

  /// Segna gli articoli resi sullo scontrino originale, e ci va: da lì in poi c'è solo lui.
  Future<void> _conferma(Acquisto suo) async {
    final router = GoRouter.of(context), messaggero = ScaffoldMessenger.of(context);
    final originale = scontrinoProvider(suo.id);
    if (!await _fai(
          () => ref.read(originale.notifier).rimborsa(_rimborso, quanti: suo.righe, importo: _importo, foglio: _foglio),
        ) ||
        !mounted) {
      return;
    }
    if (ref.read(originale).value case final dopo?) await chiediSeToglierle(context, ref, garanzieRese(ref, dopo));
    avvisa(messaggero, 'Segnato il reso di ${euro(_importo, simbolo: true)}');
    router.pushReplacement('/scontrino/${suo.id}/spesa');
  }

  /// Sullo scontrino originale, a scegliere gli articoli a mano. Tornando indietro si è di nuovo qui; segnato, si resta lì.
  Future<void> _scegliArticoli(String scontrino) async {
    final router = GoRouter.of(context);
    final segnato = await router.push<bool>('/scontrino/$scontrino/spesa?reso=${_foglio.id}');
    if (segnato == true) router.pushReplacement('/scontrino/$scontrino/spesa');
  }

  /// Quello che si è reso era una spesa scritta a mano, o uno scontrino che qui non si riconosce.
  Future<void> _scegliSpesa() async {
    final oggi = ref.read(oggiProvider), avvio = ref.read(avvioProvider).value ?? const Avvio();
    final router = GoRouter.of(context), messaggero = ScaffoldMessenger.of(context);
    final quale = await apriFoglio<SpesaPossibile>(
      context,
      titolo: 'Dove stava quello che hai reso?',
      contenuto: (context) => Scheda(
        righe: [
          for (final s in _reso.spese)
            RigaIcona(
              s.scontrino == null ? Icone.scrivi : Icone.scontrino,
              '${s.descrizione}, ${euro(s.importo, simbolo: true)}',
              sotto: [giornoEMese(s.data, oggi), ?avvio.progetto(s.progetto)?.nome].join(' · '),
              dopo: const Icona(Icone.avanti, lato: 18),
              onTap: () => Navigator.pop(context, s),
            ),
        ],
      ),
    );
    if (quale == null || !mounted) return;
    if (quale.scontrino case final scontrino?) return _scegliArticoli(scontrino);
    final si = await chiedi(
      context,
      domanda: 'Segni qui il reso?',
      spiegazione:
          '${euro(_importo, simbolo: true)} in meno su ${quale.descrizione}, ${ilGiornoEMese(quale.data, oggi)}.',
      si: 'Segnalo',
      no: 'Annulla',
    );
    final foglio = ref.read(scontrinoProvider(_foglio.id).notifier);
    if (!si || !await _fai(() => foglio.segnaSuUnaSpesa(_rimborso, quale, _importo))) return;
    avvisa(messaggero, 'Segnato il reso di ${euro(_importo, simbolo: true)}');
    router.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final s = _foglio, oggi = ref.watch(oggiProvider), suo = _suo;
    final visto = s.controllo('doppione'), altro = visto?.altro;
    final segnatoIn = visto?.esito == Esito.male ? altro : null;
    // Dove è già segnato è un acquisto; se aspettano tutti e due è l'altra foto dello stesso foglio
    final spesa = altro != null && ref.watch(scontrinoProvider(altro)).value?.reso == null;
    void apriAltro() => context.push('/scontrino/$altro${spesa ? '/spesa' : ''}');
    // Pronto per quando si conferma: di lui servono il giorno e le garanzie
    if (segnatoIn == null && suo != null && suo.confermato) ref.watch(scontrinoProvider(suo.id));
    return Pagina(
      titolo: s.nome == null ? 'Reso' : 'Reso a ${s.nome}',
      sottoIlTitolo: 4,
      azioni: [widget.cestino],
      piede: segnatoIn != null
          ? DuePulsanti(
              Pulsante('Apri quello', alto: 56, onTap: apriAltro),
              Pulsante('Scarta questo', alto: 56, primario: false, onTap: widget.onScarta),
            )
          : _piede(suo),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_importo > 0) SuUnaRiga(euro(_importo, simbolo: true), stile: Stile.numeri(40, alto: 1.2)),
                if (s.data != null)
                  Text(giornoEOra(s.data!, s.ora, oggi), style: Stile.testo(14, colore: Sistem.tenue)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (segnatoIn != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Messaggio(titolo: visto!.frase, testo: 'È lo stesso foglio: un reso si segna una volta sola.'),
            )
          else ...[
            if (altro != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${visto!.frase}: guardalo, prima di confermare.',
                      style: Stile.testo(14, colore: Sistem.forte),
                    ),
                    Transform.translate(
                      offset: const Offset(-4, 0),
                      child: Collegamento('Apri quello', onTap: apriAltro),
                    ),
                  ],
                ),
              ),
            FaPosto(
              child: suo != null
                  ? _Originale(
                      suo,
                      foglio: s,
                      scelto: _scelto != null,
                      onTap: () => context.push('/scontrino/${suo.id}${suo.confermato ? '/spesa' : ''}'),
                    )
                  : _reso.acquisti.isNotEmpty && !_nessuno
                  ? _Quale(
                      _reso.acquisti,
                      foglio: s,
                      onScelto: (id) => setState(() => _scelto = id),
                      onNessuno: () => setState(() => _nessuno = true),
                    )
                  : _Manca(
                      _reso,
                      onFotografa: () => scatta(context),
                      onSpesa: _reso.spese.isEmpty ? null : _scegliSpesa,
                    ),
            ),
          ],
          _cheCosa(segnatoIn == null ? suo : null),
          if (s.foto.isNotEmpty) ...[
            const SizedBox(height: 14),
            Scheda(
              righe: [
                RigaIcona(
                  Icone.immagine,
                  'Foto dello scontrino del reso',
                  dopo: const Icona(Icone.avanti, lato: 18),
                  onTap: () => context.push('/scontrino/${s.id}/foto'),
                ),
              ],
            ),
          ],
          if (segnatoIn == null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (suo != null || _nessuno && _reso.acquisti.isNotEmpty)
                  Collegamento(
                    suo != null ? 'È di un altro scontrino' : 'Torna alla scelta',
                    onTap: _lavoro
                        ? null
                        : () => setState(() {
                            _unAltro = true;
                            _nessuno = false;
                            _scelto = null;
                          }),
                  ),
                Collegamento('Non è un reso', onTap: _lavoro ? null : widget.onNonLoE),
              ],
            ),
        ],
      ),
    );
  }

  /// Gli articoli resi: con i nomi dell'originale se lo si conosce, se no come sono scritti sul reso.
  Widget _cheCosa(Acquisto? suo) {
    final s = _foglio;
    final righe = [
      if (suo != null) ...[
        for (final r in suo.rese)
          _Riga(
            r.descrizione,
            sotto: r.di == 1000 ? null : '${quantita(r.quantita)} di ${quantita(r.di)}',
            importo: r.importo,
          ),
        for (final (nomi, perche) in [
          (suo.nonCiSono, 'Nello scontrino originale non lo trovo'),
          (suo.giaResi, 'Risulta già reso'),
        ])
          for (final nome in nomi)
            _Riga(
              nome,
              sotto: perche,
              importo: s.articoli.where((a) => a.descrizione == nome).firstOrNull?.importo,
              allarme: true,
            ),
      ] else
        for (final a in s.articoli)
          _Riga(a.descrizione, sotto: a.quantita == 1000 ? null : quantita(a.quantita), importo: a.importo),
    ];
    if (righe.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Titoletto(
          righe.length == 1 ? 'Hai reso un articolo' : 'Hai reso ${righe.length} articoli',
          sopra: 14,
          azione: suo != null && suo.confermato ? 'Correggi' : null,
          onAzione: suo == null || _lavoro ? null : () => _scegliArticoli(suo.id),
        ),
        Scheda(righe: righe),
      ],
    );
  }

  Widget _piede(Acquisto? suo) {
    // Confermato l'acquisto si rilegge: finché non arriva, qui c'è ancora scritto che aspetta
    final rilegge = ref.watch(scontrinoProvider(_foglio.id)).isLoading;
    final progetto = ref.watch(avvioProvider).value?.progetto(suo?.progetto);
    final tutti = suo != null && suo.rese.isNotEmpty && suo.nonCiSono.isEmpty && suo.giaResi.isEmpty && _importo > 0;
    final (scritta, fai) = switch (suo) {
      null => ('Scegli lo scontrino originale', null),
      Acquisto(confermato: false) => ('Prima conferma quello', () => context.push('/scontrino/${suo.id}')),
      _ when tutti => (_lavoro ? 'Confermo…' : 'Conferma il reso', () => _conferma(suo)),
      // Qualcosa non torna: gli articoli si guardano sull'originale, con quelli riconosciuti già scelti
      _ => (suo.rese.isEmpty ? 'Scegli gli articoli' : 'Controlla gli articoli', () => _scegliArticoli(suo.id)),
    };
    final manca = suo == null && (_nessuno || _reso.acquisti.isEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FraseInFondo(
          _errore ??
              widget.errore ??
              (manca
                  ? 'Il reso aspetta qui, non si perde'
                  : tutti && progetto != null
                  ? '${progetto.nome} scende da ${euro(progetto.speso, simbolo: true)} '
                        'a ${euro(progetto.speso - _importo, simbolo: true)}'
                  : null),
          allarme: (_errore ?? widget.errore) != null,
        ),
        if (!manca) Pulsante(scritta, alto: 56, onTap: _lavoro || rilegge ? null : fai),
      ],
    );
  }
}

/// «10 gennaio, € 84,30», con il negozio davanti se sul reso si chiama in un altro modo.
String _qualeScontrino(Acquisto a, Scontrino foglio, DateTime oggi) => [
  if (a.nome != null && a.nome!.toLowerCase() != foglio.nome?.toLowerCase()) a.nome!,
  if (a.data != null) giornoEMese(a.data!, oggi),
  if (a.totale != null) euro(a.totale!, simbolo: true),
].join(', ');

/// Lo scontrino originale, e perché è lui. Toccandolo si apre.
class _Originale extends ConsumerWidget {
  const _Originale(this.acquisto, {required this.foglio, required this.scelto, required this.onTap});

  final Acquisto acquisto;
  final Scontrino foglio;

  /// Vero se l'ha scelto chi guarda.
  final bool scelto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = acquisto;
    final perche = !a.confermato
        ? 'Aspetta ancora di essere confermato'
        : scelto
        ? "L'hai scelto tu"
        : switch (a.perChe) {
            PerChe.numero => 'È lui: il suo numero è stampato sul reso',
            PerChe.scelto => 'È quello da cui sei partito',
            PerChe.articoli when foglio.reso!.dataOriginale == a.data => 'È lui: il giorno e gli articoli sono quelli',
            PerChe.articoli => 'È lui: è il solo con questi articoli',
            null => 'Sul reso c\'è il suo numero',
          };
    return Premibile(
      onTap: onTap,
      fondo: Sistem.riquadro,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Scontrino originale', style: Stile.testo(13, colore: Sistem.medio)),
                  Text(
                    _qualeScontrino(a, foglio, ref.watch(oggiProvider)),
                    style: Stile.titolo(18).copyWith(height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Icona(
                          a.confermato ? Icone.fatto : Icone.manca,
                          lato: 18,
                          colore: a.confermato ? Sistem.muschio : Sistem.medio,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(perche, style: Stile.testo(14))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const Icona(Icone.avanti),
          ],
        ),
      ),
    );
  }
}

/// Possono essere in più d'uno: si chiede quale.
class _Quale extends ConsumerWidget {
  const _Quale(this.acquisti, {required this.foglio, required this.onScelto, required this.onNessuno});

  final List<Acquisto> acquisti;
  final Scontrino foglio;
  final ValueChanged<String> onScelto;
  final VoidCallback onNessuno;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Riquadro(
    margini: const EdgeInsets.fromLTRB(0, 16, 0, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Di quale scontrino è?', style: Stile.titolo(18).copyWith(height: 1.35)),
        ),
        const SizedBox(height: 10),
        for (final a in acquisti) ...[
          const SizedBox(height: 1, child: ColoredBox(color: Sistem.n700)),
          Premibile(
            onTap: () => onScelto(a.id),
            raggio: 0,
            anelloDentro: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Sistem.medio, width: 1.5),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DueRighe(
                      _qualeScontrino(a, foglio, ref.watch(oggiProvider)),
                      [_quanti(a), if (a.ora != null) 'ore ${a.ora}'].join(' · '),
                      colore: Sistem.medio,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 1, child: ColoredBox(color: Sistem.n700)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Collegamento('Nessuno di questi', onTap: onNessuno),
          ),
        ),
      ],
    ),
  );

  /// Quanti degli articoli resi ci sono: è quello che aiuta a scegliere.
  static String _quanti(Acquisto a) {
    final ci = a.rese.length, tutti = ci + a.nonCiSono.length + a.giaResi.length;
    return ci == tutti
        ? (tutti == 1 ? "C'è l'articolo che hai reso" : 'Ci sono tutti e $tutti gli articoli')
        : '${ci == 1 ? "C'è 1 articolo" : 'Ci sono $ci articoli'} su $tutti';
  }
}

/// Lo scontrino originale non c'è: quale manca, e come rimediare.
class _Manca extends ConsumerWidget {
  const _Manca(this.reso, {required this.onFotografa, required this.onSpesa});

  final Reso reso;
  final VoidCallback onFotografa;

  /// Null se non c'è nessuna spesa tra cui cercare.
  final VoidCallback? onSpesa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oggi = ref.watch(oggiProvider), r = reso;
    final quale = [
      if (r.dataOriginale != null) 'è ${_del(r.dataOriginale!, oggi)}',
      if (r.cassaOriginale != null)
        'cassa ${r.cassaOriginale}'
      else if (r.numeroOriginale != null)
        'numero ${r.numeroOriginale}',
    ].join(', ');
    return Riquadro(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Lo scontrino originale non c'è", style: Stile.titolo(18).copyWith(height: 1.35)),
          const SizedBox(height: 2),
          Text(
            '${quale.isEmpty ? '' : "Sul reso c'è scritto che $quale. "}Fotografalo: appena arriva si collega da solo.',
            style: Stile.testo(14, colore: Sistem.medio),
          ),
          const SizedBox(height: 14),
          Pulsante("Fotografa l'originale", icona: Icone.foto, onTap: onFotografa),
          if (onSpesa != null) ...[
            const SizedBox(height: 4),
            Center(child: Collegamento("L'avevo scritto a mano: scelgo la spesa", onTap: onSpesa)),
          ],
        ],
      ),
    );
  }

  /// «del 10 gennaio», «dell'8 gennaio»
  static String _del(DateTime d, DateTime oggi) {
    final il = ilGiornoEMese(d, oggi);
    return il.startsWith("l'") ? 'del$il' : 'del ${il.substring(3)}';
  }
}

class _Riga extends StatelessWidget {
  const _Riga(this.nome, {this.sotto, this.importo, this.allarme = false});

  final String nome;
  final String? sotto;
  final int? importo;
  final bool allarme;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 50),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Row(
      children: [
        if (allarme) ...[const Icona(Icone.manca, lato: 18, colore: Sistem.medio), const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(nome, style: Stile.testo(14)),
              if (sotto != null) Text(sotto!, style: Stile.testo(13, colore: allarme ? Sistem.medio : Sistem.tenue)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (importo != null) Text(euro(importo!), style: Stile.numeri(14)),
      ],
    ),
  );
}
