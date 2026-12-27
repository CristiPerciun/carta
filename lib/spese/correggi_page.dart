import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../mese/mese.dart';
import 'bozza.dart';
import 'coda.dart';
import 'cornice.dart';
import 'frase.dart';
import 'spesa.dart';

/// Una spesa che c'è già: si corregge riga per riga, o si toglie.
class CorreggiPage extends ConsumerStatefulWidget {
  const CorreggiPage({super.key, required this.mese, required this.id});

  /// Il mese in cui cercarla: sta nell'indirizzo, così la pagina si ritrova anche ricaricandola.
  final AnnoMese mese;
  final String id;

  @override
  ConsumerState<CorreggiPage> createState() => _CorreggiPageState();
}

class _CorreggiPageState extends ConsumerState<CorreggiPage> {
  /// L'ultima volta che c'era. Fatta la correzione non cambia più: la pagina resta com'è mentre se ne va, anche se
  /// la spesa intanto è stata tolta.
  Spesa? _spesa;
  Correzioni? _fatte;
  bool _lavoro = false;
  String? _errore;

  Correzioni get _correzioni {
    final b = ref.read(bozzaProvider);
    return _fatte ?? (b.spesa == widget.id ? b.correzioni : const Correzioni());
  }

  static bool _uguali(Spesa a, Spesa b) => mapEquals(a.corpo(), b.corpo());

  void _correggi(Correzioni nuove) {
    final c = _correzioni.piu(nuove), s = _spesa!;
    ref.read(bozzaProvider.notifier).scrivi(Bozza(spesa: widget.id, correzioni: c, piena: !_uguali(c.suSpesa(s), s)));
    if (_errore != null) setState(() => _errore = null);
  }

  Future<void> _fai(Future<void> Function(CodaNotifier coda) che, {required String detto}) async {
    if (_lavoro) return;
    _lavoro = true;
    try {
      await che(ref.read(codaProvider.notifier));
    } catch (e) {
      _lavoro = false;
      if (mounted) setState(() => _errore = fraseErrore(e));
      return;
    }
    if (!mounted) return;
    _fatte = _correzioni;
    ref.read(bozzaProvider.notifier).svuota();
    avvisa(ScaffoldMessenger.of(context), detto);
    esci(context);
  }

  Future<void> _salva() async {
    final s = _spesa;
    if (s == null) return;
    final corretta = _correzioni.suSpesa(s);
    if (_uguali(corretta, s)) return;
    // Se ha cambiato mese, nella pagina a cui si torna non c'è più: si dice dov'è finita
    final mese = AnnoMese.di(corretta.data);
    await _fai(
      (coda) => coda.salva(corretta.con(modificata: DateTime.now().millisecondsSinceEpoch), prima: s),
      detto: 'Corretta: ${nomeEImporto(corretta)}${mese == AnnoMese.di(s.data) ? '' : ', ora a ${mese.nome}'}',
    );
  }

  Future<void> _togli() async {
    final s = _spesa!;
    final si = await chiedi(
      context,
      domanda: 'Togli questa spesa?',
      spiegazione: '${nomeEImporto(s)}, ${quando(s.data, ref.read(oggiProvider))}. Non si può tornare indietro.',
      si: 'Toglila',
      no: 'Lasciala',
    );
    if (si && mounted) await _fai((coda) => coda.togli(s), detto: 'Tolta: ${nomeEImporto(s)}');
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(bozzaProvider);
    final vista = ref.watch(vistaMeseProvider(widget.mese));
    final operazione = ref.watch(codaProvider).where((o) => o.id == widget.id).firstOrNull;
    if (!_lavoro) {
      // Prima nella coda: una correzione che ha cambiato mese non è più in quello dell'indirizzo
      _spesa = operazione?.dopo ?? vista.value?.spese.where((s) => s.id == widget.id).firstOrNull ?? _spesa;
    }
    final s = _spesa;
    if (s == null) return Cornice(titolo: 'La spesa', corpo: _assente(vista));

    final corretta = _correzioni.suSpesa(s), cambiata = !_uguali(corretta, s);
    return Cornice(
      titolo: 'Correggi la spesa',
      onSalva: _salva,
      messaggio: _errore ?? (cambiata ? 'Non ancora salvata' : 'Tocca una riga per correggerla'),
      allarme: _errore != null,
      azioni: Row(
        children: [
          Premibile(
            onTap: _togli,
            etichetta: 'Togli la spesa',
            bordo: Sistem.bordoForte,
            child: const SizedBox.square(dimension: 54, child: Center(child: Icona(Icone.cestino, lato: 22))),
          ),
          const SizedBox(width: 8),
          Expanded(child: Pulsante('Salva le correzioni', alto: 56, onTap: cambiata ? _salva : null)),
        ],
      ),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (operazione?.errore case final motivo?) ...[
            Text("Il Raspberry non l'ha accettata. $motivo", style: Stile.testo(14, colore: Sistem.forte)),
            const SizedBox(height: 12),
          ],
          RigheSpesa(
            FraseLetta(
              importo: corretta.importo,
              data: corretta.data,
              descrizione: corretta.descrizione,
              categoria: corretta.categoria,
              ambito: corretta.ambito,
              pagamento: corretta.pagamento,
              progetto: corretta.progetto,
            ),
            onCorretta: _correggi,
          ),
        ],
      ),
    );
  }

  Widget _assente(AsyncValue<VistaMese> vista) => vista.hasValue
      ? Messaggio(
          titolo: "Questa spesa non c'è più",
          testo: 'È stata tolta, oppure spostata in un altro mese.',
          azione: 'Torna al mese',
          onAzione: () => context.go('/spese/${widget.mese}'),
        )
      : vista.hasError
      ? Messaggio(
          titolo: 'La spesa non arriva',
          testo: fraseErrore(vista.error),
          azione: 'Riprova',
          onAzione: () => ref.read(aggiornaProvider)(widget.mese),
        )
      : Text('Cerco la spesa…', style: Stile.testo(14, colore: Sistem.tenue));
}
