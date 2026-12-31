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
import '../spese/avvio.dart';
import '../spese/cornice.dart';
import '../spese/fogli.dart';
import '../spese/spesa.dart';
import 'bozza_scontrino.dart';
import 'conti.dart';
import 'fogli_scontrino.dart';
import 'foto_page.dart';
import 'parti_scontrino.dart';
import 'reso_page.dart';
import 'scatto.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Uno scontrino da confermare: quello che si è letto, che cosa non torna, e dove va. Serve anche a correggerne uno già
/// confermato, e a scriverlo a mano con la foto davanti se nessuno l'ha letto.
class ControllaPage extends ConsumerStatefulWidget {
  const ControllaPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<ControllaPage> createState() => _ControllaPageState();
}

class _ControllaPageState extends ConsumerState<ControllaPage> {
  late final _segui = Segui(() => _scontrino.rileggi());
  bool _lavoro = false;
  String? _errore;

  /// Quello appena confermato: la pagina lo mostra ancora, mentre se ne va.
  BozzaScontrino? _confermato;

  String get _id => widget.id;
  ScontrinoNotifier get _scontrino => ref.read(scontrinoProvider(_id).notifier);

  @override
  void initState() {
    super.initState();
    senzaFrasi(context);
  }

  @override
  void dispose() {
    _segui.basta();
    super.dispose();
  }

  void _cambia(BozzaScontrino Function(BozzaScontrino b) come) {
    final b = ref.read(daControllareProvider(_id));
    if (b == null || _lavoro) return;
    ref.read(bozzaScontrinoProvider(_id).notifier).scrivi(come(b));
    if (_errore != null) setState(() => _errore = null);
  }

  /// Vero se è riuscito. Se no la frase resta in fondo alla pagina, e con lei tutto quello che è scritto.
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

  final _domanda = GlobalKey();

  /// Chiede al server se è già registrato, con i dati corretti qui. Null se bisogna fermarsi: lo è, o va prima risposto a «È lo
  /// stesso scontrino?», o il server non ha risposto.
  Future<BozzaScontrino?> _riguarda(BozzaScontrino b) async {
    Controllo? esito;
    if (!await _fai(() async => esito = await _scontrino.doppione(b.documento)) || !mounted) return null;
    if (esito == null) return b;
    final dopo = b.conRiguardato(esito!);
    ref.read(bozzaScontrinoProvider(_id).notifier).scrivi(dopo);
    if (dopo.doppioneDi == null && (dopo.forseDoppioneDi == null || dopo.stesso != null)) return dopo;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_domanda.currentContext case final dove?) Scrollable.ensureVisible(dove, alignment: .3);
    });
    return null;
  }

  Future<void> _conferma(BozzaScontrino corretta, Avvio avvio) async {
    final messaggero = ScaffoldMessenger.of(context), router = GoRouter.of(context);
    final bozza = ref.read(bozzaScontrinoProvider(_id).notifier);
    final momento = ref.read(oraProvider)().millisecondsSinceEpoch;
    // Prima di provarci si mette da parte: gli id delle spese devono restare gli stessi, se si riprova
    bozza.scrivi(corretta);
    final b = corretta.daRiguardare ? await _riguarda(corretta) : corretta;
    if (b == null || !await _fai(() => _scontrino.conferma(b.corpo(avvio, momento: momento), sua: b.sua))) return;
    if (!mounted) return;
    _confermato = b;
    bozza.svuota();
    final pagine = router.routerDelegate.currentConfiguration.matches;
    final sotto = pagine.length > 1 ? pagine[pagine.length - 2].matchedLocation : null;
    // Lo aspettava un altro scontrino, per esempio quello del suo reso: si torna lì, dove adesso si può andare avanti. La frase in
    // basso coprirebbe il suo pulsante
    if (RegExp(r'^/scontrino/([^/]+)$').firstMatch(sotto ?? '')?[1] case final altro?) {
      ref.invalidate(scontrinoProvider(altro));
      return router.pop();
    }
    avvisa(messaggero, 'Confermato: ${b.adesso.nome}, ${euro(b.adesso.totale!, simbolo: true)}');
    // Correggendo si era partiti dalla sua Spesa: si torna lì, invece di aprirne un'altra uguale sopra
    sotto == '/scontrino/$_id/spesa' ? router.pop() : router.pushReplacement('/scontrino/$_id/spesa');
  }

  Future<void> _scarta(Scontrino s) async {
    final messaggero = ScaffoldMessenger.of(context), router = GoRouter.of(context);
    final nome = [?s.nome, if (s.totale != null) euro(s.totale!, simbolo: true)].join(', ');
    final confermato = s.stato == StatoScontrino.confermato, rimborsi = s.rimborsi.isNotEmpty;
    final si = await chiedi(
      context,
      domanda: confermato ? 'Togli questo scontrino?' : 'Scarti questo scontrino?',
      spiegazione: confermato
          ? '$nome. Con lui ${s.spesePiene.length > 1 ? 'se ne vanno le sue due spese' : 'se ne va la sua spesa'}'
                '${rimborsi ? ' e i rimborsi' : ''}. Non si può tornare indietro.'
          : '${nome.isEmpty ? '' : '$nome. '}Non diventa una spesa, e sparisce da «Ti aspettano».',
      si: confermato ? 'Toglilo' : 'Scarta',
      no: 'Tienilo',
    );
    if (!si || !mounted || !await _fai(_scontrino.scarta) || !mounted) return;
    ref.read(bozzaScontrinoProvider(_id).notifier).svuota();
    avvisa(messaggero, '${confermato ? 'Tolto' : 'Scartato'}${nome.isEmpty ? '' : ': $nome'}');
    // Da confermato può esserci sotto la sua Spesa, che adesso non c'è più
    confermato ? router.go('/') : esci(context);
  }

  @override
  Widget build(BuildContext context) {
    final letto = ref.watch(scontrinoProvider(_id));
    final b = _confermato ?? ref.watch(daControllareProvider(_id));
    final s = b?.partenza;
    _segui.serve = s?.stato == StatoScontrino.daLeggere && !b!.aMano;
    if (b == null || s == null) {
      return Pagina(
        titolo: 'Scontrino',
        corpo: letto.hasError
            ? Messaggio(
                titolo: 'Lo scontrino non arriva',
                testo: fraseErrore(letto.error),
                azione: 'Riprova',
                onAzione: () => ref.invalidate(scontrinoProvider(_id)),
              )
            : Text('Prendo lo scontrino…', style: Stile.testo(14, colore: Sistem.tenue)),
      );
    }
    if (s.reso?.segnato case final dove?) {
      return Pagina(
        titolo: 'Scontrino di un reso',
        corpo: Messaggio(
          titolo: 'Questo reso è già segnato',
          testo: 'La sua foto è tra i documenti di quello che avevi comprato.',
          azione: 'Apri lo scontrino',
          onAzione: () => context.pushReplacement('/scontrino/$dove/spesa'),
        ),
      );
    }
    if (s.stato == StatoScontrino.scartato) {
      return Pagina(
        titolo: 'Scontrino',
        corpo: Messaggio(
          titolo: "Questo scontrino non c'è più",
          testo: 'È stato scartato.',
          azione: 'Torna al mese',
          onAzione: () => context.go('/'),
        ),
      );
    }
    final cestino = PulsanteIcona(
      Icone.cestino,
      etichetta: 'Scarta lo scontrino',
      onTap: _lavoro ? null : () => _scarta(s),
    );
    if (!b.aMano && s.reso != null) {
      return ResoPage(
        s,
        cestino: cestino,
        errore: _errore,
        onNonLoE: _lavoro ? null : () => _cambia((b) => b.compilaAMano()),
        onScarta: _lavoro ? null : () => _scarta(s),
      );
    }
    if (!b.aMano && s.stato == StatoScontrino.daLeggere) return _daLeggere(s, cestino);
    if (!b.aMano && s.stato == StatoScontrino.illeggibile) return _illeggibile(s, cestino);

    final avvio = ref.watch(avvioProvider).value ?? const Avvio();
    return Pagina(
      titolo: b.aMano ? 'Compila a mano' : 'Controlla',
      azioni: [cestino],
      fisso: b.aMano && s.foto.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(Sistem.raggio),
              child: ColoredBox(color: Sistem.riquadro, child: VistaFoto(s.foto, larga: true)),
            )
          : null,
      piede: _piede(b, avvio),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!b.aMano) _Testa(b, onDati: () => context.push('/scontrino/$_id/dati')),
          if (b.aMano && s.stato == StatoScontrino.letto && s.errore != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nessuno è riuscito a leggerlo. ${_conPunto(s.errore!)}',
                    style: Stile.testo(13, colore: Sistem.medio),
                  ),
                  Transform.translate(
                    offset: const Offset(-4, 0),
                    child: Collegamento('Riprova la lettura', onTap: _lavoro ? null : () => _fai(_scontrino.leggi)),
                  ),
                ],
              ),
            ),
          if (b.aMano || s.nome == null || s.totale == null || s.data == null) ...[
            if (!b.aMano) const SizedBox(height: 14),
            _Principali(b, onCambia: _cambia),
          ],
          const SizedBox(height: 14),
          _Controlli([
            // Se c'è la domanda, lo dice già lei
            for (final c in b.controlli)
              if (c.chiave != 'doppione' || b.forseDoppioneDi == null) c,
          ], onDati: () => context.push('/scontrino/$_id/dati')),
          FaPosto(
            key: _domanda,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (b.forseDoppioneDi case final altro?)
                  _LoStesso(
                    b.doppione!.frase,
                    altro,
                    stesso: b.stesso,
                    onRisposta: (si) => _cambia((b) => b.conRisposta(si)),
                  ),
                // Una alla volta: se lo scontrino è lo stesso, non importa più se la spesa era già scritta
                if (b.giaScritta case final s?
                    when b.doppioneDi == null && (b.forseDoppioneDi == null || b.stesso == false))
                  _GiaScritta(s, stessa: b.stessa, onRisposta: (si) => _cambia((b) => b.rispondi(si))),
              ],
            ),
          ),
          Titoletto(b.adesso.articoli.isEmpty ? 'Articoli' : quantiArticoli(b.adesso.articoli.length), sopra: 14),
          _Articoli(b, avvio: avvio, onCambia: _cambia),
          _Progetto(b, avvio: avvio, onCambia: _cambia),
          const SizedBox(height: 14),
          _Altro(b, avvio: avvio, onCambia: _cambia, onDati: () => context.push('/scontrino/$_id/dati')),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ in fondo

  Widget _piede(BozzaScontrino b, Avvio avvio) {
    if (b.doppioneDi case final altro?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Se lo si è scoperto confermando, la riga dei controlli può essere più in alto di quello che si vede
          FraseInFondo(_errore ?? (b.riguardato == null ? null : b.doppione?.frase), allarme: true),
          DuePulsanti(
            Pulsante('Apri quello', alto: 56, onTap: () => context.push('/scontrino/$altro/spesa')),
            Pulsante('Scarta questo', alto: 56, primario: false, onTap: _lavoro ? null : () => _scarta(b.partenza)),
          ),
        ],
      );
    }
    final manca = b.manca(avvio), confermato = b.partenza.stato == StatoScontrino.confermato;
    final nienteDiNuovo = confermato && !b.cambiata && _confermato == null;
    final pronto = manca == null && !nienteDiNuovo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FraseInFondo(
          _errore ?? manca ?? (nienteDiNuovo ? 'Tocca quello che vuoi correggere' : null),
          allarme: _errore != null,
        ),
        Pulsante(
          _lavoro
              ? 'Confermo…'
              : b.quadra
              ? 'Conferma${b.adesso.totale == null ? '' : ' ${euro(b.adesso.totale!, simbolo: true)}'}'
              : 'Conferma lo stesso',
          alto: 56,
          primario: b.quadra,
          onTap: pronto && !_lavoro ? () => _conferma(b, avvio) : null,
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ prima che sia letto

  Widget _daLeggere(Scontrino s, Widget cestino) => Pagina(
    titolo: 'Scontrino',
    azioni: [cestino],
    piede: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FraseInFondo(_errore, allarme: true),
        if (s.errore != null) ...[
          Pulsante(_lavoro ? 'Provo…' : 'Riprova adesso', onTap: _lavoro ? null : () => _fai(_scontrino.leggi)),
          const SizedBox(height: 8),
        ],
        Pulsante('Compila a mano', primario: false, onTap: _lavoro ? null : () => _cambia((b) => b.compilaAMano())),
      ],
    ),
    corpo: _ConLaFoto(
      s,
      titolo: s.errore == null ? 'Lo sto leggendo' : 'Non sono ancora riuscito a leggerlo',
      testo: s.errore == null
          ? 'Di solito basta meno di un minuto. Se esci va avanti lo stesso, e quando ha finito lo trovi in «Ti aspettano».'
          : '${_conPunto(s.errore!)} Intanto puoi compilarlo a mano.',
    ),
  );

  Widget _illeggibile(Scontrino s, Widget cestino) => Pagina(
    titolo: 'Scontrino',
    azioni: [cestino],
    piede: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FraseInFondo(_errore, allarme: true),
        Pulsante(
          'Rifai la foto',
          onTap: _lavoro ? null : () => scatta(context, progetto: s.progetto, alPostoDi: s.id),
        ),
        const SizedBox(height: 8),
        DuePulsanti(
          Pulsante('Compila a mano', primario: false, onTap: _lavoro ? null : () => _cambia((b) => b.compilaAMano())),
          Pulsante('Scarta', primario: false, onTap: _lavoro ? null : () => _scarta(s)),
        ),
      ],
    ),
    corpo: _ConLaFoto(
      s,
      titolo: 'Non si legge',
      testo: '${s.errore == null ? '' : '${_conPunto(s.errore!)} '}Rifai la foto dritta, vicina e con una buona luce.',
    ),
  );

  static String _conPunto(String frase) => frase.endsWith('.') ? frase : '$frase.';
}

/// La foto e che cosa sta succedendo, finché non c'è altro da mostrare.
class _ConLaFoto extends StatelessWidget {
  const _ConLaFoto(this.scontrino, {required this.titolo, required this.testo});

  final Scontrino scontrino;
  final String titolo, testo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (scontrino.foto.isNotEmpty) ...[
        Container(
          height: MediaQuery.sizeOf(context).height * .42,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Sistem.riquadro, borderRadius: BorderRadius.circular(Sistem.raggio)),
          child: VistaFoto(scontrino.foto),
        ),
        const SizedBox(height: 16),
      ],
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Messaggio(titolo: titolo, testo: testo),
      ),
    ],
  );
}

// ---------------------------------------------------------------------- in cima

/// La foto piccola, il negozio, quanto e quando. Toccando le scritte si va a tutti i dati.
class _Testa extends ConsumerWidget {
  const _Testa(this.bozza, {required this.onDati});

  final BozzaScontrino bozza;
  final VoidCallback onDati;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = bozza.adesso, oggi = ref.watch(oggiProvider), foto = s.foto.firstOrNull;
    return Row(
      children: [
        if (foto != null)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Premibile(
              onTap: () => context.push('/scontrino/${s.id}/foto'),
              etichetta: 'La foto dello scontrino. Ingrandisci',
              raggio: 6,
              child: Miniatura(byte: ref.watch(fileProvider(foto.id)).value, pdf: foto.pdf),
            ),
          ),
        Expanded(
          child: Premibile(
            onTap: onDati,
            child: Padding(
              padding: EdgeInsets.only(left: foto == null ? 4 : 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.nome ?? 'Negozio da scrivere',
                    style: s.nome == null ? Stile.testo(18, colore: Sistem.tenue, alto: 1.2) : Stile.titolo(18),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SuUnaRiga(
                    s.totale == null ? '€\u00A0—' : euro(s.totale!, simbolo: true),
                    stile: Stile.numeri(34, alto: 1.3),
                  ),
                  Text(
                    s.data == null ? 'Data da scegliere' : giornoEOra(s.data!, s.ora, oggi),
                    style: Stile.testo(13, colore: Sistem.tenue),
                  ),
                  if (s.numero != null) Text('n. ${s.numero}', style: Stile.numeri(13, colore: Sistem.tenue)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

typedef Cambia = void Function(BozzaScontrino Function(BozzaScontrino b) come);

/// Le tre cose senza cui non si conferma, da scrivere: quando si compila a mano, o se la lettura non le ha trovate.
class _Principali extends ConsumerWidget {
  const _Principali(this.bozza, {required this.onCambia});

  final BozzaScontrino bozza;
  final Cambia onCambia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = bozza.adesso, oggi = ref.watch(oggiProvider), data = bozza.data;
    return Scheda(
      righe: [
        CampoRiga(
          'Negozio',
          valore: s.nome ?? '',
          vuoto: 'come si chiama',
          stile: Stile.nome(14),
          maiuscole: TextCapitalization.words,
          onCambiato: (testo) => onCambia((b) => b.correggi((s) => s.con(nome: () => _scritto(testo)))),
        ),
        CampoRiga(
          'Totale',
          valore: s.totale == null ? '' : euro(s.totale!),
          vuoto: '0,00',
          stile: Stile.numeri(22, alto: 1.2),
          tastiera: const TextInputType.numberWithOptions(decimal: true),
          lunghezza: 12,
          ultimo: true,
          onCambiato: (testo) => onCambia(
            (b) => b.correggi(
              (s) => s.con(
                totale: () => switch (centesimi(testo)) {
                  null || 0 => null,
                  final c => c,
                },
              ),
            ),
          ),
        ),
        RigaValore(
          'Quando',
          data == null ? 'Da scegliere' : giornoIntero(data, oggi),
          icona: Icone.calendario,
          onTap: () async {
            final giorno = await chiediGiorno(context, data ?? oggi, oggi);
            if (giorno != null) onCambia((b) => b.correggi((s) => s.con(data: () => giorno)));
          },
        ),
      ],
    );
  }

  static String? _scritto(String testo) => testo.trim().isEmpty ? null : testo.trim();
}

// ---------------------------------------------------------------------- i controlli

class _Controlli extends StatelessWidget {
  const _Controlli(this.controlli, {required this.onDati});

  final List<Controllo> controlli;

  /// Dove si scrivono i dati che mancano per sapere se è già registrato.
  final VoidCallback onDati;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Sistem.scheda,
      borderRadius: BorderRadius.circular(Sistem.raggio),
      border: Border.all(color: Sistem.bordo),
    ),
    child: Column(
      children: [
        for (final (i, c) in controlli.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Semantics(
            // La somma cambia mentre si corregge: chi ascolta deve sentirlo
            liveRegion: i == 0,
            child: Row(
              children: [
                Icona(
                  switch (c.esito) {
                    Esito.bene => Icone.fatto,
                    Esito.male => Icone.manca,
                    Esito.manca => Icone.meno,
                  },
                  lato: 18,
                  colore: _colore(c, i),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    c.frase,
                    style: c.esito == Esito.male ? Stile.nome(14) : Stile.testo(14, colore: _colore(c, i)),
                  ),
                ),
              ],
            ),
          ),
          // Senza matricola e numero lo stesso scontrino può entrare due volte: chi ha la carta in mano li può scrivere
          if (c.chiave == 'doppione' && c.esito == Esito.manca && c.altro == null)
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Collegamento('Scrivili tu', onTap: onDati),
              ),
            ),
        ],
      ],
    ),
  );

  /// Si nota quello che non va; quello che va bene si legge, ma sta indietro.
  static Color _colore(Controllo c, int posto) => switch (c.esito) {
    Esito.male => Sistem.forte,
    Esito.bene when posto == 0 => Sistem.testo,
    _ => Sistem.tenue,
  };
}

/// Una domanda che non ha una risposta già pronta: la sa solo chi ha fatto la spesa. La cornice resta accesa finché non risponde,
/// come quella di un articolo in dubbio.
class _Domanda extends StatelessWidget {
  const _Domanda(
    this.domanda, {
    this.dettaglio,
    required this.si,
    required this.no,
    required this.risposta,
    required this.onRisposta,
  });

  final String domanda, si, no;

  /// Sotto la domanda, quello che aiuta a rispondere.
  final Widget? dettaglio;
  final bool? risposta;
  final ValueChanged<bool> onRisposta;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: durata(context, Sistem.normale),
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: Sistem.scheda,
      borderRadius: BorderRadius.circular(Sistem.raggio),
      border: Border.all(color: risposta == null ? Sistem.medio : Sistem.bordo),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(domanda, style: Stile.testo(14, colore: Sistem.forte)),
        ),
        ?dettaglio,
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Pillola(si, scelta: risposta == true, onTap: () => onRisposta(true)),
            Pillola(no, scelta: risposta == false, onTap: () => onRisposta(false)),
          ],
        ),
      ],
    ),
  );
}

/// «È la stessa spesa?» (R18): contarla due volte, o farne sparire una, sarebbe lo stesso sbaglio.
class _GiaScritta extends ConsumerWidget {
  const _GiaScritta(this.spesa, {required this.stessa, required this.onRisposta});

  final Spesa spesa;
  final bool? stessa;
  final ValueChanged<bool> onRisposta;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Domanda(
    'Hai già scritto «${spesa.descrizione}», ${euro(spesa.importo, simbolo: true)}, '
    '${ilGiornoEMese(spesa.data, ref.watch(oggiProvider))}. È\u00A0la stessa spesa?',
    si: 'Sì, è la stessa',
    no: "No, è un'altra",
    risposta: stessa,
    onRisposta: onRisposta,
  );
}

/// «È lo stesso scontrino?» (R13): il server non ne è sicuro, perché su uno dei due la matricola o il numero mancano, o si leggono
/// male. Dell'altro si fa vedere quello che serve a riconoscerlo.
class _LoStesso extends ConsumerWidget {
  const _LoStesso(this.frase, this.altro, {required this.stesso, required this.onRisposta});

  final String frase, altro;
  final bool? stesso;
  final ValueChanged<bool> onRisposta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final letto = ref.watch(scontrinoProvider(altro)), s = letto.daMostrare, oggi = ref.watch(oggiProvider);
    return _Domanda(
      '$frase. È\u00A0lo stesso scontrino?',
      dettaglio: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text(
            s == null
                ? (letto.hasError ? fraseErrore(letto.error) : 'Guardo qual è…')
                : [
                    ?s.nome,
                    if (s.totale != null) euro(s.totale!, simbolo: true),
                    if (s.data != null) giornoEOra(s.data!, s.ora, oggi).toLowerCase(),
                    s.numero == null ? 'senza numero' : 'n.\u00A0${s.numero}',
                  ].join(', '),
            style: Stile.testo(13, colore: Sistem.medio),
          ),
          if (s != null && s.foto.isNotEmpty)
            Transform.translate(
              offset: const Offset(-4, 0),
              child: Collegamento('Guarda la sua foto', onTap: () => context.push('/scontrino/$altro/foto')),
            ),
        ],
      ),
      si: 'Sì, è lo stesso',
      no: 'No, è un altro',
      risposta: stesso,
      onRisposta: onRisposta,
    );
  }
}

// ---------------------------------------------------------------------- gli articoli

class _Articoli extends StatelessWidget {
  const _Articoli(this.bozza, {required this.avvio, required this.onCambia});

  final BozzaScontrino bozza;
  final Avvio avvio;
  final Cambia onCambia;

  Future<void> _correggi(BuildContext context, Articolo a, {bool nuovo = false}) async {
    final esito = await correggiArticolo(context, a, nuovo: nuovo);
    if (esito == null) return;
    onCambia((b) => esito.$1 == null ? b.senzaArticolo(a.riga) : b.conArticolo(esito.$1!));
  }

  @override
  Widget build(BuildContext context) => Scheda(
    righe: [
      for (final a in bozza.adesso.articoli)
        _Articolo(
          a,
          // Il dubbio si accende finché i conti non tornano: allora era giusto, o lo si è appena sistemato
          evidenza: a.dubbio != null && !bozza.quadra,
          quadra: bozza.quadra,
          parti: bozza.divisa ? [for (final p in bozza.parti) avvio.progetto(p.progetto)?.nome ?? 'Nessuno'] : const [],
          onTap: () => _correggi(context, a),
          onQuantita: (q) => onCambia((b) => b.conArticolo(conQuantita(a, q))),
          onParte: (parte) => onCambia((b) => b.conArticolo(a.con(parte: parte))),
        ),
      Premibile(
        onTap: () => _correggi(context, Articolo(riga: bozza.rigaNuova, descrizione: '', importo: 0), nuovo: true),
        raggio: 0,
        anelloDentro: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              const Icona(Icone.piu, lato: 18, colore: Sistem.medio),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Aggiungi un articolo', style: Stile.testo(14, colore: Sistem.medio)),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _Articolo extends StatelessWidget {
  const _Articolo(
    this.articolo, {
    required this.evidenza,
    required this.quadra,
    required this.parti,
    required this.onTap,
    required this.onQuantita,
    required this.onParte,
  });

  final Articolo articolo;
  final bool evidenza, quadra;

  /// I nomi dei due progetti, se lo scontrino è diviso.
  final List<String> parti;
  final VoidCallback onTap;
  final ValueChanged<int> onQuantita, onParte;

  @override
  Widget build(BuildContext context) {
    final a = articolo;
    final conti = a.quantita == 1000 ? null : '${quantita(a.quantita)} × ${euro(prezzoDi(a))}';
    final nomi = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a.descrizione, style: Stile.testo(14, colore: Sistem.forte)),
              if (conti != null && a.dubbio == null) Text(conti, style: Stile.numeri(12, colore: Sistem.tenue)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(euro(a.importo), style: Stile.numeri(14, colore: Sistem.testo)),
      ],
    );
    if (a.dubbio == null && parti.isEmpty) {
      return Premibile(
        onTap: onTap,
        raggio: 0,
        anelloDentro: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Center(heightFactor: 1, child: nomi),
        ),
      );
    }
    return AnimatedContainer(
      duration: durata(context, Sistem.normale),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Sistem.raggio),
        border: Border.all(color: evidenza ? Sistem.medio : Colors.transparent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Premibile(
            onTap: onTap,
            anelloDentro: true,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.fromLTRB(13, 12, 13, 4),
              child: nomi,
            ),
          ),
          if (a.dubbio case final dubbio?)
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(quadra && conti != null ? conti : dubbio, style: Stile.testo(13, colore: Sistem.tenue)),
                  ),
                  const SizedBox(width: 8),
                  Passi(quanti: a.quantita, minimo: 1000, massimo: 999000, che: a.descrizione, onCambiato: onQuantita),
                ],
              ),
            ),
          if (parti.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 6),
              child: _DueParti(parti, scelta: a.parte, onScelta: onParte),
            ),
        ],
      ),
    );
  }
}

/// In quale dei due progetti va un articolo: si vedono tutti e due, e si tocca quello giusto.
class _DueParti extends StatelessWidget {
  const _DueParti(this.nomi, {required this.scelta, required this.onScelta});

  final List<String> nomi;
  final int scelta;
  final ValueChanged<int> onScelta;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, nome) in nomi.indexed) ...[
        if (i > 0) const SizedBox(width: 6),
        Flexible(
          child: Premibile(
            onTap: () => onScelta(i),
            selezionato: i == scelta,
            fondo: i == scelta ? Sistem.azione : Colors.transparent,
            bordo: i == scelta ? Sistem.azione : Sistem.bordoForte,
            raggio: 999,
            margine: const EdgeInsets.symmetric(vertical: 6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Stile.testo(13, colore: i == scelta ? Sistem.suAzione : Sistem.testo),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

// ---------------------------------------------------------------------- il progetto

class _Progetto extends StatelessWidget {
  const _Progetto(this.bozza, {required this.avvio, required this.onCambia});

  final BozzaScontrino bozza;
  final Avvio avvio;
  final Cambia onCambia;

  Future<(String?,)?> _scegli(BuildContext context, {required int quale, required String titolo}) {
    // Una spesa per progetto: quello dell'altra parte non si può scegliere due volte
    final altro = bozza.parti[quale == 0 && bozza.divisa ? 1 : 0].progetto;
    final attuale = quale < bozza.parti.length ? bozza.parti[quale].progetto : null;
    return scegli<String?>(
      context,
      titolo: titolo,
      attuale: quale < bozza.parti.length ? attuale : '',
      voci: [
        for (final p in progettiDaScegliere(avvio, attuale))
          if (p.id != altro) (valore: p.id, nome: p.nome, nota: null, segno: null),
        if (altro != null) (valore: null, nome: 'Nessuno', nota: null, segno: null),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!bozza.divisa) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Titoletto(
            'Progetto',
            sopra: 14,
            azione: bozza.adesso.articoli.length > 1 && avvio.progetti.isNotEmpty ? 'Dividi tra due' : null,
            onAzione: () async {
              final scelto = await _scegli(context, quale: 1, titolo: 'Dividi con');
              if (scelto != null) onCambia((b) => b.dividi(scelto.$1));
            },
          ),
          SceltaProgetto(scelto: bozza.parti.first.progetto, onScelto: (id) => onCambia((b) => b.conProgetto(0, id))),
        ],
      );
    }
    final (prima, seconda) = importiParti(bozza.adesso.totale ?? 0, bozza.adesso.articoli);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Titoletto('Due progetti', sopra: 14, azione: 'Non dividere', onAzione: () => onCambia((b) => b.unisci())),
        Scheda(
          righe: [
            for (final (i, p) in bozza.parti.indexed)
              RigaValore(
                avvio.progetto(p.progetto)?.nome ?? 'Nessuno',
                euro(i == 0 ? prima : seconda, simbolo: true),
                onTap: () async {
                  final scelto = await _scegli(context, quale: i, titolo: 'Progetto');
                  if (scelto != null) onCambia((b) => b.conProgetto(i, scelto.$1));
                },
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------- il resto

/// Reso, detrazione, categoria, e la porta per tutti gli altri dati.
class _Altro extends ConsumerWidget {
  const _Altro(this.bozza, {required this.avvio, required this.onCambia, required this.onDati});

  final BozzaScontrino bozza;
  final Avvio avvio;
  final Cambia onCambia;
  final VoidCallback onDati;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = bozza.adesso, oggi = ref.watch(oggiProvider), entro = bozza.resoEntro, data = bozza.data;
    final giorni = s.giorniReso ?? 0, termine = s.termine;
    final categoria = avvio.categoria(bozza.categoria(avvio)), ambito = bozza.ambito(avvio);
    return Scheda(
      righe: [
        RigaIcona(
          Icone.reso,
          entro == null
              ? s.giorniReso == 0
                    ? 'Non si può rendere'
                    : 'Reso'
              : giorniTra(oggi, entro) < 0
              ? 'Il reso è finito ${ilGiorno(entro, oggi)}'
              : 'Reso fino ${alGiorno(entro, oggi)}',
          // Null: non li ha scelti nessuno. Confermando, il servizio guarda se conosce il negozio
          sotto: s.giorniReso == null
              ? 'Se conosco il negozio, i giorni li metto io'
              : giorni > 0 && giorni == termine?.giorni
              ? 'Sono i giorni che dà ${termine!.negozio}'
              : null,
          dopo: Text(
            giorni == 0 ? 'scegli' : (giorni == 1 ? '1 giorno' : '$giorni giorni'),
            style: Stile.testo(13, colore: Sistem.tenue),
          ),
          onTap: () async {
            final scelti = await chiediGiorniReso(context, s.giorniReso, termine: termine);
            if (scelti != null) onCambia((b) => b.correggi((s) => s.con(giorniReso: () => scelti)));
          },
        ),
        RigaIcona(
          Icone.detrazione,
          'In detrazione',
          // Dieci rate, e poi cinque anni in cui il fisco può chiederla: la foto non sostituisce la carta
          sotto: s.detrazione && data != null ? 'Tieni la carta fino al 31 dicembre ${data.year + 15}' : null,
          dopo: Interruttore(acceso: s.detrazione),
          selezionato: s.detrazione,
          onTap: () => onCambia((b) => b.correggi((s) => s.con(detrazione: !s.detrazione))),
        ),
        RigaIcona(
          Icone.diCategoria(categoria?.icona ?? ''),
          '${categoria?.nome ?? 'Senza categoria'}, ${ambito.nome.toLowerCase()}',
          dopo: const Icona(Icone.scegli, lato: 16),
          onTap: () => scegliCategoria(
            context,
            categorie: avvio.categorie,
            attuale: categoria?.id ?? Categoria.senza,
            ambito: ambito,
            onCategoria: (id) => onCambia((b) => b.correggi((s) => s.con(categoria: () => id))),
            onAmbito: (a) => onCambia((b) => b.conAmbito(a)),
          ),
        ),
        RigaIcona(
          Icone.datiFiscali,
          'Tutti i dati fiscali',
          sotto: bozza.mancaTransazione(avvio) ? 'Manca il codice di transazione: è sulla ricevuta della carta' : null,
          dopo: const Icona(Icone.avanti, lato: 18),
          onTap: onDati,
        ),
      ],
    );
  }
}
