// La lista dei progetti, e il foglio con cui se ne crea o se ne corregge uno.
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/progetti/progetti_page.dart';
import 'package:carta/progetti/progetto_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_progetti.dart';

const telefono = Size(390, 844);

Finder nome() => find.byType(TextField).at(0);
Finder budget() => find.byType(TextField).at(1);
Finder nota() => find.byType(TextField).at(2);

bool acceso(WidgetTester tester, String pulsante) =>
    tester.widget<Pulsante>(find.widgetWithText(Pulsante, pulsante)).onTap != null;

Future<void> scrivi(WidgetTester tester, Finder dove, String testo) async {
  await tester.enterText(dove, testo);
  await assesta(tester);
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('P2 e P4: la lista dei disegni', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti');
      expect(find.text('Costo di tutti i lavori'), findsOneWidget);
      expect(find.text('€\u00A07.951,70'), findsOneWidget);
      expect(find.text('2026 7.282,70', findRichText: true), findsOneWidget);
      expect(find.text('2027 669,00', findRichText: true), findsOneWidget);
      expect(find.text('restano €\u00A03.107,40 di 4.500'), findsOneWidget);
      expect(find.text('budget €\u00A0800'), findsOneWidget);
      expect(find.text('Finito a ottobre'), findsOneWidget);
      expect(find.text('€\u00A0240,50 oltre i 6.000'), findsOneWidget);
      expect([
        for (final p in ['31%', '16%', '0%', '104%']) find.text(p).evaluate().length,
      ], everyElement(1));
      await foto(tester, 'progetti/01 lista $misura');
    });

    inOgniMisura('nomi lunghi, senza budget, tanti anni', (tester, misura) async {
      final s = serverVuoto();
      s.server
        ..mettiProgetto('a', 'Ristrutturazione del bagno grande e del corridoio al piano di sopra', budget: 123456789)
        ..mettiProgetto('b', 'Senza budget')
        ..mettiProgetto('c', 'Appena oltre', budget: 100000);
      for (final (i, anno) in [2019, 2020, 2021, 2022, 2023, 2024, 2025, 2026].indexed) {
        s.server.mettiSpesa(spesa('a$i', 9999900 + i, data: DateTime(anno, 3, 3), progetto: 'a'));
      }
      s.server
        ..mettiSpesa(spesa('b1', 45600, progetto: 'b'))
        ..mettiSpesa(spesa('c1', 100100, progetto: 'c'));
      await AppVera(s.server).apri(tester, '/progetti');
      expect(find.text('senza budget'), findsOneWidget);
      expect(find.text('€\u00A0456,00'), findsOneWidget);
      expect(find.text('€\u00A01,00 oltre i 1.000'), findsOneWidget);
      await foto(tester, 'progetti/02 nomi lunghi $misura');
    });

    inOgniMisura('ancora nessun progetto', (tester, misura) async {
      await AppVera(serverVuoto().server).apri(tester, '/progetti');
      expect(find.text('Ancora nessun progetto'), findsOneWidget);
      await foto(tester, 'progetti/03 nessuno $misura');
      await tocca(tester, find.text('Crea il primo'));
      expect(find.text('Nuovo progetto'), findsOneWidget);
    });

    inOgniMisura('mai arrivati, e il Raspberry non risponde', (tester, misura) async {
      final server = serverDeiDisegni().server..guasto = Guasto.spento;
      final app = AppVera(server);
      await app.apri(tester, '/progetti');
      expect(find.text('I progetti non arrivano'), findsOneWidget);
      await foto(tester, 'progetti/04 non arrivano $misura');
      server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Bagno'), findsOneWidget);
    });

    inOgniMisura('gli ultimi visti, e il Raspberry non risponde', (tester, misura) async {
      final server = serverDeiDisegni().server, prima = AppVera(server);
      await prima.apri(tester, '/progetti');
      await tester.pumpWidget(const SizedBox());
      server.guasto = Guasto.spento;
      await AppVera(server, deposito: prima.telefono.deposito).apri(tester, '/progetti');
      expect(find.text('Il Raspberry non risponde: questi sono gli ultimi dati visti'), findsOneWidget);
      expect(find.text('2027 669,00', findRichText: true), findsOneWidget);
      await foto(tester, 'progetti/05 ultimi visti $misura');
    });

    inOgniMisura('P1: il foglio di un progetto nuovo', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      expect(acceso(tester, 'Crea il progetto'), isFalse);
      await foto(tester, 'progetti/06 nuovo $misura');
      await scrivi(tester, budget(), '1.200');
      expect(find.text('Manca il nome'), findsOneWidget);
      await scrivi(tester, nome(), 'Soffitta');
      expect(find.text('Manca il nome'), findsNothing);
      await foto(tester, 'progetti/07 nuovo scritto $misura');
    });

    inOgniMisura('P1: con la tastiera aperta si arriva a tutto', (tester, misura) async {
      tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await scrivi(tester, nome(), 'Soffitta');
      await foto(tester, 'progetti/08 con la tastiera $misura');
      await tester.ensureVisible(find.text('Crea il progetto'));
      await tester.pumpAndSettle();
      expect(find.text('Crea il progetto').hitTestable(), findsOneWidget);
    });
  });

  testWidgets('P2: toccandone uno si apre, e «indietro» torna alla lista', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni().server).apri(tester, '/progetti');
    await tocca(tester, find.text('Garage'));
    expect(indirizzoDi(tester), '/progetti/garage');
    expect(find.byType(ProgettoPage), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    expect(indirizzoDi(tester), '/progetti');
  });

  testWidgets('P2: tirando giù si rilegge', (tester) async {
    schermo(tester, telefono);
    final server = serverDeiDisegni().server;
    await AppVera(server).apri(tester, '/progetti');
    server.mettiSpesa(spesa('altrove', 10000, progetto: 'garage')); // dal PC
    await tester.fling(find.text('Garage'), const Offset(0, 400), 1000);
    await assesta(tester);
    expect(find.text('€\u00A08.051,70'), findsOneWidget);
    expect(find.text('2027 769,00', findRichText: true), findsOneWidget);
  });

  group('P1, un progetto nuovo:', () {
    testWidgets('nome, budget e stato; poi si vede nella lista', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      expect(tester.widget<EditableText>(find.byType(EditableText).first).focusNode.hasFocus, isTrue);
      await scrivi(tester, nome(), '  Soffitta ');
      await scrivi(tester, budget(), '1.200');
      await tocca(tester, find.text('Da fare').last);
      await scrivi(tester, nota(), 'Isolare il tetto');
      await tocca(tester, find.text('Crea il progetto'));

      final nuovo = server.progetti.values.last;
      expect(
        (nuovo['nome'], nuovo['budget'], nuovo['stato'], nuovo['nota'], nuovo['fine']),
        ('Soffitta', 120000, 'da_fare', 'Isolare il tetto', null),
      );
      expect(nuovo['modificato'], inizio.millisecondsSinceEpoch);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Nuovo progetto: Soffitta'), findsOneWidget);
      expect(find.text('Soffitta'), findsOneWidget);
      expect(find.text('budget €\u00A01.200'), findsOneWidget);
    });

    testWidgets('il budget può mancare, ma se c\'è dev\'essere un importo', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await scrivi(tester, nome(), 'Soffitta');
      for (final storto in ['tanto', '0', '99.999.999']) {
        await scrivi(tester, budget(), storto);
        await tocca(tester, find.text('Crea il progetto'));
        expect(find.text('Scrivi il budget come un importo, per esempio 4.500'), findsOneWidget, reason: storto);
      }
      expect(server.progetti, hasLength(4));
      await scrivi(tester, budget(), '');
      await tocca(tester, find.text('Crea il progetto'));
      expect((server.progetti.values.last['nome'], server.progetti.values.last['budget']), ('Soffitta', null));
    });

    testWidgets('se il Raspberry non risponde lo dice, quello che è scritto resta, e riprovando non nasce due volte', (
      tester,
    ) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await scrivi(tester, nome(), 'Soffitta');
      server.prossimi.add(Guasto.risposta); // arriva, ma non si sa
      await tocca(tester, find.text('Crea il progetto'));
      expect(find.text('Il Raspberry non risponde: manca la rete, oppure è fermo.'), findsOneWidget);
      expect(find.text('Soffitta'), findsOneWidget);
      await foto(tester, 'progetti/09 non salvato 390x844');
      await tocca(tester, find.text('Crea il progetto'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(server.progetti.values.where((p) => p['nome'] == 'Soffitta'), hasLength(1));
    });

    testWidgets('uscendo con qualcosa di scritto si chiede, comunque si esca', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti');
      // vuoto si chiude subito
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(BottomSheet), findsNothing);

      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await scrivi(tester, nome(), 'Soffitta');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      await tocca(tester, find.text('Continua a scrivere'));
      expect(find.text('Soffitta'), findsOneWidget);
      // toccando fuori dal foglio
      await tester.tapAt(const Offset(195, 40));
      await assesta(tester);
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      await tocca(tester, find.text('Butta via'));
      expect(find.byType(BottomSheet), findsNothing);
      // e la volta dopo è vuoto
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      expect(find.text('Soffitta'), findsNothing);
    });

    testWidgets("A5: se scade l'accesso, quello che si stava scrivendo si ritrova", (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await scrivi(tester, nome(), 'Soffitta');
      await scrivi(tester, budget(), '1.200');
      server.token.clear();
      await tocca(tester, find.text('Crea il progetto'));
      expect(find.byType(AccessoPage), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);

      await tester.enterText(find.byType(TextField).first, email);
      await tester.enterText(find.byType(TextField).last, 'giusta');
      await tocca(tester, find.text('Entra'));
      expect(find.byType(ProgettiPage), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      expect(find.text('Soffitta'), findsOneWidget);
      expect(find.text('1.200'), findsOneWidget);
      await tocca(tester, find.text('Crea il progetto'));
      expect(server.progetti.values.last['nome'], 'Soffitta');
    });

    testWidgets('sul computer Invio salva ed Esc chiude', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti');
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      expect(find.byType(BottomSheet), findsNothing);
      await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
      await scrivi(tester, nome(), 'Soffitta');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await assesta(tester);
      expect(server.progetti.values.last['nome'], 'Soffitta');
      debugDefaultTargetPlatformOverride = null;
    });
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, telefono);
    final app = AppVera(serverDeiDisegni().server);
    await app.apri(tester, '/progetti');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tocca(tester, find.bySemanticsLabel('Nuovo progetto'));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
