import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/spese/bozza.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/elenco_page.dart';
import 'package:carta/spese/spesa.dart';

import 'attrezzi.dart';

const indirizzo = '/spesa/2027-01/conad';
const assente = ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');

bool acceso(WidgetTester tester, String pulsante) =>
    tester.widget<Pulsante>(find.widgetWithText(Pulsante, pulsante)).onTap != null;

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('una spesa del mese', (tester, misura) async {
      await apri(tester, indirizzo: indirizzo);
      expect(find.text('Correggi la spesa'), findsOneWidget);
      expect(find.byType(TextField), findsNothing, reason: 'qui la frase non serve');
      expect(find.text('Conad'), findsOneWidget);
      expect(find.text('ieri, venerdì 15 gennaio'), findsOneWidget);
      expect(acceso(tester, 'Salva le correzioni'), isFalse);
      await foto(tester, 'correggi/01 aperta $misura');

      await tocca(tester, find.text('È una spesa'));
      expect(acceso(tester, 'Salva le correzioni'), isTrue);
      await foto(tester, 'correggi/02 corretta $misura');
    });

    inOgniMisura('una rifiutata', (tester, misura) async {
      await apri(
        tester,
        indirizzo: indirizzo,
        coda: FintaCoda([Operazione(n: 1, dopo: conad, errore: "Il progetto non c'è più: sceglilo di nuovo.")]),
      );
      expect(find.textContaining("Il progetto non c'è più"), findsOneWidget);
      await foto(tester, 'correggi/03 rifiutata $misura');
    });

    inOgniMisura('una che non si trova', (tester, misura) async {
      await apri(tester, indirizzo: '/spesa/2027-01/sparita');
      expect(find.text("Questa spesa non c'è più"), findsOneWidget);
      await foto(tester, 'correggi/04 sparita $misura');
      await tocca(tester, find.text('Torna al mese'));
      expect(find.byType(ElencoPage), findsOneWidget);
    });
  });

  testWidgets('mentre il mese arriva, e se non arriva', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: indirizzo, mese: const AsyncLoading());
    expect(find.text('Cerco la spesa…'), findsOneWidget);
  });

  testWidgets('se il mese non arriva si riprova', (tester) async {
    schermo(tester, const Size(390, 844));
    var letture = 0;
    await apri(
      tester,
      indirizzo: indirizzo,
      mese: const AsyncError(assente, StackTrace.empty),
      aggiorna: (_) async => letture++,
    );
    expect(find.text(assente.messaggio), findsOneWidget);
    await foto(tester, 'correggi/05 guasto 390x844');
    await tocca(tester, find.text('Riprova'));
    expect(letture, 1);
  });

  testWidgets('S7: si corregge e si torna dov\'eri', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    final app = await apri(tester, indirizzo: '/spese/2027-01', coda: coda);
    await tocca(tester, find.text('Bar'));
    expect(indirizzoDi(tester), '/spesa/2027-01/bar');

    await tocca(tester, find.text('Importo'));
    await tester.enterText(find.byType(TextField), '4,20');
    await tocca(tester, find.text('Fatto'));
    expect(app.read(bozzaProvider).piena, isTrue);
    await tocca(tester, find.text('Salva le correzioni'));

    expect(coda.chiamate, ['salva bar al posto di 320']);
    final op = coda.state.single;
    expect((op.prima!.importo, op.dopo!.importo, op.dopo!.descrizione), (320, 420, 'Bar'));
    expect(find.text('Corretta: Bar, €\u00A04,20'), findsOneWidget);
    expect(find.byType(CorreggiPage), findsNothing);
    expect(indirizzoDi(tester), '/spese/2027-01');
    expect(app.read(bozzaProvider).piena, isFalse);
  });

  testWidgets('rimettendo tutto com\'era non c\'è più niente da salvare né da perdere', (tester) async {
    schermo(tester, const Size(390, 844));
    final app = await apri(tester, indirizzo: indirizzo);
    await tocca(tester, find.text('È una spesa'));
    expect(app.read(bozzaProvider).piena, isTrue);
    await tocca(tester, find.text('È una spesa'));
    expect(acceso(tester, 'Salva le correzioni'), isFalse);
    expect(app.read(bozzaProvider).piena, isFalse);
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    expect(find.byType(MesePage), findsOneWidget);
  });

  testWidgets('uscendo con una correzione non salvata si chiede', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    await tocca(tester, find.text('Conad'));
    await tocca(tester, find.text('È una spesa'));
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    expect(find.text('Lasci perdere le correzioni?'), findsOneWidget);
    await tocca(tester, find.text('Continua a correggere'));
    expect(find.text('Personale'), findsOneWidget);
    await indietroDelBrowser(tester, '/');
    await tocca(tester, find.text('Lascia perdere'));
    expect(find.byType(CorreggiPage), findsNothing);
    // riaprendola è com'era
    await tocca(tester, find.text('Conad'));
    expect(find.text('Di casa'), findsOneWidget);
  });

  testWidgets('si toglie, dopo aver chiesto', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, coda: coda);
    await tocca(tester, find.text('Conad'));
    await tocca(tester, find.bySemanticsLabel('Togli la spesa'));
    expect(find.text('Conad, €\u00A042,50, ieri. Non si può tornare indietro.'), findsOneWidget);
    await foto(tester, 'correggi/06 togliere 390x844');
    await tocca(tester, find.text('Lasciala'));
    expect(coda.chiamate, isEmpty);
    await tocca(tester, find.bySemanticsLabel('Togli la spesa'));
    await tocca(tester, find.text('Toglila'));
    expect(coda.chiamate, ['togli conad']);
    expect(find.text('Tolta: Conad, €\u00A042,50'), findsOneWidget);
    expect(find.byType(CorreggiPage), findsNothing);
  });

  testWidgets('se non si salva la pagina resta com\'è', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda()..guasto = const ErroreRete(TipoErrore.guasto, 'Non riesco a salvarla.');
    await apri(tester, indirizzo: indirizzo, coda: coda);
    await tocca(tester, find.text('È una spesa'));
    await tocca(tester, find.text('Salva le correzioni'));
    expect(find.text('Non riesco a salvarla.'), findsOneWidget);
    expect(find.text('Personale'), findsOneWidget);
    expect(find.byType(CorreggiPage), findsOneWidget);
  });

  testWidgets('di un rimborso si corregge quanto, non il segno', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    final rimborso = spesa('r', 'Profilo acciaio', -2200, rimborsoDi: 'x', progetto: 'bagno');
    await apri(
      tester,
      indirizzo: '/spesa/2027-01/r',
      coda: coda,
      mese: AsyncData(VistaMese(mese: gennaio, spese: [rimborso])),
    );
    expect(find.text('−€\u00A022,00'), findsOneWidget);
    await tocca(tester, find.text('Importo'));
    expect(find.widgetWithText(TextField, '22,00'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '25');
    await tocca(tester, find.text('Fatto'));
    await tocca(tester, find.text('Salva le correzioni'));
    expect(coda.state.single.dopo!.importo, -2500);
  });

  testWidgets('una correzione che ha cambiato mese si ritrova nella coda', (tester) async {
    schermo(tester, const Size(390, 844));
    final spostata = conad.con(data: DateTime(2026, 12, 31));
    await apri(
      tester,
      indirizzo: indirizzo,
      mese: const AsyncData(VistaMese(mese: gennaio)),
      coda: FintaCoda([Operazione(n: 1, prima: conad, dopo: spostata)]),
    );
    expect(find.text('giovedì 31 dicembre 2026'), findsOneWidget);
  });

  testWidgets('se cambia mese si dice dov\'è finita', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    await tocca(tester, find.text('Conad'));
    await tocca(tester, find.text('Quando'));
    await tocca(tester, find.byIcon(Icons.chevron_left));
    await tocca(tester, find.text('31'));
    await tocca(tester, find.text('Fatto'));
    expect(find.text('giovedì 31 dicembre 2026'), findsOneWidget);
    await tocca(tester, find.text('Salva le correzioni'));
    expect(find.text('Corretta: Conad, €\u00A042,50, ora a dicembre'), findsOneWidget);
  });

  testWidgets('togliere il progetto è una correzione', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/lavabo', coda: coda);
    await tocca(tester, find.text('Progetto'));
    await tocca(tester, find.text('Nessuno'));
    await tocca(tester, find.text('Salva le correzioni'));
    expect(coda.state.single.dopo!.progetto, isNull);
    expect(coda.state.single.dopo!.ambito, Ambito.casa, reason: 'quello che si era già deciso resta');
  });

  testWidgets('P6 · la detrazione si segna sulle spese di un progetto, e se ne va con lui', (tester) async {
    schermo(tester, const Size(390, 844));
    final coda = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/lavabo', coda: coda);
    expect(find.text('No'), findsOneWidget);
    await tocca(tester, find.text('In detrazione'));
    expect(find.textContaining('Sì, tieni la carta'), findsOneWidget);
    await tocca(tester, find.text('Salva le correzioni'));
    expect(coda.state.single.dopo!.detrazione, isTrue);
    await tester.pumpWidget(const SizedBox());

    final altra = FintaCoda();
    await apri(tester, indirizzo: '/spesa/2027-01/idraulico', coda: altra);
    await tocca(tester, find.text('Progetto'));
    await tocca(tester, find.text('Nessuno'));
    expect(find.text('In detrazione'), findsNothing);
    await tocca(tester, find.text('Salva le correzioni'));
    expect((altra.state.single.dopo!.progetto, altra.state.single.dopo!.detrazione), (null, false));
    await tester.pumpWidget(const SizedBox());

    await apri(tester, indirizzo: '/spesa/2027-01/conad');
    expect(find.text('In detrazione'), findsNothing, reason: 'non è di un lavoro di casa');
  });

  testWidgets('sul computer Invio salva ed Esc chiude', (tester) async {
    sulComputer();
    schermo(tester, const Size(1280, 800));
    final coda = FintaCoda();
    await apri(tester, coda: coda);
    await tocca(tester, find.text('Conad'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await assesta(tester);
    expect(coda.chiamate, isEmpty, reason: 'non è cambiato niente');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await assesta(tester);
    expect(find.byType(CorreggiPage), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
