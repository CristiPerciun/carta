import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/parti.dart';
import '../comune/tema.dart';
import 'avvisi.dart';

/// Nel foglio del Profilo: l'interruttore degli avvisi. Se non si possono accendere, dice perché e che cosa fare.
class AvvisiRiga extends ConsumerStatefulWidget {
  const AvvisiRiga({super.key});

  @override
  ConsumerState<AvvisiRiga> createState() => _AvvisiRigaState();
}

class _AvvisiRigaState extends ConsumerState<AvvisiRiga> {
  bool _provo = false;

  /// Com'è andato l'avviso di prova.
  String? _esito;

  void _cambia(bool accesi) {
    setState(() => _esito = null);
    final avvisi = ref.read(avvisiProvider.notifier);
    accesi ? avvisi.spegni() : avvisi.accendi();
  }

  Future<void> _prova() async {
    setState(() {
      _provo = true;
      _esito = null;
    });
    String esito;
    try {
      esito = await ref.read(avvisiProvider.notifier).prova()
          ? 'Mandato: compare tra qualche secondo.'
          : 'Non è partito. Spegni gli avvisi, riaccendili e riprova.';
    } catch (e) {
      esito = fraseErrore(e);
    }
    if (!mounted) return;
    setState(() {
      _provo = false;
      _esito = esito;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Avvisi(:stato, :errore) = ref.watch(avvisiProvider);
    if (stato == StatoAvvisi.nonSiSa) return const SizedBox.shrink();
    final accesi = stato == StatoAvvisi.accesi, inCorso = stato == StatoAvvisi.chiede || stato == StatoAvvisi.accende;
    final siCambia = accesi || inCorso || stato == StatoAvvisi.spenti;
    final riga = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: _DueRigheIntere('Avvisi', _spiegazione(stato))),
          if (siCambia) ...[const SizedBox(width: 16), Interruttore(acceso: accesi || inCorso)],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        siCambia
            ? MergeSemantics(
                child: Semantics(
                  toggled: accesi,
                  child: Premibile(onTap: inCorso ? null : () => _cambia(accesi), raggio: 6, child: riga),
                ),
              )
            : riga,
        if (errore ?? _esito case final frase?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(frase, style: Stile.testo(14, colore: Sistem.forte)),
            ),
          ),
        if (accesi)
          Align(
            alignment: Alignment.centerLeft,
            child: Premibile(
              onTap: _provo ? null : _prova,
              raggio: 6,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Sottolineata(_provo ? 'Lo mando…' : 'Mandami un avviso di prova'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Che cosa arriva, o perché non arriva e che cosa fare.
String _spiegazione(StatoAvvisi stato) {
  final telefono = defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;
  return switch (stato) {
    StatoAvvisi.chiede => 'Rispondi alla domanda ${telefono ? 'del telefono' : 'del browser'}.',
    StatoAvvisi.accende => 'Li accendo…',
    StatoAvvisi.negati => switch (defaultTargetPlatform) {
      TargetPlatform.iOS =>
        "Sono bloccati. Per riaccenderli apri le Impostazioni dell'iPhone, poi Notifiche, poi Carta.",
      TargetPlatform.android =>
        'Sono bloccati. Per riaccenderli apri le Impostazioni del telefono, poi App, Carta e Notifiche.',
      _ => "Sono bloccati. Per riaccenderli tocca l'icona accanto all'indirizzo del sito e consenti le notifiche.",
    },
    StatoAvvisi.soloDallaHome =>
      "Su iPhone arrivano solo all'app aggiunta alla schermata Home: in Safari tocca Condividi, poi «Aggiungi alla "
          "schermata Home», e apri Carta da lì.",
    StatoAvvisi.impossibili => 'Questo browser non li sa mostrare.',
    _ => 'Scontrini letti, importi da scrivere, e quello che sta per scadere: resi, disdette e garanzie.',
  };
}

/// Come [DueRighe], sui fogli: la spiegazione va letta tutta.
class _DueRigheIntere extends StatelessWidget {
  const _DueRigheIntere(this.sopra, this.sotto);

  final String sopra, sotto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(sopra, style: Stile.nome(14)),
      const SizedBox(height: 2),
      Text(sotto, style: Stile.testo(14, colore: Sistem.medio)),
    ],
  );
}
