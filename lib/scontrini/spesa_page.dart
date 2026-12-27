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
import '../mese/riquadri.dart';
import '../spese/avvio.dart';
import '../spese/fogli.dart';
import '../spese/spesa.dart';
import 'conti.dart';
import 'parti_scontrino.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Uno scontrino confermato: quanto è costato davvero, fino a quando si può rendere, e che cosa si è già reso.
class SpesaPage extends ConsumerStatefulWidget {
  const SpesaPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<SpesaPage> createState() => _SpesaPageState();
}

class _SpesaPageState extends ConsumerState<SpesaPage> {
  /// Quanti pezzi di ogni riga si stanno rendendo, in millesimi. Null: non si sta rendendo niente.
  Map<int, int>? _scelti;

  /// L'importo scritto a mano, se è diverso da quello che fanno i prezzi.
  int? _importo;

  /// L'id del rimborso che nascerà: sempre lo stesso se si riprova, così non entra due volte.
  String _rimborso = nuovoId();

  bool _lavoro = false;
  String? _errore;

  /// Quanto è appena tornato indietro.
  int? _resi;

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

  void _annulla() => setState(() {
    _scelti = null;
    _importo = null;
    _errore = null;
  });

  /// Cambiando gli articoli si torna all'importo che fanno i prezzi.
  void _scegli(Articolo a, int? quanti) => setState(() {
    quanti == null ? _scelti!.remove(a.riga) : _scelti![a.riga] = quanti;
    _importo = null;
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
    if (!await _fai(() => _scontrino.rimborsa(_rimborso, quanti: quanti, importo: importo)) || !mounted) return;
    setState(() {
      _scelti = null;
      _importo = null;
      _rimborso = nuovoId();
      _resi = importo;
    });
  }

  /// Senza articoli non c'è da scegliere: si dice solo quanto è tornato indietro.
  Future<void> _soloImporto(Scontrino s) async {
    final importo = await chiediImporto(context, s.netto);
    if (importo != null && mounted) await _segna(s, const {}, importo);
  }

  Future<void> _togliRimborso(Spesa r) async {
    final messaggero = ScaffoldMessenger.of(context), quanto = euro(-r.importo, simbolo: true);
    final si = await chiedi(
      context,
      domanda: 'Togli questo rimborso?',
      spiegazione: '$quanto, ${quando(r.data, ref.read(oggiProvider))}. Gli articoli tornano da rendere.',
      si: 'Toglilo',
      no: 'Lascialo',
    );
    if (!si || !mounted || !await _fai(() => _scontrino.togliRimborso(r.id)) || !mounted) return;
    setState(() => _resi = null);
    avvisa(messaggero, 'Tolto il rimborso di $quanto');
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
    final avvio = ref.watch(avvioProvider).value ?? const Avvio(), oggi = ref.watch(oggiProvider);
    final rendendo = _scelti != null, piene = s.spesePiene.toList();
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
      corpo: Column(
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
          _Reso(
            s,
            oggi: oggi,
            rendendo: rendendo,
            onCassa: () => context.push('/scontrino/$_id/cassa'),
            onRendo: _lavoro ? null : () => rendendo ? _annulla() : _comincia(s),
            onRicorda: _lavoro ? null : (si) => _fai(() => _scontrino.chiudiReso(!si)),
          ),
          if (s.articoli.isNotEmpty) ...[
            Titoletto(rendendo ? 'Che cosa hai reso?' : quantiArticoli(s.articoli.length), sopra: 14),
            Scheda(
              righe: [
                for (final a in s.articoli)
                  _Articolo(
                    a,
                    parte: piene.length > 1 ? avvio.progetto(piene[a.parte].progetto)?.nome ?? 'Nessun progetto' : null,
                    rendendo: rendendo,
                    scelti: _scelti?[a.riga],
                    onScelti: (quanti) => _scegli(a, quanti),
                  ),
              ],
            ),
          ],
          if (!rendendo) ...[
            if (s.rimborsi.isNotEmpty) ...[
              const Titoletto('Rimborsi', sopra: 14),
              Scheda(
                righe: [
                  for (final r in s.rimborsi)
                    _Rimborso(
                      r,
                      dove: piene.length > 1 ? avvio.progetto(r.progetto)?.nome : null,
                      oggi: oggi,
                      onTogli: _lavoro ? null : () => _togliRimborso(r),
                    ),
                ],
              ),
            ],
            if (s.foto.isNotEmpty || s.detrazione || s.nota.isNotEmpty) ...[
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
                ],
              ),
            ],
          ],
        ],
      ),
    );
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
          if (s.rimborsi.isNotEmpty)
            Text(
              'Era ${euro(s.totale ?? 0, simbolo: true)}, meno i rimborsi',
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

// ---------------------------------------------------------------------- il reso

class _Reso extends StatelessWidget {
  const _Reso(
    this.scontrino, {
    required this.oggi,
    required this.rendendo,
    required this.onCassa,
    required this.onRendo,
    required this.onRicorda,
  });

  final Scontrino scontrino;
  final DateTime oggi;
  final bool rendendo;
  final VoidCallback onCassa;
  final VoidCallback? onRendo;
  final ValueChanged<bool>? onRicorda;

  @override
  Widget build(BuildContext context) {
    final s = scontrino, entro = s.resoEntro, giorni = entro == null ? null : giorniTra(oggi, entro);
    final aperto = giorni != null && giorni >= 0;
    final tuttoReso = s.netto <= 0 || s.articoli.isNotEmpty && s.articoli.every((a) => a.restano == 0);
    final (String sopra, String? grande) = tuttoReso
        ? ('Hai reso tutto', null)
        : giorni == null
        ? ('Nessun limite segnato per il reso', null)
        : giorni < 0
        ? ('Il reso era possibile fino ${alGiorno(entro!, oggi)}', null)
        : _dalGiorno(alGiorno(entro!, oggi));
    final lascia = aperto && !tuttoReso && !rendendo;
    return Riquadro(
      // La riga da toccare ha già il suo spazio
      margini: EdgeInsets.fromLTRB(16, 16, 16, lascia ? 2 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sopra, style: Stile.nome(14)),
                      if (grande != null) Text(grande, style: Stile.titolo(22).copyWith(height: 1.5)),
                    ],
                  ),
                ),
                if (aperto && !tuttoReso && giorni > 0) ...[
                  const SizedBox(width: 12),
                  Text.rich(
                    TextSpan(
                      text: '$giorni',
                      style: Stile.numeri(28),
                      children: [
                        TextSpan(
                          text: giorni == 1 ? ' giorno' : ' giorni',
                          style: Stile.testo(13, colore: Sistem.medio),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (tuttoReso && !rendendo)
            Pulsante('Mostra alla cassa', primario: false, onTap: onCassa)
          else
            DuePulsanti(
              Pulsante('Mostra alla cassa', stretto: true, onTap: onCassa),
              Pulsante(rendendo ? 'Annulla' : 'Ho reso qualcosa', stretto: true, primario: false, onTap: onRendo),
            ),
          if (lascia)
            Center(
              child: Premibile(
                onTap: onRicorda == null ? null : () => onRicorda!(s.resoChiuso),
                raggio: 6,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  child: Text.rich(
                    TextSpan(
                      text: s.resoChiuso ? 'Non te lo ricordo più. ' : null,
                      children: [
                        TextSpan(
                          text: s.resoChiuso ? 'Ricordamelo' : 'Lascia stare',
                          style: const TextStyle(
                            color: Sistem.forte,
                            decoration: TextDecoration.underline,
                            decorationColor: Sistem.bordoForte,
                          ),
                        ),
                        if (!s.resoChiuso) const TextSpan(text: ', non ricordarmelo'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: Stile.testo(13, colore: Sistem.medio),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// «al 15 febbraio», «all'8 febbraio», «a domani»: il giorno va in grande, quello che lo precede no.
(String, String) _dalGiorno(String finoA) {
  final m = RegExp(r"^(all'|al|a) ?(.+)$").firstMatch(finoA)!;
  return ('Puoi rendere fino ${m[1]}', m[2]!);
}

// ---------------------------------------------------------------------- gli articoli

class _Articolo extends StatelessWidget {
  const _Articolo(
    this.articolo, {
    required this.parte,
    required this.rendendo,
    required this.scelti,
    required this.onScelti,
  });

  final Articolo articolo;

  /// Il progetto in cui sta, se lo scontrino è diviso.
  final String? parte;
  final bool rendendo;

  /// Quanti se ne stanno rendendo, o null.
  final int? scelti;
  final ValueChanged<int?> onScelti;

  @override
  Widget build(BuildContext context) {
    final a = articolo, scelto = scelti != null, reso = a.restano == 0 && a.resi > 0;
    final stile = Stile.testo(14, colore: reso ? Sistem.tenue : Sistem.testo);
    TextStyle barrato(TextStyle s) =>
        reso ? s.copyWith(decoration: TextDecoration.lineThrough, decorationColor: Sistem.tenue) : s;
    final sotto = [?parte, if (a.resi > 0 && !reso) 'resi ${quantita(a.resi)} di ${quantita(a.quantita)}'].join(' · ');
    final riga = Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          if (rendendo) ...[_Casella(piena: scelto, spenta: a.restano == 0), const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  a.quantita == 1000 ? a.descrizione : '${a.descrizione} (${quantita(a.quantita)})',
                  semanticsLabel: reso ? '${a.descrizione}, reso' : null,
                  style: barrato(stile),
                ),
                if (sotto.isNotEmpty) Text(sotto, style: Stile.testo(13, colore: Sistem.tenue)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(euro(a.importo), style: barrato(Stile.numeri(14, colore: reso ? Sistem.tenue : Sistem.testo))),
        ],
      ),
    );
    if (!rendendo || a.restano == 0) return riga;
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

class _Casella extends StatelessWidget {
  const _Casella({required this.piena, required this.spenta});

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

// ---------------------------------------------------------------------- i rimborsi

class _Rimborso extends StatelessWidget {
  const _Rimborso(this.spesa, {required this.dove, required this.oggi, required this.onTogli});

  final Spesa spesa;
  final String? dove;
  final DateTime oggi;
  final VoidCallback? onTogli;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 0, 4),
    child: Row(
      children: [
        const Icona(Icone.reso, lato: 18),
        const SizedBox(width: 12),
        Expanded(child: DueRighe('Rimborso', [maiuscola(quando(spesa.data, oggi)), ?dove].join(' · '))),
        const SizedBox(width: 12),
        Text(euro(spesa.importo), style: Stile.numeri(14)),
        PulsanteIcona(
          Icone.cestino,
          etichetta: 'Togli il rimborso di ${euro(-spesa.importo, simbolo: true)}',
          lato: 18,
          onTap: onTogli,
        ),
      ],
    ),
  );
}
