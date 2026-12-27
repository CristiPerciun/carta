// S9: il rimborso di una spesa senza scontrino, da «Correggi la spesa».
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/spesa.dart';

import 'attrezzi.dart';

const pieno = ErroreRete(TipoErrore.guasto, 'Non riesco a salvare su questo dispositivo: forse manca spazio.');

Spesa rimborso(String id, int importo, {String di = 'conad', DateTime? data}) =>
    spesa(id, 'Conad', importo, rimborsoDi: di, data: data ?? DateTime(2027, 1, 16));

AsyncValue<VistaMese> mese(List<Spesa> spese, [AnnoMese quale = gennaio]) =>
    AsyncData(VistaMese(mese: quale, spese: spese));

bool acceso(WidgetTester tester, String pulsante) =>
    tester.widget<Pulsante>(find.widgetWithText(Pulsante, pulsante)).onTap != null;

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('S9 · il foglio del rimborso, e quelli già segnati', (tester, misura) async {
      await apri(tester, indirizzo: '/spesa/2027-01/conad');
      await tocca(tester, find.text('Segna un rimborso'));
      expect(find.widgetWithText(TextField, '42,50'), findsOneWidget, reason: 'propone tutto quello che resta');
      expect(find.text('oggi, sabato 16 gennaio'), findsOneWidget);
      await foto(tester, 'rimborsi/01 foglio $misura');
      await tester.enterText(find.byType(TextField), '50');
      await assesta(tester);
      await tocca(tester, find.text('Segna il rimborso'));
      expect(find.text('Al massimo €\u00A042,50: è quello che resta'), findsOneWidget);
      await foto(tester, 'rimborsi/02 troppo $misura');
      await tester.enterText(find.byType(TextField), '20');
      await assesta(tester);
      await tocca(tester, find.text('Segna il rimborso di €\u00A020,00'));
      expect(find.text('−20,00'), findsOneWidget);
      expect(find.text('Segna un altro rimborso'), findsOneWidget);
      await foto(tester, 'rimborsi/03 segnato $misura');
    });

    inOgniMisura('S9 · con la tastiera aperta, e il rimborso aperto da solo', (tester, misura) async {
      await apri(tester, indirizzo: '/spesa/2027-01/r', mese: mese([rimborso('r', -2000), conad]));
      expect(find.text('Correggi il rimborso'), findsOneWidget);
      expect(find.text('Segna un rimborso'), findsNothing);
      await foto(tester, 'rimborsi/04 aperto da solo $misura');
      await tester.pumpWidget(const SizedBox());
      tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
      await apri(tester, indirizzo: '/spesa/2027-01/conad');
      await tocca(tester, find.text('Segna un rimborso'));
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      await foto(tester, 'rimborsi/05 foglio con la tastiera $misura');
    });
  });

  testWidgets('S9 · nasce una spesa negativa legata a lei, e si resta sulla pagina', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/lavabo', coda: coda);
    await tocca(tester, find.text('Segna un rimborso'));
    await tester.enterText(find.byType(TextField), '39,90');
    await assesta(tester);
    await tocca(tester, find.text('Quando').last);
    await tocca(tester, find.text('14').last);
    await tocca(tester, find.text('Fatto'));
    await tocca(tester, find.text('Segna il rimborso di €\u00A039,90'));

    final r = coda.state.single.dopo!;
    expect((r.importo, r.rimborsoDi, r.data), (-3990, 'lavabo', DateTime(2027, 1, 14)));
    expect((r.descrizione, r.categoria, r.ambito, r.progetto), ('Mobile lavabo', 'casa', Ambito.casa, 'bagno'));
    expect((r.scontrino, r.detrazione), (null, false));
    expect(r.id, isNot('lavabo'));
    expect(find.text('Rimborso segnato: Mobile lavabo, €\u00A039,90'), findsOneWidget);
    expect(find.byType(CorreggiPage), findsOneWidget);
    expect(find.text('Giovedì 14'), findsOneWidget);
  });

  testWidgets('S9 · al massimo quello che resta, contando gli altri; finito quello non si segna più', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/spesa/2027-01/conad', mese: mese([rimborso('r', -3000), conad]));
    await tocca(tester, find.text('Segna un altro rimborso'));
    expect(find.widgetWithText(TextField, '12,50'), findsOneWidget);
    expect(find.text('Restano €\u00A012,50 di 42,50'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '12,51');
    await assesta(tester);
    await tocca(tester, find.text('Segna il rimborso'));
    expect(find.textContaining('Al massimo €\u00A012,50'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '12,50');
    await assesta(tester);
    await tocca(tester, find.text('Segna il rimborso di €\u00A012,50'));
    expect(find.textContaining('Segna un'), findsNothing);
    expect(find.text('−30,00'), findsOneWidget);
    expect(find.text('−12,50'), findsOneWidget);
  });

  testWidgets('S9 · si trovano anche quelli dei mesi dopo', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(
      tester,
      indirizzo: '/spesa/2026-10/vecchia',
      giornoDiOggi: oggi,
      altri: {
        const AnnoMese(2026, 10): mese([
          spesa('vecchia', 'Conad', 5000, data: DateTime(2026, 10, 3)),
        ], const AnnoMese(2026, 10)),
        const AnnoMese(2026, 11): mese([
          rimborso('b', -1000, di: 'vecchia', data: DateTime(2026, 11, 20)),
        ], const AnnoMese(2026, 11)),
      },
      mese: mese([rimborso('a', -1500, di: 'vecchia'), rimborso('altro', -100)]),
    );
    expect(find.text('−15,00'), findsOneWidget);
    expect(find.text('−10,00'), findsOneWidget);
    expect(find.text('−1,00'), findsNothing, reason: "è di un'altra spesa");
    // dal più recente
    expect(tester.getTopLeft(find.text('−15,00')).dy, lessThan(tester.getTopLeft(find.text('−10,00')).dy));
    await tocca(tester, find.text('Segna un altro rimborso'));
    expect(find.widgetWithText(TextField, '25,00'), findsOneWidget);
  });

  testWidgets('S9 · finché un mese non è arrivato non si sa quanto resta, e si aspetta; senza rete no', (tester) async {
    schermo(tester, const Size(390, 844));
    final vecchia = spesa('vecchia', 'Conad', 5000, data: DateTime(2026, 12, 3));
    for (final (gennaioArriva, siApre) in [
      (const AsyncLoading<VistaMese>(), false),
      (const AsyncError<VistaMese>(pieno, StackTrace.empty), true),
    ]) {
      await apri(
        tester,
        indirizzo: '/spesa/2026-12/vecchia',
        mese: gennaioArriva,
        altri: {
          dicembre: mese([vecchia], dicembre),
        },
      );
      await tocca(tester, find.text('Segna un rimborso'));
      expect(find.byType(TextField), siApre ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('S9 · un rimborso non viene prima della sua spesa', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/conad', coda: coda);
    await tocca(tester, find.text('Segna un rimborso'));
    await tocca(tester, find.text('Quando').last);
    await tocca(tester, find.text('4').last);
    await tocca(tester, find.text('Fatto'));
    await tocca(tester, find.text('Segna il rimborso di €\u00A042,50'));
    expect(find.text('La spesa è più recente: ieri, venerdì 15 gennaio'), findsOneWidget);
    expect(coda.chiamate, isEmpty);
  });

  testWidgets('S9 · se il telefono non riesce a salvarlo lo dice, e riprovando non diventa doppio', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda()..guasto = pieno;
    await apri(tester, indirizzo: '/spesa/2027-01/conad', coda: coda);
    await tocca(tester, find.text('Segna un rimborso'));
    await tocca(tester, find.text('Segna il rimborso di €\u00A042,50'));
    expect(find.text(pieno.messaggio), findsOneWidget);
    coda.guasto = null;
    await tocca(tester, find.text('Segna il rimborso di €\u00A042,50'));
    expect(coda.chiamate, hasLength(2));
    expect(coda.chiamate.toSet(), hasLength(1), reason: 'lo stesso id');
  });

  testWidgets('S9 · un rimborso si toglie, dopo aver chiesto', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/conad', coda: coda, mese: mese([rimborso('r', -2000), conad]));
    await tocca(tester, find.bySemanticsLabel('Togli il rimborso di €\u00A020,00'));
    expect(find.text('Togli questo rimborso?'), findsOneWidget);
    expect(find.text('€\u00A020,00, oggi. Non si può tornare indietro.'), findsOneWidget);
    await foto(tester, 'rimborsi/06 togliere 390x844');
    await tocca(tester, find.text('Lascialo'));
    expect(coda.chiamate, isEmpty);
    await tocca(tester, find.bySemanticsLabel('Togli il rimborso di €\u00A020,00'));
    await tocca(tester, find.text('Toglilo'));
    expect(coda.chiamate, ['togli r']);
    expect(find.text('Tolto il rimborso di €\u00A020,00'), findsOneWidget);
    expect(find.byType(CorreggiPage), findsOneWidget);
  });

  testWidgets('S9 · togliendo la spesa si dice che se ne vanno anche i suoi rimborsi', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/spesa/2027-01/conad', mese: mese([rimborso('r', -2000), conad]));
    await tocca(tester, find.bySemanticsLabel('Togli la spesa'));
    expect(
      find.text(
        'Conad, €\u00A042,50, ieri. Se ne va anche il suo rimborso di €\u00A020,00. Non si può tornare indietro.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await apri(
      tester,
      indirizzo: '/spesa/2027-01/conad',
      mese: mese([rimborso('r', -2000), rimborso('s', -100), conad]),
    );
    await tocca(tester, find.bySemanticsLabel('Togli la spesa'));
    expect(find.textContaining('Se ne vanno anche i suoi 2 rimborsi.'), findsOneWidget);
  });

  testWidgets('S9 · la spesa non può valere meno di quello che è tornato indietro', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/conad', coda: coda, mese: mese([rimborso('r', -2000), conad]));
    await tocca(tester, find.text('Importo'));
    await tester.enterText(find.byType(TextField), '19,99');
    await tocca(tester, find.text('Fatto'));
    expect(find.text("Ha già dei rimborsi: l'importo non può essere meno di quelli"), findsOneWidget);
    expect(acceso(tester, 'Salva le correzioni'), isFalse);
    await tocca(tester, find.text('Importo'));
    await tester.enterText(find.byType(TextField), '20');
    await tocca(tester, find.text('Fatto'));
    await tocca(tester, find.text('Salva le correzioni'));
    expect(coda.state.single.dopo!.importo, 2000);
  });

  testWidgets('S9 · un rimborso aperto da solo tiene il segno, il progetto, e non supera la spesa', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/r', coda: coda, mese: mese([rimborso('r', -2000), conad]));
    await tocca(tester, find.text('Progetto'));
    await tocca(tester, find.text('Garage'));
    expect(find.text('Un rimborso resta nel progetto della sua spesa'), findsOneWidget);
    expect(acceso(tester, 'Salva le correzioni'), isFalse);

    await tocca(tester, find.text('Importo'));
    await tester.enterText(find.byType(TextField), '42,51');
    await tocca(tester, find.text('Fatto'));
    expect(find.text('Della sua spesa restano €\u00A042,50'), findsOneWidget);
    expect(acceso(tester, 'Salva le correzioni'), isFalse);
    await tocca(tester, find.text('Importo'));
    await tester.enterText(find.byType(TextField), '42,50');
    await tocca(tester, find.text('Fatto'));
    expect(find.text('Non ancora salvato'), findsOneWidget);
    await tocca(tester, find.text('Salva le correzioni'));
    expect((coda.state.single.dopo!.importo, coda.state.single.dopo!.rimborsoDi), (-4250, 'conad'));
  });

  testWidgets('S9 · dove il rimborso non va segnato da qui', (tester) async {
    schermo(tester, const Size(390, 844));
    // viene da uno scontrino: si rende da lì, articolo per articolo
    final daScontrino = Spesa.daJson({...conad.toJson(), 'scontrino': 's'});
    await apri(tester, indirizzo: '/spesa/2027-01/conad', mese: mese([daScontrino]));
    expect(find.text('Segna un rimborso'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    // il server non l'ha voluta: non vorrebbe nemmeno il rimborso
    await apri(
      tester,
      indirizzo: '/spesa/2027-01/conad',
      coda: FintaCoda([Operazione(n: 1, dopo: conad, errore: 'Così non va.')]),
    );
    expect(find.text('Segna un rimborso'), findsNothing);
  });

  testWidgets('S9 · quello che si toccava prima si tocca ancora, ed è grande abbastanza', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/spesa/2027-01/conad', mese: mese([rimborso('r', -2000), conad]));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
