// Quello che aspetta di partire: la pillola che lo dice e il foglio che lo spiega.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../scontrini/coda_foto.dart';
import '../scontrini/parti_scontrino.dart';
import 'avvio.dart';
import 'coda.dart';

/// «2 da inviare», oppure, in evidenza, «1 da sistemare» se il server ne ha rifiutata una. Conta le spese scritte e gli
/// scontrini fotografati. Niente se non aspetta niente.
class PillolaCoda extends ConsumerWidget {
  const PillolaCoda({super.key, this.corta = false});

  /// Solo l'icona e il numero, dove le parole non ci stanno.
  final bool corta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spese = ref.watch(codaProvider), foto = ref.watch(codaFotoProvider);
    if (spese.isEmpty && foto.isEmpty) return const SizedBox();
    final rifiutate = spese.where((o) => o.errore != null).length + foto.where((f) => f.errore != null).length;
    final allarme = rifiutate > 0;
    final quante = allarme ? rifiutate : spese.length + foto.length;
    final parole = '$quante ${allarme ? 'da sistemare' : 'da inviare'}';
    final colore = allarme ? Sistem.suAzione : Sistem.testo;
    final pillola = Premibile(
      onTap: () => apriFoglio<void>(
        context,
        titolo: allarme ? 'Da sistemare' : 'Da inviare',
        contenuto: (context) => const _Coda(),
      ),
      etichetta: '$parole. Apri',
      fondo: allarme ? Sistem.azione : Colors.transparent,
      fondoSopra: allarme ? Sistem.azioneSopra : null,
      fondoPremuto: allarme ? Sistem.azionePremuta : null,
      bordo: allarme ? Sistem.azione : Sistem.bordoForte,
      raggio: 999,
      margine: const EdgeInsets.symmetric(vertical: 7),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icona(allarme ? Icone.attenzione : Icone.daInviare, lato: 14, colore: colore),
            const SizedBox(width: 6),
            Text(corta ? '$quante' : parole, style: allarme ? Stile.nome(13, colore: colore) : Stile.testo(13)),
          ],
        ),
      ),
    );
    return allarme ? pillola : DopoUnAttimo(child: pillola);
  }
}

class _Coda extends ConsumerStatefulWidget {
  const _Coda();

  @override
  ConsumerState<_Coda> createState() => _CodaState();
}

class _CodaState extends ConsumerState<_Coda> {
  bool _provo = false;

  /// Perché l'ultima cosa chiesta qui non è riuscita.
  String? _esito;

  Future<void> _fai(Future<void> Function() che) async {
    try {
      await che();
    } catch (e) {
      if (mounted) setState(() => _esito = fraseErrore(e));
    }
  }

  CodaNotifier get _spese => ref.read(codaProvider.notifier);
  CodaFotoNotifier get _foto => ref.read(codaFotoProvider.notifier);

  Future<void> _provaAdesso() async {
    setState(() {
      _provo = true;
      _esito = null;
    });
    // Le spese non aspettano le foto, che sono lente
    await Future.wait([_fai(_spese.invia), _fai(_foto.invia)]);
    if (!mounted) return;
    final ferme =
        ref.read(codaProvider).any((o) => o.errore == null) || ref.read(codaFotoProvider).any((f) => f.errore == null);
    setState(() {
      _provo = false;
      if (ferme) _esito ??= 'Ancora niente: il Raspberry non risponde.';
    });
  }

  /// Una rifiutata da sola non riparte: riparte se la si salva di nuovo, anche uguale.
  Future<void> _rimanda(Operazione o) =>
      _fai(() => o.dopo == null ? _spese.togli(o.prima!) : _spese.salva(o.dopo!, prima: o.prima));

  Future<void> _scarta(Operazione o) async {
    final s = (o.dopo ?? o.prima)!;
    final si = await chiedi(
      context,
      domanda: o.nuova ? 'Butti via questa spesa?' : 'Lasci perdere questa modifica?',
      spiegazione: o.nuova
          ? '${s.descrizione}, ${euro(s.importo, simbolo: true)}. Non è mai arrivata al Raspberry: non resta da nessuna parte.'
          : '${s.descrizione} resta com\'era: ${euro(o.prima!.importo, simbolo: true)}.',
      si: o.nuova ? 'Butta via' : 'Lascia perdere',
      no: 'Tienila qui',
    );
    if (si && mounted) await _fai(() => _spese.scarta(o.id));
  }

  Future<void> _scartaFoto(FotoInCoda f) async {
    if (f.tolto) return _fai(() => _foto.scarta(f.id)); // l'aveva già detto: si smette solo di ripeterlo al server
    final si = await chiedi(
      context,
      domanda: 'Butti via questo scontrino?',
      spiegazione: f.partito
          ? 'La foto sparisce da questo telefono, e anche dal Raspberry se ci era già arrivata.'
          : 'La foto è solo su questo telefono: non resta da nessuna parte.',
      si: 'Butta via',
      no: 'Tienilo',
    );
    if (si && mounted) await _fai(() => _foto.scarta(f.id));
  }

  @override
  Widget build(BuildContext context) {
    // Partite tutte mentre il foglio era aperto: si chiude, a meno che non ci sia sopra una domanda
    void seFinita() {
      final finita = ref.read(codaProvider).isEmpty && ref.read(codaFotoProvider).isEmpty;
      if (finita && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
    }

    ref
      ..listen(codaProvider, (_, _) => seFinita())
      ..listen(codaFotoProvider, (_, _) => seFinita());
    final coda = ref.watch(codaProvider), foto = ref.watch(codaFotoProvider);
    if (coda.isEmpty && foto.isEmpty) return Text('Tutto inviato.', style: Stile.testo(14, colore: Sistem.medio));
    final oggi = ref.watch(oggiProvider);
    final rifiutate = [
      for (final o in coda)
        if (o.errore != null) o,
    ];
    final pronte = [
      for (final o in coda)
        if (o.errore == null) o,
    ];
    final inAttesa = [
      for (final f in foto)
        if (f.errore == null) f,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final o in rifiutate) ...[
          _Operazione(o, oggi: oggi),
          const SizedBox(height: 4),
          Text(o.errore!, style: Stile.testo(14, colore: Sistem.forte)),
          const SizedBox(height: 12),
          if (o.dopo case final s?) ...[
            Pulsante(
              'Correggi',
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.pop(context);
                router.push('/spesa/${AnnoMese.di(s.data)}/${o.id}');
              },
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(child: Pulsante('Riprova', primario: false, onTap: () => _rimanda(o))),
              const SizedBox(width: 8),
              Expanded(child: Pulsante('Scarta', primario: false, onTap: () => _scarta(o))),
            ],
          ),
          const SizedBox(height: 20),
        ],
        for (final f in foto.where((f) => f.errore != null)) ...[
          _Foto(f),
          const SizedBox(height: 4),
          Text(f.errore!, style: Stile.testo(14, colore: Sistem.forte)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Pulsante('Riprova', primario: false, onTap: () => _fai(() => _foto.riprova(f.id)))),
              const SizedBox(width: 8),
              Expanded(child: Pulsante('Scarta', primario: false, onTap: () => _scartaFoto(f))),
            ],
          ),
          const SizedBox(height: 20),
        ],
        if (pronte.isNotEmpty || inAttesa.isNotEmpty) ...[
          Text(
            'Al sicuro su questo telefono. '
            '${pronte.length + inAttesa.length == 1 ? 'Parte da sola' : 'Partono da sole'} appena il Raspberry risponde.',
            style: Stile.testo(14, colore: Sistem.medio),
          ),
          const SizedBox(height: 12),
          for (final o in pronte) _Operazione(o, oggi: oggi),
          for (final f in inAttesa) _Foto(f, onScarta: f.tolto ? null : () => _scartaFoto(f)),
          const SizedBox(height: 12),
          Pulsante(_provo ? 'Provo…' : 'Prova adesso', primario: false, onTap: _provo ? null : _provaAdesso),
        ],
        if (_esito != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(_esito!, style: Stile.testo(14, colore: Sistem.forte)),
            ),
          ),
      ],
    );
  }
}

class _Operazione extends StatelessWidget {
  const _Operazione(this.operazione, {required this.oggi});

  final Operazione operazione;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final o = operazione, s = (o.dopo ?? o.prima)!;
    final che = o.dopo == null
        ? 'da togliere'
        : o.nuova
        ? 'nuova'
        : 'corretta';
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(child: DueRighe(s.descrizione, '${maiuscola(quando(s.data, oggi))} · $che', colore: Sistem.medio)),
            const SizedBox(width: 12),
            Text(euro(s.importo), style: Stile.numeri(14)),
          ],
        ),
      ),
    );
  }
}

/// Uno scontrino fotografato: la foto in piccolo, il progetto e a che punto è.
class _Foto extends ConsumerWidget {
  const _Foto(this.foto, {this.onScarta});

  final FotoInCoda foto;
  final VoidCallback? onScarta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = foto, progetto = ref.watch(avvioProvider).value?.progetto(f.progetto)?.nome;
    final aChePunto = f.tolto
        ? 'da scartare'
        : f.errore != null
        ? 'non è partito'
        : f.inViaggio
        ? f.pezzi == 1
              ? 'sta partendo'
              : 'sta partendo il pezzo ${f.manca ?? f.pezzi} di ${f.pezzi}'
        : f.arrivati.isEmpty
        ? f.pezzi == 1
              ? 'in attesa'
              : '${f.pezzi} pezzi in attesa'
        : 'in attesa, ${f.arrivati.length} di ${f.pezzi} ${f.arrivati.length == 1 ? 'già arrivato' : 'già arrivati'}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Miniatura(
            byte: f.tolto ? null : ref.watch(pezzoInCodaProvider((f.id, 1))).value,
            pdf: f.tipi.first == 'application/pdf',
            largo: 40,
            alto: 52,
            raggio: 4,
          ),
          const SizedBox(width: 12),
          Expanded(child: DueRighe('Scontrino', maiuscola([?progetto, aChePunto].join(' · ')), colore: Sistem.medio)),
          if (onScarta != null) PulsanteIcona(Icone.cestino, etichetta: 'Scarta', lato: 18, onTap: onScarta),
        ],
      ),
    );
  }
}
