import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../garanzie/frasi.dart';
import '../garanzie/garanzia.dart' show siConsuma;
import '../garanzie/garanzie.dart';
import '../garanzie/resa.dart';
import '../progetti/pezzi.dart' show nomeDocumento;
import '../ricorrenti/frasi.dart' show alDi;
import '../spese/avvio.dart';
import '../spese/fogli.dart';
import '../spese/spesa.dart';
import 'conti.dart';
import 'parti_scontrino.dart';
import 'scadenze.dart';
import 'scatto.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Uno scontrino confermato: quanto è costato davvero, fino a quando si può rendere, che cosa ne resta e che cosa si è reso.
///
/// Dalla ricerca si apre già sugli articoli che si cercavano, un po' più chiari degli altri. Dallo scontrino di un reso, per
/// correggere gli articoli che ci sono scritti: chiudendosi risponde vero se li si è segnati.
class SpesaPage extends ConsumerStatefulWidget {
  const SpesaPage({super.key, required this.id, this.trovate = const {}, this.cercavi = '', this.reso});

  final String id;

  /// Le righe degli articoli trovati, e le parole con cui li si cercava.
  final Set<int> trovate;
  final String cercavi;

  /// L'id dello scontrino del reso che si sta segnando, o null.
  final String? reso;

  @override
  ConsumerState<SpesaPage> createState() => _SpesaPageState();
}

class _SpesaPageState extends ConsumerState<SpesaPage> {
  /// Quanti pezzi di ogni riga si stanno rendendo, in millesimi. Null: non si sta rendendo niente.
  Map<int, int>? _scelti;

  /// L'importo scritto a mano, se è diverso da quello che fanno i prezzi.
  int? _importo;

  /// Lo scontrino del reso, da quando i suoi articoli si sono proposti e finché non sono segnati.
  Scontrino? _foglio;
  bool _proposti = false;

  /// L'id del rimborso che nascerà: sempre lo stesso se si riprova, così non entra due volte.
  String _rimborso = nuovoId();

  bool _lavoro = false;
  String? _errore;

  /// Quanto è appena tornato indietro.
  int? _resi;

  /// Il primo articolo trovato, o già scelto per il reso. Finché la pagina non è ferma lì non si vede: se no comincerebbe
  /// dall'alto, e poi salterebbe.
  final _trovato = GlobalKey();
  late bool _alPosto = widget.trovate.isEmpty && widget.reso == null;
  int? _primaResa;

  void _vaiAlTrovato() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _alPosto) return;
    if (_trovato.currentContext case final dove?) Scrollable.ensureVisible(dove, alignment: .4);
    setState(() => _alPosto = true);
  });

  String get _id => widget.id;
  ScontrinoNotifier get _scontrino => ref.read(scontrinoProvider(_id).notifier);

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

  /// «Ho reso qualcosa»: di solito il negozio dà uno scontrino, e allora basta fotografarlo. L'originale è questo.
  Future<void> _hoReso(Scontrino s) async {
    final pagina = context;
    final aMano = await apriFoglio<bool>(
      context,
      titolo: 'Ho reso qualcosa',
      contenuto: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Fotografa lo scontrino che ti hanno dato: gli articoli li legge da lì.',
            style: Stile.testo(14, colore: Sistem.medio),
          ),
          const SizedBox(height: 16),
          Pulsante(
            'Fotografa lo scontrino del reso',
            icona: Icone.foto,
            alto: 56,
            // Nello stesso tocco: se no iPhone non apre la fotocamera
            onTap: () {
              Navigator.pop(context);
              scatta(pagina, originale: s.id);
            },
          ),
          const SizedBox(height: 8),
          Pulsante(
            s.articoli.isEmpty ? "Non ce l'ho, scrivo l'importo" : "Non ce l'ho, scelgo gli articoli",
            primario: false,
            alto: 56,
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (aMano == true && mounted) _comincia(s);
  }

  void _comincia(Scontrino s) {
    if (s.articoli.isEmpty) {
      _soloImporto(s);
    } else {
      setState(() {
        _scelti = {};
        _importo = null;
        _errore = null;
      });
    }
  }

  void _annulla() {
    // Si veniva dallo scontrino del reso: può essere di un altro acquisto
    if (_foglio != null && context.canPop()) return context.pop(false);
    setState(() {
      _scelti = null;
      _importo = null;
      _errore = null;
      _foglio = null;
    });
  }

  /// Quello che c'è scritto sullo scontrino del reso, già scelto. Va comunque guardato: a leggerlo è stata una macchina.
  void _proponi(Scontrino s, Scontrino foglio) {
    _proposti = true;
    if (foglio.reso == null || foglio.reso!.segnato != null) return; // intanto lo si è segnato
    _foglio = foglio;
    if (s.articoli.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _soloImporto(s);
      });
      return;
    }
    final resi = _acquisto(foglio)?.righe ?? const {};
    _scelti = {
      for (final a in s.articoli)
        if (resi[a.riga] case final quanti? when a.restano > 0) a.riga: min(quanti, a.restano),
    };
    _primaResa = _scelti!.keys.firstOrNull;
    _importo = foglio.totale;
  }

  Acquisto? _acquisto(Scontrino foglio) => foglio.reso?.acquisti.where((a) => a.id == _id).firstOrNull;

  /// Cambiando gli articoli si torna all'importo che fanno i prezzi, o a quello scritto sullo scontrino del reso.
  void _scegli(Articolo a, int? quanti) => setState(() {
    quanti == null ? _scelti!.remove(a.riga) : _scelti![a.riga] = quanti;
    _importo = _foglio?.totale;
    _errore = null;
  });

  int _proposto(Scontrino s) => [
    for (final a in s.articoli)
      if (_scelti?[a.riga] case final quanti?) rimborsoDi(a, quanti),
  ].fold(0, (n, x) => n + x);

  Future<void> _segna(Scontrino s, Map<int, int> quanti, int importo) async {
    if (importo > s.netto) {
      return setState(() => _errore = 'Al massimo ${euro(s.netto, simbolo: true)}: è quello che resta della spesa.');
    }
    final foglio = _foglio, messaggero = ScaffoldMessenger.of(context);
    if (!await _fai(() => _scontrino.rimborsa(_rimborso, quanti: quanti, importo: importo, foglio: foglio)) ||
        !mounted) {
      return;
    }
    setState(() {
      _scelti = null;
      _importo = null;
      _foglio = null;
      _rimborso = nuovoId();
      _resi = importo;
    });
    final dopo = ref.read(scontrinoProvider(_id)).value;
    if (dopo != null) await chiediSeToglierle(context, ref, garanzieRese(ref, dopo));
    if (foglio == null || !mounted || !context.canPop()) return;
    avvisa(messaggero, 'Segnato il reso di ${euro(importo, simbolo: true)}');
    context.pop(true);
  }

  /// Senza articoli non c'è da scegliere: si dice solo quanto è tornato indietro.
  Future<void> _soloImporto(Scontrino s) async {
    final importo = await chiediImporto(context, _foglio?.totale ?? s.netto);
    if (importo != null && mounted) await _segna(s, const {}, importo);
  }

  /// Un reso da vicino: che cosa è tornato indietro, la foto del suo scontrino, e come disfarlo.
  Future<void> _apriReso(Scontrino s, ResoFatto reso) async {
    final oggi = ref.read(oggiProvider), quando = ilGiornoEMese(reso.data, oggi);
    final togli = await apriFoglio<bool>(
      context,
      titolo: 'Reso $quando',
      contenuto: (sopra) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SuUnaRiga(euro(reso.importo, simbolo: true), stile: Stile.numeri(34, alto: 1.25)),
          const SizedBox(height: 14),
          if (reso.righe.isNotEmpty) ...[
            Scheda(
              righe: [
                for (final a in s.articoli)
                  if (reso.righe[a.riga] case final quanti?) _Articolo(a, quanti: quanti),
              ],
            ),
            const SizedBox(height: 14),
          ],
          for (final (i, foto) in reso.foto.indexed) ...[
            Pulsante(
              i == 0 ? 'Vedi lo scontrino del reso' : 'Vedi il pezzo ${i + 1}',
              primario: i == 0,
              onTap: () {
                Navigator.pop(sopra);
                context.push('/scontrino/$_id/file/$foto');
              },
            ),
            const SizedBox(height: 8),
          ],
          Pulsante('Togli il reso', primario: false, onTap: () => Navigator.pop(sopra, true)),
        ],
      ),
    );
    if (togli != true || !mounted) return;
    final messaggero = ScaffoldMessenger.of(context), quanto = euro(reso.importo, simbolo: true);
    final si = await chiedi(
      context,
      domanda: 'Togli questo reso?',
      spiegazione:
          '$quanto, $quando. ${reso.righe.isEmpty ? '' : 'Gli articoli tornano tra quelli che ti restano. '}'
          '${reso.foto.isEmpty ? '' : 'Il suo scontrino torna in «Ti aspettano».'}',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (!si || !mounted || !await _fai(() => _scontrino.togliReso(reso)) || !mounted) return;
    setState(() => _resi = null);
    avvisa(messaggero, 'Tolto il reso di $quanto');
  }

  @override
  Widget build(BuildContext context) {
    final letto = ref.watch(scontrinoProvider(_id)), s = letto.daMostrare;
    if (s == null || s.stato != StatoScontrino.confermato) {
      return Pagina(
        titolo: 'Scontrino',
        corpo: s == null
            ? letto.hasError
                  ? Messaggio(
                      titolo: 'Lo scontrino non arriva',
                      testo: fraseErrore(letto.error),
                      azione: 'Riprova',
                      onAzione: () => ref.invalidate(scontrinoProvider(_id)),
                    )
                  : Text('Prendo lo scontrino…', style: Stile.testo(14, colore: Sistem.tenue))
            : s.stato == StatoScontrino.scartato
            ? Messaggio(
                titolo: "Questo scontrino non c'è più",
                testo: 'È stato scartato.',
                azione: 'Torna al mese',
                onAzione: () => context.go('/'),
              )
            : Messaggio(
                titolo: 'Non è ancora confermato',
                testo: 'Diventa una spesa quando lo controlli e lo confermi.',
                azione: 'Controlla',
                onAzione: () => context.pushReplacement('/scontrino/$_id'),
              ),
      );
    }
    if (widget.reso case final reso? when !_proposti) {
      final foglio = ref.watch(scontrinoProvider(reso));
      if (foglio.daMostrare case final arrivato?) _proponi(s, arrivato);
      _proposti = _proposti || foglio.hasError; // senza il foglio si sceglie da soli
    }
    final avvio = ref.watch(avvioProvider).value ?? const Avvio(), oggi = ref.watch(oggiProvider);
    final rendendo = _scelti != null, piene = s.spesePiene.toList();
    final tenute = ref.watch(garanzieDiProvider((scontrino: _id, spesa: null)));
    // Di quello che si consuma non si tiene la garanzia; se qualcuno l'ha tenuta lo stesso, si vede
    final siGarantisce = tenute.isNotEmpty || !siConsuma.contains(piene.firstOrNull?.categoria ?? s.categoria);
    final primo = s.articoli.where((a) => widget.trovate.contains(a.riga) || a.riga == _primaResa).firstOrNull;
    final parti = piene.length < 2
        ? const <String>[]
        : [for (final x in piene) avvio.progetto(x.progetto)?.nome ?? 'Nessun progetto'];
    // La foto del reso è con lui, nella storia qui sopra
    final documenti = [
      for (final d in s.documenti)
        if (!s.resi.any((r) => r.foto.contains(d.id))) d,
    ];
    if (!_alPosto && (widget.reso == null || _proposti)) _vaiAlTrovato();
    return Pagina(
      titolo: s.nome ?? 'Scontrino',
      sottoIlTitolo: 4,
      azioni: [
        PulsanteIcona(
          Icone.matita,
          etichetta: 'Correggi',
          onTap: _lavoro ? null : () => context.push('/scontrino/$_id'),
        ),
      ],
      piede: rendendo ? _segnaIlRimborso(s) : _aChePunto(piene, avvio),
      corpo: Opacity(
        opacity: _alPosto ? 1 : 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (letto.hasError)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Il Raspberry non risponde: questi sono gli ultimi dati visti',
                  style: Stile.testo(13, colore: Sistem.medio),
                ),
              ),
            _Quanto(s, piene: piene, avvio: avvio, oggi: oggi),
            const SizedBox(height: 14),
            if (!rendendo && s.resi.isNotEmpty) ...[
              _Storia(s, oggi: oggi, onReso: _lavoro ? null : (r) => _apriReso(s, r)),
              const SizedBox(height: 14),
            ],
            Scadenze(
              s,
              oggi: oggi,
              garanzie: siGarantisce ? tenute : null,
              rendendo: rendendo,
              onCassa: () => context.push('/scontrino/$_id/cassa'),
              onRendo: _lavoro ? null : () => rendendo ? _annulla() : _hoReso(s),
              onRicorda: _lavoro ? null : (si) => _fai(() => _scontrino.chiudiReso(!si)),
            ),
            if (s.articoli.isNotEmpty)
              ...rendendo ? _daScegliere(s, primo, parti) : _gliArticoli(s, primo, parti, oggi),
            if (!rendendo) ...[
              if (tenute.isNotEmpty) ...[
                Titoletto('Garanzie', sopra: 14, azione: 'Aggiungi', onAzione: () => context.push(nuovaGaranzia(_id))),
                Scheda(
                  righe: [
                    for (final g in tenute)
                      RigaIcona(
                        Icone.scudo,
                        g.nome,
                        sotto: g.finita(oggi) ? fraseFinita(g, oggi) : 'Fino ${alDi(g.finoAl, oggi)}',
                        dopo: const Icona(Icone.avanti, lato: 18),
                        onTap: () => context.push('/garanzie/${g.id}'),
                      ),
                  ],
                ),
              ],
              if (s.foto.isNotEmpty || documenti.isNotEmpty || s.detrazione || s.nota.isNotEmpty) ...[
                const SizedBox(height: 14),
                Scheda(
                  righe: [
                    if (s.nota.isNotEmpty) RigaIcona(Icone.scrivi, s.nota),
                    if (s.detrazione)
                      RigaIcona(
                        Icone.detrazione,
                        'In detrazione',
                        sotto: s.data == null ? null : 'Tieni la carta fino al 31 dicembre ${s.data!.year + 15}',
                      ),
                    if (s.foto.isNotEmpty)
                      RigaIcona(
                        Icone.immagine,
                        s.foto.length == 1 ? 'Foto dello scontrino' : 'Foto dello scontrino, ${s.foto.length} pezzi',
                        dopo: const Icona(Icone.avanti, lato: 18),
                        onTap: () => context.push('/scontrino/$_id/foto'),
                      ),
                    for (final d in documenti)
                      RigaIcona(
                        d.pdf ? Icone.documento : Icone.immagine,
                        maiuscola(nomeDocumento(d.genere, s.pagamento ?? Pagamento.carta)),
                        sotto: d.nome,
                        dopo: const Icona(Icone.avanti, lato: 18),
                        onTap: () => context.push('/scontrino/$_id/file/${d.id}'),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// Tutti, con la casella per dire quali si sono resi.
  List<Widget> _daScegliere(Scontrino s, Articolo? primo, List<String> parti) => [
    Titoletto('Che cosa hai reso?', sotto: _foglio != null ? _suQuelFoglio(_acquisto(_foglio!)) : null, sopra: 14),
    Scheda(
      righe: [
        for (final a in s.articoli)
          _DaRendere(
            a,
            key: a == primo ? _trovato : null,
            parte: parti.elementAtOrNull(a.parte),
            scelti: _scelti?[a.riga],
            onScelti: (quanti) => _scegli(a, quanti),
          ),
      ],
    ),
  ];

  /// Quelli che restano, e sotto quelli resi, volta per volta. Se di un articolo se n'è reso solo qualcuno, sta da tutte e due le parti.
  List<Widget> _gliArticoli(Scontrino s, Articolo? primo, List<String> parti, DateTime oggi) {
    _Articolo riga(Articolo a, {required int quanti, bool reso = false, bool qui = false}) => _Articolo(
      a,
      key: qui ? _trovato : null,
      quanti: quanti,
      cercavi: widget.trovate.contains(a.riga) ? widget.cercavi : null,
      parte: parti.elementAtOrNull(a.parte),
      reso: reso,
    );
    final resi = s.resi.where((r) => r.righe.isNotEmpty).toList();
    if (resi.isEmpty) {
      return [
        Titoletto(quantiArticoli(s.articoli.length), sopra: 14),
        Scheda(
          righe: [for (final a in s.articoli) riga(a, quanti: a.quantita, qui: a == primo)],
        ),
      ];
    }
    // Lo sconto su tutto lo scontrino non si rende: resta, ma non si conta
    final restano = s.articoli.where((a) => a.restano > 0 || a.importo <= 0).toList();
    final quanti = restano.where((a) => a.importo > 0).length;
    var visto = restano.contains(primo);
    return [
      if (quanti > 0) ...[
        Titoletto(quanti == 1 ? 'Ti resta un articolo' : 'Ti restano $quanti articoli', sopra: 14),
        Scheda(
          righe: [for (final a in restano) riga(a, quanti: a.importo > 0 ? a.restano : a.quantita, qui: a == primo)],
        ),
      ],
      for (final r in resi) ...[
        Titoletto('${r.righe.length == 1 ? 'Reso' : 'Resi'} ${ilGiornoEMese(r.data, oggi)}', sopra: 14),
        Scheda(
          righe: [
            for (final a in s.articoli)
              if (r.righe[a.riga] case final quanti?)
                riga(a, quanti: quanti, reso: true, qui: a == primo && !visto && (visto = true)),
          ],
        ),
      ],
    ];
  }

  /// Da dove vengono gli articoli già scelti, e che cosa di quel foglio qui non si trova.
  static String _suQuelFoglio(Acquisto? a) {
    String quali(List<String> nomi) => nomi.map((n) => '«$n»').join(', ');
    return [
      a == null || a.righe.isEmpty
          ? 'Non riconosco quelli scritti sullo scontrino del reso: scegli tu.'
          : 'Sono quelli scritti sullo scontrino del reso. Per gli altri questo vale ancora.',
      if (a != null && a.giaResi.isNotEmpty)
        '${quali(a.giaResi)}: ${a.giaResi.length == 1 ? 'è già segnato' : 'sono già segnati'}.',
      if (a != null && a.nonCiSono.isNotEmpty) '${quali(a.nonCiSono)}: qui non c\'è.',
    ].join(' ');
  }

  Widget _segnaIlRimborso(Scontrino s) {
    final proposto = _proposto(s), importo = _importo ?? proposto, niente = _scelti!.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FraseInFondo(_errore, allarme: true),
        if (!niente)
          Center(
            child: Premibile(
              onTap: _lavoro
                  ? null
                  : () async {
                      final scritto = await chiediImporto(context, importo);
                      if (scritto != null && mounted && _scelti != null) setState(() => _importo = scritto);
                    },
              raggio: 6,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                alignment: Alignment.center,
                child: Sottolineata(
                  _importo == null || _importo == proposto
                      ? 'Ti hanno reso un altro importo?'
                      : 'Dai prezzi sarebbero ${euro(proposto, simbolo: true)}. Correggi',
                ),
              ),
            ),
          ),
        Pulsante(
          _lavoro
              ? 'Segno il rimborso…'
              : niente
              ? 'Scegli gli articoli'
              : 'Segna il rimborso di ${euro(importo, simbolo: true)}',
          alto: 56,
          onTap: niente || importo <= 0 || _lavoro ? null : () => _segna(s, {..._scelti!}, importo),
        ),
      ],
    );
  }

  /// Che cosa è appena successo, e a che punto sono i progetti di questo scontrino.
  Widget _aChePunto(List<Spesa> piene, Avvio avvio) {
    final progetti = [for (final x in piene) ?avvio.progetto(x.progetto)];
    final frasi = [
      if (_resi case final resi?) 'Resi ${euro(resi, simbolo: true)}.',
      for (final p in progetti)
        _resi != null
            ? '${p.nome} scende a ${euro(p.speso, simbolo: true)}'
            : '${p.nome} è a ${euro(p.speso, simbolo: true)}${p.budget == null ? '' : ' di ${euro(p.budget!)}'}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FraseInFondo(_errore, allarme: true),
        Semantics(
          liveRegion: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Center(
              heightFactor: 1,
              child: Text(
                _resi != null ? frasi.join(' ') : frasi.join('\n'),
                textAlign: TextAlign.center,
                style: Stile.testo(13, colore: Sistem.tenue),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------- quanto

class _Quanto extends StatelessWidget {
  const _Quanto(this.scontrino, {required this.piene, required this.avvio, required this.oggi});

  final Scontrino scontrino;
  final List<Spesa> piene;
  final Avvio avvio;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final s = scontrino, ambito = piene.firstOrNull?.ambito ?? s.ambito;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SuUnaRiga(euro(s.netto, simbolo: true), stile: Stile.numeri(40, alto: 1.2)),
          Text(
            [
              if (s.data != null) giornoEOra(s.data!, s.ora, oggi),
              if (s.pagamento != null) s.pagamento!.nome.toLowerCase(),
            ].join(' · '),
            style: Stile.testo(14, colore: Sistem.tenue),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final x in piene)
                if (avvio.progetto(x.progetto) case final p?)
                  Etichetta(
                    piene.length > 1 ? '${p.nome} ${euro(x.importo)}' : p.nome,
                    icona: Icone.martello,
                    onTap: () => context.go('/progetti/${p.id}'),
                  )
                else if (piene.length > 1)
                  Etichetta('Nessun progetto ${euro(x.importo)}'),
              if (ambito != null) Etichetta(ambito.nome),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------- la storia

/// Comprato, e reso: insieme fanno quanto è costato davvero. Un reso si tocca per vederlo da vicino.
class _Storia extends StatelessWidget {
  const _Storia(this.scontrino, {required this.oggi, required this.onReso});

  final Scontrino scontrino;
  final DateTime oggi;
  final ValueChanged<ResoFatto>? onReso;

  @override
  Widget build(BuildContext context) {
    final s = scontrino;
    // Gli importi stanno in colonna, anche se solo un reso ha la freccia
    Widget quanto(int importo, {bool freccia = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(euro(importo), style: Stile.numeri(14)),
        const SizedBox(width: 12),
        freccia ? const Icona(Icone.avanti, lato: 18) : const SizedBox(width: 18),
      ],
    );
    return Scheda(
      righe: [
        RigaIcona(
          Icone.scontrino,
          'Comprato${s.data == null ? '' : ' ${ilGiornoEMese(s.data!, oggi)}'}',
          dopo: quanto(s.totale ?? 0),
        ),
        for (final r in s.resi)
          RigaIcona(
            Icone.reso,
            'Reso ${ilGiornoEMese(r.data, oggi)}',
            sotto: [
              if (r.righe.isNotEmpty) r.righe.length == 1 ? '1 articolo' : '${r.righe.length} articoli',
              if (r.foto.isNotEmpty) 'con la foto',
            ].join(', ').orNull,
            dopo: quanto(-r.importo, freccia: true),
            onTap: onReso == null ? null : () => onReso!(r),
          ),
      ],
    );
  }
}

extension on String {
  String? get orNull => isEmpty ? null : this;
}

// ---------------------------------------------------------------------- gli articoli

/// Quanto valgono [quanti] pezzi di [a], senza guardare che cosa si è già reso.
int _valgono(Articolo a, int quanti) => quanti == a.quantita ? a.importo : (a.importo * quanti / a.quantita).round();

class _Articolo extends StatelessWidget {
  const _Articolo(
    this.articolo, {
    super.key,
    required this.quanti,
    this.cercavi,
    this.parte,
    this.reso = false,
    this.prima,
    this.sotto,
  });

  final Articolo articolo;

  /// Di quanti pezzi si parla, in millesimi: possono essere solo quelli che restano, o quelli resi.
  final int quanti;

  /// Le parole con cui lo si cercava, se è lui quello trovato.
  final String? cercavi;

  /// Il progetto in cui sta, se lo scontrino è diviso.
  final String? parte;

  /// Vero se è tornato indietro: si vede barrato.
  final bool reso;

  /// Davanti al nome, e sotto: la casella per sceglierlo, e quanti se ne sono già resi.
  final Widget? prima;
  final String? sotto;

  @override
  Widget build(BuildContext context) {
    final a = articolo, trovato = cercavi != null;
    final stile = trovato && !reso ? Stile.nome(14) : Stile.testo(14, colore: reso ? Sistem.tenue : Sistem.testo);
    TextStyle barrato(TextStyle s) =>
        reso ? s.copyWith(decoration: TextDecoration.lineThrough, decorationColor: Sistem.tenue) : s;
    final altro = [?parte, ?sotto].join(' · ');
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: trovato ? 9 : 6),
      color: trovato ? Sistem.riquadro : null,
      child: Row(
        children: [
          if (prima != null) ...[prima!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  quanti == 1000 ? a.descrizione : '${a.descrizione} (${quantita(quanti)})',
                  semanticsLabel: reso ? '${a.descrizione}, reso' : null,
                  style: barrato(stile),
                ),
                if (altro.isNotEmpty)
                  Text(altro, style: Stile.testo(13, colore: trovato ? Sistem.medio : Sistem.tenue)),
                if (trovato && cercavi!.isNotEmpty)
                  Text('Cercavi «$cercavi»', style: Stile.testo(13, colore: Sistem.medio)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(euro(_valgono(a, quanti)), style: barrato(Stile.numeri(14, colore: reso ? Sistem.tenue : Sistem.testo))),
        ],
      ),
    );
  }
}

/// Un articolo che si può dire di aver reso, tutto o in parte.
class _DaRendere extends StatelessWidget {
  const _DaRendere(this.articolo, {super.key, required this.parte, required this.scelti, required this.onScelti});

  final Articolo articolo;
  final String? parte;

  /// Quanti se ne stanno rendendo, o null.
  final int? scelti;
  final ValueChanged<int?> onScelti;

  @override
  Widget build(BuildContext context) {
    final a = articolo, scelto = scelti != null, reso = a.restano == 0 && a.resi > 0;
    final riga = _Articolo(
      a,
      quanti: a.quantita,
      parte: parte,
      reso: reso,
      prima: Casella(piena: scelto, spenta: a.restano == 0),
      sotto: a.resi > 0 && !reso ? 'resi ${quantita(a.resi)} di ${quantita(a.quantita)}' : null,
    );
    if (a.restano == 0) return riga;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Premibile(
          onTap: () => onScelti(scelto ? null : a.restano),
          raggio: 0,
          anelloDentro: true,
          selezionato: scelto,
          child: riga,
        ),
        // Un pezzo solo non si conta; di più, si può averne reso solo qualcuno
        if (scelto && a.restano > 1000)
          Padding(
            padding: const EdgeInsets.fromLTRB(48, 0, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text('Quanti, di ${quantita(a.restano)}', style: Stile.testo(13, colore: Sistem.tenue)),
                ),
                const SizedBox(width: 8),
                Passi(
                  quanti: scelti!,
                  // Di 2,5 metri se ne può rendere anche solo l'ultimo mezzo
                  minimo: a.restano % 1000 == 0 ? 1000 : a.restano % 1000,
                  massimo: a.restano,
                  che: a.descrizione,
                  onCambiato: onScelti,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
