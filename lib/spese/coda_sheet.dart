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
import 'coda.dart';

/// «2 da inviare», oppure, in evidenza, «1 da sistemare» se il server ne ha rifiutata una. Niente se la coda è vuota.
class PillolaCoda extends ConsumerWidget {
  const PillolaCoda({super.key, this.corta = false});

  /// Solo l'icona e il numero, dove le parole non ci stanno.
  final bool corta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coda = ref.watch(codaProvider);
    if (coda.isEmpty) return const SizedBox();
    final rifiutate = coda.where((o) => o.errore != null).length;
    final allarme = rifiutate > 0;
    final quante = allarme ? rifiutate : coda.length;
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

  Future<void> _fai(Future<void> Function(CodaNotifier coda) che) async {
    try {
      await che(ref.read(codaProvider.notifier));
    } catch (e) {
      if (mounted) setState(() => _esito = fraseErrore(e));
    }
  }

  Future<void> _provaAdesso() async {
    setState(() {
      _provo = true;
      _esito = null;
    });
    await _fai((coda) => coda.invia());
    if (!mounted) return;
    final ferme = ref.read(codaProvider).any((o) => o.errore == null);
    setState(() {
      _provo = false;
      if (ferme) _esito ??= 'Ancora niente: il Raspberry non risponde.';
    });
  }

  /// Una rifiutata da sola non riparte: riparte se la si salva di nuovo, anche uguale.
  Future<void> _rimanda(Operazione o) =>
      _fai((coda) => o.dopo == null ? coda.togli(o.prima!) : coda.salva(o.dopo!, prima: o.prima));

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
    if (si && mounted) await _fai((coda) => coda.scarta(o.id));
  }

  @override
  Widget build(BuildContext context) {
    // Partite tutte mentre il foglio era aperto: si chiude, a meno che non ci sia sopra una domanda
    ref.listen(codaProvider, (_, coda) {
      if (coda.isEmpty && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
    });
    final coda = ref.watch(codaProvider);
    if (coda.isEmpty) return Text('Tutto inviato.', style: Stile.testo(14, colore: Sistem.medio));
    final oggi = ref.watch(oggiProvider);
    final rifiutate = [
      for (final o in coda)
        if (o.errore != null) o,
    ];
    final pronte = [
      for (final o in coda)
        if (o.errore == null) o,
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
        if (pronte.isNotEmpty) ...[
          Text(
            'Al sicuro su questo telefono. ${pronte.length == 1 ? 'Parte da sola' : 'Partono da sole'} appena il Raspberry risponde.',
            style: Stile.testo(14, colore: Sistem.medio),
          ),
          const SizedBox(height: 12),
          for (final o in pronte) _Operazione(o, oggi: oggi),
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
