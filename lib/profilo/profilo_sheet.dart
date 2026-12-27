import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../avvisi/avvisi.dart';
import '../avvisi/avvisi_riga.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../ricorrenti/ricorrenti.dart';
import '../scontrini/coda_foto.dart';
import '../spese/bozza.dart';
import '../spese/coda.dart';
import 'esporta.dart';
import 'stato_server.dart';

Future<void> apriProfilo(BuildContext context) =>
    apriFoglio<void>(context, titolo: 'Profilo', contenuto: (context) => const _Profilo());

class _Profilo extends ConsumerWidget {
  const _Profilo();

  Future<void> _esci(BuildContext context, WidgetRef ref) async {
    final spese = ref.read(codaProvider).length, scontrini = ref.read(codaFotoProvider).length;
    if (spese + scontrini > 0) {
      final una = spese + scontrini == 1;
      final si = await chiedi(
        context,
        domanda: nonPartite(spese, scontrini),
        spiegazione:
            '${una ? 'Resta' : 'Restano'} su questo telefono e ${una ? 'parte' : 'partono'} '
            'quando rientri con lo stesso account.',
        si: 'Esci lo stesso',
        no: 'Resta',
      );
      if (!si || !context.mounted) return;
    }
    // Presi prima di chiudere il foglio, che si porta via anche ref
    final sessione = ref.read(sessioneProvider.notifier), avvisi = ref.read(avvisiProvider.notifier);
    ref.read(bozzaProvider.notifier).svuota();
    ref.read(importiScrittiProvider.notifier).svuota();
    Navigator.pop(context);
    // Prima di chiudere l'accesso: dopo il server non ascolterebbe più, e gli avvisi continuerebbero ad arrivare qui
    await avvisi.spegni();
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
          const SizedBox(height: 14),
        ],
        const AvvisiRiga(),
        const SizedBox(height: 14),
        if (stato.value case final s?) ...[
          _Copia(s, oggi: oggi),
          if (s.lettura == false) ...[
            const SizedBox(height: 20),
            const _Parte(
              titolo: 'Gli scontrini si compilano a mano',
              frasi: ['Li fotografi lo stesso. Per farli leggere da soli serve la chiave del servizio AI.'],
            ),
          ],
        ] else
          _Parte(
            titolo: 'Copia di sicurezza',
            frasi: [stato.hasError ? 'Non lo so. ${fraseErrore(stato.error)}' : 'Chiedo al Raspberry…'],
          ),
        const SizedBox(height: 24),
        const Esporta(),
        Pulsante('Esci', primario: false, onTap: () => _esci(context, ref)),
        const SizedBox(height: 16),
        Text(
          [
            'Carta $_versione',
            if (stato.value case final s? when s.versione.isNotEmpty) 'servizio ${s.versione}',
          ].join(' · '),
          textAlign: TextAlign.center,
          style: Stile.numeri(12, colore: Sistem.medio),
        ),
      ],
    );
  }
}

/// «Una spesa non è ancora partita», «2 spese e uno scontrino non sono ancora partiti»
String nonPartite(int spese, int scontrini) {
  final cose = [
    if (spese > 0) spese == 1 ? 'una spesa' : '$spese spese',
    if (scontrini > 0) scontrini == 1 ? 'uno scontrino' : '$scontrini scontrini',
  ].join(' e ');
  final verbo = spese + scontrini == 1 ? 'non è ancora partit' : 'non sono ancora partit';
  final fine = scontrini == 0 ? (spese == 1 ? 'a' : 'e') : (spese + scontrini == 1 ? 'o' : 'i');
  return maiuscola('$cose $verbo$fine');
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
    if (!s.copiaAttiva)
      'I dati stanno solo sulla scheda del Raspberry: se si rompe si perdono. Per accenderla serve un posto nel cloud.',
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
