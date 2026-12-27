import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/bozza.dart';
import '../spese/coda.dart';
import 'stato_server.dart';

Future<void> apriProfilo(BuildContext context) =>
    apriFoglio<void>(context, titolo: 'Profilo', contenuto: (context) => const _Profilo());

class _Profilo extends ConsumerWidget {
  const _Profilo();

  Future<void> _esci(BuildContext context, WidgetRef ref) async {
    final inAttesa = ref.read(codaProvider).length;
    if (inAttesa > 0) {
      final si = await chiedi(
        context,
        domanda: inAttesa == 1 ? 'Una spesa non è ancora partita' : '$inAttesa spese non sono ancora partite',
        spiegazione:
            '${inAttesa == 1 ? 'Resta' : 'Restano'} su questo telefono e ${inAttesa == 1 ? 'parte' : 'partono'} '
            'quando rientri con lo stesso account.',
        si: 'Esci lo stesso',
        no: 'Resta',
      );
      if (!si || !context.mounted) return;
    }
    // Presi prima di chiudere il foglio, che si porta via anche ref
    final sessione = ref.read(sessioneProvider.notifier);
    ref.read(bozzaProvider.notifier).svuota();
    Navigator.pop(context);
    await sessione.esci();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessione = ref.watch(sessioneProvider).value;
    final stato = ref.watch(statoServerProvider);
    final oggi = ref.watch(oggiProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sessione != null) ...[
          if (sessione.nome.isNotEmpty) Text(sessione.nome, style: Stile.nome(16)),
          Text(sessione.email, style: Stile.testo(14, colore: Sistem.medio)),
          const SizedBox(height: 20),
        ],
        if (stato.value case final s?)
          _Copia(s, oggi: oggi)
        else
          _Parte(
            titolo: 'Copia di sicurezza',
            frasi: [stato.hasError ? 'Non lo so. ${fraseErrore(stato.error)}' : 'Chiedo al Raspberry…'],
          ),
        const SizedBox(height: 20),
        Text(
          [
            'Quaderno $_versione',
            if (stato.value case final s? when s.versione.isNotEmpty) 'servizio ${s.versione}',
          ].join(' · '),
          style: Stile.numeri(12, colore: Sistem.medio),
        ),
        const SizedBox(height: 16),
        Pulsante('Esci', primario: false, onTap: () => _esci(context, ref)),
      ],
    );
  }
}

/// Quella di pubspec.yaml: la mette Flutter quando costruisce l'app.
const _versione = appBuildName ?? 'in prova';

class _Parte extends StatelessWidget {
  const _Parte({required this.titolo, required this.frasi, this.allarme});

  final String titolo;
  final List<String> frasi;

  /// Null: non si sa ancora. Vero: qualcosa non va.
  final bool? allarme;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (allarme != null) ...[
              Icona(allarme! ? Icone.attenzione : Icone.fatto, lato: 16, colore: Sistem.forte),
              const SizedBox(width: 8),
            ],
            Expanded(child: Text(titolo, style: Stile.nome(14))),
          ],
        ),
        const SizedBox(height: 4),
        for (final f in frasi) Text(f, style: Stile.testo(14, colore: Sistem.medio)),
      ],
    ),
  );
}

class _Copia extends StatelessWidget {
  const _Copia(this.stato, {required this.oggi});

  final StatoServer stato;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) =>
      _Parte(titolo: titoloCopia(stato, oggi), frasi: frasiCopia(stato, oggi), allarme: copiaInAllarme(stato, oggi));
}

/// Se ne fa una ogni notte: due giorni senza vuol dire che si è fermata.
bool _ferma(StatoServer s, DateTime oggi) => s.ultima != null && giorniTra(s.ultima!, oggi) > 2;

bool copiaInAllarme(StatoServer s, DateTime oggi) => !s.copiaAttiva || s.errore != null || _ferma(s, oggi);

String titoloCopia(StatoServer s, DateTime oggi) => !s.copiaAttiva
    ? 'La copia di sicurezza non è attiva'
    : _ferma(s, oggi)
    ? 'La copia di sicurezza è ferma'
    : s.errore != null
    ? 'La copia di sicurezza ha un problema'
    : 'La copia di sicurezza funziona';

/// Come sta la copia, detto semplice: l'ultima, quante ce ne sono, se una è mai stata riaperta davvero.
List<String> frasiCopia(StatoServer s, DateTime oggi) {
  final dove = switch (s.dove) {
    'cloud' => ', nel cloud',
    'cartella' => ', in una cartella',
    _ => '',
  };
  return [
    if (s.errore != null) s.errore!,
    if (!s.copiaAttiva) 'I dati stanno solo sulla scheda del Raspberry.',
    if (s.ultima != null)
      "L'ultima è ${diQuando(s.ultima!, oggi)}$dove. ${s.copie == 1 ? 'Ne conserva una' : 'Ne conserva ${s.copie}'}."
    else if (s.copiaAttiva)
      'Non ne ha ancora fatta una: la prima parte tra qualche minuto.',
    if (s.prova != null)
      'Una è stata riaperta e controllata ${ilGiorno(giorno(s.prova!), oggi, conMese: true)}.'
    else if (s.ultima != null)
      'Nessuna è stata ancora riaperta per controllarla.',
  ];
}
