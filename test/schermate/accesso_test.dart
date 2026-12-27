import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/accesso/accesso_page.dart';
import 'package:quaderno_app/accesso/sessione.dart';
import 'package:quaderno_app/comune/rete.dart';
import 'package:quaderno_app/mese/mese_page.dart';
import 'package:quaderno_app/spese/correggi_page.dart';
import 'package:quaderno_app/spese/elenco_page.dart';

import 'attrezzi.dart';

const sbagliata = ErroreRete(TipoErrore.sessione, 'Email o password non giuste.');

FintaSessione fuori({Object? rifiuto}) => FintaSessione(Future.value(), rifiuto: rifiuto);

Future<void> compila(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
  await tester.enterText(find.byType(TextField).last, 'inventata');
}

void main() {
  inOgniMisura('ci sta tutto', (tester, misura) async {
    await apri(tester, sessione: fuori());
    expect(find.byType(AccessoPage), findsOneWidget);
    await foto(tester, 'accesso/01 vuoto $misura');
  });

  inOgniMisura("ci sta tutto, con un errore e la tastiera", (tester, misura) async {
    const lungo = ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');
    await apri(tester, sessione: fuori(rifiuto: lungo));
    await compila(tester);
    tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
    await assesta(tester);
    await tocca(tester, find.text('Entra'));
    expect(find.text(lungo.messaggio), findsOneWidget);
    await foto(tester, 'accesso/02 errore e tastiera $misura');
  });

  testWidgets('si entra, e intanto non si può premere due volte', (tester) async {
    schermo(tester, const Size(390, 844));
    final sessione = fuori();
    await apri(tester, sessione: sessione);
    await compila(tester);
    await tester.tap(find.text('Entra'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Entro…'), findsOneWidget);
    await foto(tester, 'accesso/03 mentre entra 390x844');
    await tester.tap(find.text('Entro…'));
    await assesta(tester);
    expect(sessione.provati, [('prova@casa.test', 'inventata')]);
    expect(find.byType(MesePage), findsOneWidget);
  });

  testWidgets('se la password è sbagliata lo dice, e resta quello che era scritto', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, sessione: fuori(rifiuto: sbagliata));
    await compila(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await assesta(tester);
    expect(find.text(sbagliata.messaggio), findsOneWidget);
    expect(find.text('prova@casa.test'), findsOneWidget);
    expect(find.byType(AccessoPage), findsOneWidget);
    await foto(tester, 'accesso/04 sbagliata 390x844');
  });

  testWidgets('senza email o password non si prova nemmeno', (tester) async {
    schermo(tester, const Size(390, 844));
    final sessione = fuori();
    await apri(tester, sessione: sessione);
    await tocca(tester, find.text('Entra'));
    expect(find.text("Servono l'email e la password."), findsOneWidget);
    expect(sessione.provati, isEmpty);
  });

  testWidgets('la password si può vedere', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, sessione: fuori());
    await compila(tester);
    TextField password() => tester.widget<TextField>(find.byType(TextField).last);
    expect(password().obscureText, isTrue);
    await tocca(tester, find.bySemanticsLabel('Mostra la password'));
    expect(password().obscureText, isFalse);
    await tocca(tester, find.bySemanticsLabel('Nascondi la password'));
    expect(password().obscureText, isTrue);
  });

  testWidgets('il gestore delle password sa che cosa mettere', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, sessione: fuori());
    final campi = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(campi.first.autofillHints, contains(AutofillHints.username));
    expect(campi.last.autofillHints, contains(AutofillHints.password));
    expect(find.ancestor(of: find.byType(TextField).first, matching: find.byType(AutofillGroup)), findsOneWidget);
  });

  group('dopo essere entrati si va dove si stava andando:', () {
    testWidgets("l'elenco di un mese", (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/spese/2026-12', sessione: fuori());
      expect(indirizzoDi(tester), '/accesso?da=%2Fspese%2F2026-12');
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(find.byType(ElencoPage), findsOneWidget);
      expect(find.text('Dicembre'), findsOneWidget);
    });

    testWidgets('una spesa', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/spesa/2027-01/bar', sessione: fuori());
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(find.byType(CorreggiPage), findsOneWidget);
      // aperta da sola: chiudendola si va al mese
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('il mese, se non si andava da nessuna parte', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, sessione: fuori());
      expect(indirizzoDi(tester), '/accesso');
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(indirizzoDi(tester), '/');
    });

    testWidgets("mai fuori dall'app", (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/accesso?da=https%3A%2F%2Fesempio.test', sessione: fuori());
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(indirizzoDi(tester), '/');
    });
  });

  testWidgets('finché non si sa chi è entrato non si mostra niente, poi si va dritti al posto giusto', (tester) async {
    schermo(tester, const Size(390, 844));
    final lenta = Future<Sessione?>.delayed(const Duration(milliseconds: 400), () => io);
    await apri(tester, indirizzo: '/spese/2027-01', sessione: FintaSessione(lenta), aspetta: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(AccessoPage), findsNothing);
    expect(find.byType(ElencoPage), findsNothing);
    await assesta(tester);
    expect(find.byType(ElencoPage), findsOneWidget);
  });
}
