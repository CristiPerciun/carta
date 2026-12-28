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
import '../comune/viste.dart';
import '../mese/riquadri.dart';
import '../profilo/profilo_sheet.dart';
import '../progetti/pezzi.dart';
import 'anni.dart';

/// Quanto si è speso in un anno, e per che cosa. In alto si sceglie l'anno; ogni categoria mostra la sua storia.
class AnnoPage extends ConsumerStatefulWidget {
  const AnnoPage({super.key, this.anno});

  /// Null, o un anno senza spese: l'ultimo.
  final int? anno;

  @override
  ConsumerState<AnnoPage> createState() => _AnnoPageState();
}

class _AnnoPageState extends ConsumerState<AnnoPage> {
  bool _provo = false;

  Future<void> _riprova() async {
    setState(() => _provo = true);
    await ref.read(rileggiAnniProvider)();
    if (mounted) setState(() => _provo = false);
  }

  /// Al posto di questo anno, e non sopra: «indietro» torna al Mese e non li ripercorre tutti.
  void _vai(int anno) => Router.neglect(context, () => context.go('/anno/$anno'));

  @override
  Widget build(BuildContext context) {
    final oggi = ref.watch(oggiProvider), vista = ref.watch(vistaAnniProvider), v = vista.value;
    final piena = v != null && v.anni.isNotEmpty, i = piena ? v.posto(widget.anno) : 0;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Sistem.forte,
        backgroundColor: Sistem.riquadro,
        onRefresh: () => ref.read(rileggiAnniProvider)(),
        child: SingleChildScrollView(
          primary: true,
          physics: const AlwaysScrollableScrollPhysics(),
          child: Colonna(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Testata(
                  titolo: '${piena ? v.anni[i].anno : oggi.year}',
                  sotto: piena ? periodo(v, i, oggi) : '',
                  azioni: [PulsanteIcona(Icone.profilo, etichetta: 'Profilo', onTap: () => apriProfilo(context))],
                  spazio: 6,
                ),
                const Viste(Viste.mese, qui: '/anno'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: piena
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Speso(v, i, oggi: oggi, onAnno: _vai),
                            _Categorie(v, i),
                          ],
                        )
                      : Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: _altrimenti(vista)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Quello che si dice quando non ci sono anni da mostrare.
  Widget _altrimenti(AsyncValue<VistaAnni> vista) => vista.hasError
      ? Messaggio(
          titolo: 'Gli anni non arrivano',
          testo: fraseErrore(vista.error),
          azione: _provo ? 'Provo…' : 'Riprova',
          onAzione: _provo ? null : _riprova,
        )
      : vista.hasValue
      ? Messaggio(
          titolo: 'Ancora nessuna spesa',
          testo: 'Qui vedrai quanto spendi ogni anno, e per che cosa.',
          azione: 'Scrivi la prima',
          onAzione: () => context.push('/nuova'),
        )
      : DopoUnAttimo(
          child: Text('Leggo gli anni…', style: Stile.testo(14, colore: Sistem.tenue)),
        );
}

// ---------------------------------------------------------------------- le frasi

/// «Fino al 27 dicembre», «Da ottobre», «Tutto l'anno»: quanta parte dell'anno c'è.
String periodo(VistaAnni v, int i, DateTime oggi) {
  final da = i == 0 && v.cominciaA != null ? 'da ${mesi[v.cominciaA! - 1]}' : null;
  // [alGiorno] di oggi direbbe «a oggi»: qui serve la data, come la si direbbe una settimana prima
  final fino = v.inCorso(i) ? 'fino ${alGiorno(oggi, piuGiorni(oggi, -7))}' : null;
  return maiuscola([?da, ?fino].join(', ').isEmpty ? "tutto l'anno" : [?da, ?fino].join(', '));
}

/// «312 in più del 2025», «354 in meno del 2025», «come nel 2025»
String fraseDifferenza(int differenza, int prima) {
  final quanto = euroTondi(differenza.abs());
  return quanto == '0' ? 'come nel $prima' : '$quanto in ${differenza > 0 ? 'più' : 'meno'} del $prima';
}

/// «Senza i progetti 18.316 · 1.576 in più del 2025, allo stesso giorno»
String fraseAnno(VistaAnni v, int i) {
  final a = v.anni[i], differenza = v.differenza(i);
  final frasi = [
    if (a.progetti != 0) 'Senza i progetti ${euroTondi(a.senzaProgetti)}',
    if (differenza != null) '${fraseDifferenza(differenza, a.anno - 1)}${v.inCorso(i) ? ', allo stesso giorno' : ''}',
  ];
  return frasi.isEmpty ? 'Nessuna spesa nei progetti' : maiuscola(frasi.join(' · '));
}

// ---------------------------------------------------------------------- quanto, e gli anni

/// Quanto è larga una cifra di [Stile.numeri]: sono tutte uguali.
double _largo(BuildContext context, int cifre, double misura) =>
    cifre * .6 * MediaQuery.textScalerOf(context).scale(misura);

class _Speso extends StatelessWidget {
  const _Speso(this.vista, this.i, {required this.oggi, required this.onAnno});

  final VistaAnni vista;
  final int i;
  final DateTime oggi;
  final ValueChanged<int> onAnno;

  @override
  Widget build(BuildContext context) => Riquadro(
    margini: const EdgeInsets.fromLTRB(16, 16, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Alto come l'anno che ha più da dire: passando da uno all'altro le colonne non si spostano sotto il dito
        IndexedStack(
          index: i,
          children: [
            for (final (j, a) in vista.anni.indexed)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Speso nel ${a.anno}', style: Stile.nome(14)),
                  SuUnaRiga('€\u00A0${euroTondi(a.totale)}', stile: Stile.numeri(34, alto: 1.25)),
                  Text(fraseAnno(vista, j), style: Stile.testo(13, colore: Sistem.medio)),
                ],
              ),
          ],
        ),
        DatiDiPrima(vista.vecchia ? 'Il Raspberry non risponde: dati ${diQuando(vista.quando!, oggi)}' : null),
        const SizedBox(height: 12),
        _Colonne(vista, i, onAnno: onAnno),
      ],
    ),
  );
}

/// Una colonna per anno, senza i progetti. Toccandone una si guarda quell'anno.
class _Colonne extends StatelessWidget {
  const _Colonne(this.vista, this.scelto, {required this.onAnno});

  static const _alte = 78.0;

  final VistaAnni vista;
  final int scelto;
  final ValueChanged<int> onAnno;

  @override
  Widget build(BuildContext context) {
    final anni = vista.anni, cifre = [for (final a in anni) euroTondi(a.senzaProgetti)];
    final picco = anni.fold(1, (m, a) => max(m, a.senzaProgetti));
    final scala = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final posto = max(_largo(context, 4, 13) + 6, c.maxWidth / anni.length);
        // Tutte le cifre, o solo quella dell'anno scelto se una toccherebbe l'altra
        final cifra = _largo(context, cifre.map((s) => s.length).reduce(max), 12) + 4, tutte = cifra <= posto;
        final colonne = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, a) in anni.indexed)
              SizedBox(
                width: posto,
                child: Premibile(
                  onTap: () => onAnno(a.anno),
                  etichetta: [
                    '${a.anno}',
                    '${cifre[i]} euro senza i progetti',
                    if (i == 0 && vista.cominciaA != null) 'da ${mesi[vista.cominciaA! - 1]}',
                  ].join(', '),
                  selezionato: i == scelto,
                  raggio: 4,
                  child: Column(
                    children: [
                      SizedBox(
                        height: _alte + scala.scale(20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            SizedBox(
                              height: scala.scale(20),
                              // Se è l'unica può uscire dalla sua colonna: accanto non c'è scritto niente
                              child: tutte || i == scelto
                                  ? OverflowBox(
                                      maxWidth: double.infinity,
                                      child: Text(
                                        cifre[i],
                                        softWrap: false,
                                        style: Stile.numeri(12, colore: i == scelto ? Sistem.forte : Sistem.medio),
                                      ),
                                    )
                                  : null,
                            ),
                            _Barra(
                              larga: min(24, posto - 8),
                              alta: _alta(a.senzaProgetti, picco, _alte),
                              scelta: i == scelto,
                              raggio: 4,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.only(top: 5),
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: Sistem.n500)),
                        ),
                        child: Text(
                          '${a.anno}',
                          textAlign: TextAlign.center,
                          softWrap: false,
                          style: Stile.numeri(13, colore: i == scelto ? Sistem.forte : Sistem.medio, alto: 1.4),
                        ),
                      ),
                      if (vista.cominciaA != null)
                        SizedBox(
                          height: scala.scale(16),
                          child: i > 0
                              ? null
                              : OverflowBox(
                                  maxWidth: double.infinity,
                                  child: Text(
                                    'da ${mesi[vista.cominciaA! - 1].substring(0, 3)}',
                                    softWrap: false,
                                    style: Stile.testo(12, colore: Sistem.medio, alto: 1.3),
                                  ),
                                ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
        // Con tanti anni, o con le scritte grandi, si scorre
        return posto * anni.length <= c.maxWidth + .5
            ? colonne
            : _Scorre(
                // Dalla fine: gli ultimi anni sono quelli che si guardano di più. Quello scelto si deve vedere
                daDestra: (anni.length - 1 - scelto) * posto - (c.maxWidth - posto) / 2,
                margine: max(0, (cifra - posto) / 2),
                child: colonne,
              );
      },
    );
  }
}

/// Una fila più larga dello schermo. Si apre già al posto giusto, e poi resta dove la si mette.
class _Scorre extends StatefulWidget {
  const _Scorre({required this.daDestra, required this.margine, required this.child});

  final double daDestra, margine;
  final Widget child;

  @override
  State<_Scorre> createState() => _ScorreState();
}

class _ScorreState extends State<_Scorre> {
  late final _scorre = ScrollController(initialScrollOffset: max(0, widget.daDestra));

  @override
  void dispose() {
    _scorre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _scorre,
    scrollDirection: Axis.horizontal,
    reverse: true,
    // La cifra scelta può essere più larga della sua colonna: ai lati deve starci
    padding: EdgeInsets.symmetric(horizontal: widget.margine),
    child: widget.child,
  );
}

/// Quello che c'è si vede sempre, anche se è pochissimo; quello che è tornato indietro no.
double _alta(int n, int picco, double alte) => n <= 0 ? 0 : max(2, alte * n / picco);

/// Una barra piatta in basso. L'anno scelto ha il colore dei grafici, gli altri un grigio che si vede lo stesso.
class _Barra extends StatelessWidget {
  const _Barra({required this.larga, required this.alta, required this.scelta, required this.raggio});

  final double larga, alta, raggio;
  final bool scelta;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: durata(context, Sistem.normale),
    curve: Sistem.curva,
    width: larga,
    height: alta,
    decoration: BoxDecoration(
      color: scelta ? Sistem.muschio : Sistem.n500,
      borderRadius: BorderRadius.vertical(top: Radius.circular(raggio)),
    ),
  );
}

// ---------------------------------------------------------------------- le categorie

class _Categorie extends StatelessWidget {
  const _Categorie(this.vista, this.i);

  final VistaAnni vista;
  final int i;

  @override
  Widget build(BuildContext context) {
    final storie = vista.storie, anno = vista.anni[i].anno;
    final cifre = _largo(context, storie.expand((s) => s.anni).map((n) => euroTondi(n).length).reduce(max), 14);
    // La parola più lunga di un nome, più o meno: sotto questa misura si spezzerebbe
    final parola = _largo(context, storie.expand((s) => s.nome.split(' ')).map((p) => p.length).reduce(max), 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text('Per categoria', style: Stile.titolo(16))),
              if (vista.anni.length > 1)
                Text(
                  'Le barrette sono gli anni, ogni riga ha la sua misura',
                  style: Stile.testo(13, colore: Sistem.tenue),
                ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, c) {
            // I bordi, i margini e gli spazi tra le tre parti di una riga
            final nome = c.maxWidth - 2 - 28 - cifre - 12;
            final barrette = vista.anni.length > 1 && nome - _Barrette.largo - 12 >= parola;
            return Scheda(
              righe: [
                for (final s in storie)
                  _Riga(
                    s,
                    i,
                    nota: switch (vista.differenzaDi(s, i)) {
                      null => null,
                      0 when s.anni[i] == 0 => null, // niente adesso e niente allora
                      final d => fraseDifferenza(d, anno - 1),
                    },
                    anno: anno,
                    cifre: cifre,
                    barrette: barrette,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Riga extends StatelessWidget {
  const _Riga(
    this.storia,
    this.i, {
    required this.nota,
    required this.anno,
    required this.cifre,
    required this.barrette,
  });

  final Storia storia;
  final int i, anno;

  /// Il confronto con l'anno prima, se si può fare.
  final String? nota;

  /// Quanto spazio serve agli importi, perché le barrette stiano in colonna.
  final double cifre;
  final bool barrette;

  @override
  Widget build(BuildContext context) {
    final s = storia, quanto = euroTondi(s.anni[i]);
    return Premibile(
      onTap: () => context.go(s.categoria == null ? '/progetti' : '/anno/$anno/${s.categoria}'),
      etichetta: ['${s.nome}, $quanto euro nel $anno', ?nota].join(', '),
      raggio: 0,
      anelloDentro: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: nota == null
                  ? Text(s.nome, style: Stile.nome(14), maxLines: 2, overflow: TextOverflow.ellipsis)
                  : DueRighe(s.nome, nota!),
            ),
            if (barrette) ...[const SizedBox(width: 12), _Barrette(s.anni, scelto: i)],
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: cifre),
              child: Text(quanto, textAlign: TextAlign.end, softWrap: false, style: Stile.numeri(14)),
            ),
          ],
        ),
      ),
    );
  }
}

/// La storia di una categoria in piccolo: un anno accanto all'altro, sulla misura del suo anno più caro.
class _Barrette extends StatelessWidget {
  const _Barrette(this.anni, {required this.scelto});

  static const largo = 60.0, _alte = 32.0;

  final List<int> anni;
  final int scelto;

  @override
  Widget build(BuildContext context) {
    final n = anni.length, spazio = n <= 6 ? 4.0 : (n <= 12 ? 2.0 : 1.0);
    final picco = anni.fold(1, max), larga = min(8.0, (largo - spazio * (n - 1)) / n);
    return SizedBox(
      width: largo,
      height: _alte,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, quanto) in anni.indexed) ...[
            if (i > 0) SizedBox(width: spazio),
            _Barra(larga: larga, alta: _alta(quanto, picco, _alte), scelta: i == scelto, raggio: min(2, larga / 2)),
          ],
        ],
      ),
    );
  }
}
