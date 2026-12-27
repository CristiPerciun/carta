import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/profilo/profilo_sheet.dart';
import 'package:carta/profilo/stato_server.dart';
import 'package:carta/scontrini/coda_foto.dart';
import 'package:carta/spese/coda.dart';

import 'attrezzi.dart';

class FintaCodaFoto extends CodaFotoNotifier {
  FintaCodaFoto(this.quante);

  final int quante;

  @override
  List<FotoInCoda> build() => [
    for (var i = 0; i < quante; i++) FotoInCoda(n: i, id: 'f$i', tipi: const ['image/jpeg'], modificato: 1),
  ];
}

void main() {
  final stati = <String, Future<StatoServer> Function()>{
    'copia in ordine': () async => statoBuono,
    'copia mai attivata, scontrini a mano': () async => const StatoServer(versione: '0.1.0', lettura: false),
    'copia con un problema': () async => StatoServer(
      versione: '0.1.0',
      copiaAttiva: true,
      dove: 'cloud',
      ultima: DateTime(2027, 1, 11, 1, 5),
      copie: 9,
      errore: 'Lo spazio nel cloud è finito: le copie nuove non ci stanno.',
    ),
    'raspberry fermo': () => Future.error(
      const ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.'),
      StackTrace.empty,
    ),
  };

  for (final (i, MapEntry(key: nome, value: stato)) in stati.entries.indexed) {
    inOgniMisura('ci sta tutto, $nome', (tester, misura) async {
      await apri(tester, stato: stato);
      await tocca(tester, find.bySemanticsLabel('Profilo'));
      expect(find.text('prova@casa.test'), findsOneWidget);
      expect(find.text('Esci'), findsOneWidget);
      await foto(tester, 'profilo/0${i + 1} $nome $misura');
    });
  }

  test('la copia detta a parole', () {
    void dice(StatoServer s, String titolo, {required bool allarme, required List<String> frasi}) {
      expect(titoloCopia(s, oggi), titolo);
      expect(copiaInAllarme(s, oggi), allarme);
      expect(frasiCopia(s, oggi), frasi);
    }

    dice(
      statoBuono,
      'La copia di sicurezza funziona',
      allarme: false,
      frasi: [
        "L'ultima è di oggi alle 3:12, nel cloud. Ne conserva 9.",
        'Una è stata riaperta e controllata il 3 gennaio.',
      ],
    );
    dice(
      const StatoServer(),
      'La copia di sicurezza non è attiva',
      allarme: true,
      frasi: [
        'I dati stanno solo sulla scheda del Raspberry: se si rompe si perdono. Per accenderla serve un posto nel cloud.',
      ],
    );
    dice(
      const StatoServer(copiaAttiva: true),
      'La copia di sicurezza funziona',
      allarme: false,
      frasi: ['Non ne ha ancora fatta una: la prima parte tra qualche minuto.'],
    );

    StatoServer del(int giorno) =>
        StatoServer(copiaAttiva: true, dove: 'cartella', copie: 1, ultima: DateTime(2027, 1, giorno, 1, 5));
    // una notte saltata può capitare, tre no
    expect(titoloCopia(del(14), oggi), 'La copia di sicurezza funziona');
    dice(
      del(8),
      'La copia di sicurezza è ferma',
      allarme: true,
      frasi: [
        "L'ultima è di venerdì 8 all'1:05, in una cartella. Ne conserva una.",
        'Nessuna è stata ancora riaperta per controllarla.',
      ],
    );
  });

  testWidgets('si esce', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    await tocca(tester, find.bySemanticsLabel('Profilo'));
    await tocca(tester, find.text('Esci'));
    expect(find.byType(AccessoPage), findsOneWidget);
    expect(find.text('Esci'), findsNothing);
  });

  testWidgets('con qualcosa da inviare si avvisa prima di uscire', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(
      tester,
      coda: FintaCoda([Operazione(n: 1, dopo: conad), Operazione(n: 2, dopo: bar)]),
    );
    await tocca(tester, find.bySemanticsLabel('Profilo'));
    await tocca(tester, find.text('Esci'));
    expect(find.text('2 spese non sono ancora partite'), findsOneWidget);
    expect(find.text('Restano su questo telefono e partono quando rientri con lo stesso account.'), findsOneWidget);
    await foto(tester, 'profilo/05 uscire con la coda 390x844');
    await tocca(tester, find.text('Resta'));
    expect(find.text('Esci'), findsOneWidget);
    await tocca(tester, find.text('Esci'));
    await tocca(tester, find.text('Esci lo stesso'));
    expect(find.byType(AccessoPage), findsOneWidget);
  });

  test('A6 · quello che non è ancora partito, detto a parole', () {
    expect(nonPartite(1, 0), 'Una spesa non è ancora partita');
    expect(nonPartite(2, 0), '2 spese non sono ancora partite');
    expect(nonPartite(0, 1), 'Uno scontrino non è ancora partito');
    expect(nonPartite(0, 3), '3 scontrini non sono ancora partiti');
    expect(nonPartite(1, 1), 'Una spesa e uno scontrino non sono ancora partiti');
    expect(nonPartite(2, 1), '2 spese e uno scontrino non sono ancora partiti');
  });

  testWidgets('A6 · si avvisa anche per le foto degli scontrini', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, inoltre: [codaFotoProvider.overrideWith(() => FintaCodaFoto(1))]);
    await tocca(tester, find.bySemanticsLabel('Profilo'));
    await tocca(tester, find.text('Esci'));
    expect(find.text('Uno scontrino non è ancora partito'), findsOneWidget);
    expect(find.text('Resta su questo telefono e parte quando rientri con lo stesso account.'), findsOneWidget);
    await tocca(tester, find.text('Resta'));
    expect(find.text('Esci'), findsOneWidget);
  });

  testWidgets('R7 · che gli scontrini si compilano a mano si dice solo se il server lo dice', (tester) async {
    schermo(tester, const Size(390, 844));
    for (final (lettura, siDice) in [(false, true), (true, false), (null, false)]) {
      await apri(
        tester,
        stato: () async => StatoServer(versione: '0.1.0', copiaAttiva: true, lettura: lettura),
      );
      await tocca(tester, find.bySemanticsLabel('Profilo'));
      expect(find.text('Gli scontrini si compilano a mano'), siDice ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('lo stato si legge anche da un servizio che non parla ancora di lettura', () {
    const copia = {'attiva': false, 'dove': null, 'ultima': null, 'byte': 0, 'copie': 0, 'prova': null, 'errore': null};
    expect(StatoServer.daJson({'versione': '0.1.0', 'copia': copia}).lettura, isNull);
    expect(StatoServer.daJson({'versione': '0.1.0', 'copia': copia, 'lettura': false}).lettura, isFalse);
  });
}
