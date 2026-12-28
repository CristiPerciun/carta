// «Esporta tutto», nel foglio del Profilo (K6).
import 'package:carta/accesso/accesso_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../progetti/server_progetti.dart';

Future<void> apriIlProfilo(WidgetTester tester) => tocca(tester, find.bySemanticsLabel('Profilo'));

/// Tocca senza aspettare che finisca: quello che ha chiesto è ancora in viaggio.
Future<void> avvia(WidgetTester tester, String scritta) async {
  await tester.ensureVisible(find.text(scritta));
  await tester.pumpAndSettle();
  await tester.tap(find.text(scritta));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  inOgniMisura('K6: ci sta tutto, prima e dopo', (tester, misura) async {
    await AppVera(serverDeiDisegni().server).apri(tester, '/');
    await apriIlProfilo(tester);
    await foto(tester, 'esporta/01 profilo $misura');
    await tocca(tester, find.text('Esporta tutto'));
    expect(
      find.text('Spese, progetti, ricorrenti, articoli e garanzie in tabelle, più tutti i documenti.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Pronta: salva o condividi'));
    await assesta(tester);
    await foto(tester, 'esporta/02 pronta $misura');
  });

  testWidgets('K6: uno zip con tutto, con la data nel nome', (tester) async {
    schermo(tester, const Size(390, 844));
    final app = AppVera(serverDeiDisegni().server);
    await app.apri(tester, '/');
    await apriIlProfilo(tester);
    await tocca(tester, find.text('Esporta tutto'));
    await tocca(tester, find.text('Pronta: salva o condividi'));
    expect(app.condivisi, [('Carta 2027-01-16.zip', 'PK tutto')]);
  });

  testWidgets('K6: può volerci tempo: si chiude il foglio, e tornando è pronto', (tester) async {
    schermo(tester, const Size(390, 844));
    final server = serverDeiDisegni().server, app = AppVera(server);
    await app.apri(tester, '/');
    await apriIlProfilo(tester);
    server.viaggio = const Duration(seconds: 20);
    await avvia(tester, 'Esporta tutto');
    expect(find.text('Può volerci un minuto. Se esci di qui va avanti lo stesso.'), findsOneWidget);
    await foto(tester, 'esporta/03 raccolgo 390x844');
    await tester.tap(find.bySemanticsLabel('Chiudi'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.pump(const Duration(seconds: 45));

    server.viaggio = Duration.zero;
    await apriIlProfilo(tester);
    expect(find.text('Pronta: salva o condividi'), findsOneWidget);
    expect(server.richieste.where((r) => r == 'GET /esporta.zip'), hasLength(1));

    // non resta lì per sempre: occupa memoria, e intanto si scrivono altre spese
    await tester.pump(const Duration(minutes: 10));
    await assesta(tester);
    expect(find.text('Esporta tutto'), findsOneWidget);
  });

  testWidgets('K6: senza rete lo dice, e riaprendo si ricomincia', (tester) async {
    schermo(tester, const Size(390, 844));
    final server = serverDeiDisegni().server;
    await AppVera(server).apri(tester, '/');
    await apriIlProfilo(tester);
    server.guasto = Guasto.spento;
    await tocca(tester, find.text('Esporta tutto'));
    expect(find.text('Il Raspberry non risponde: manca la rete, oppure è fermo.'), findsWidgets);
    expect(find.text('Esporta tutto'), findsOneWidget);
    server.guasto = null;
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await apriIlProfilo(tester);
    expect(find.text('Il Raspberry non risponde: manca la rete, oppure è fermo.'), findsNothing);
  });

  testWidgets('quello che era pronto non resta a chi entra dopo', (tester) async {
    schermo(tester, const Size(390, 844));
    final server = serverDeiDisegni().server;
    await AppVera(server).apri(tester, '/');
    await apriIlProfilo(tester);
    await tocca(tester, find.text('Esporta tutto'));
    await tocca(tester, find.text('Esci'));
    expect(find.byType(AccessoPage), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, email);
    await tester.enterText(find.byType(TextField).last, 'giusta');
    await tocca(tester, find.text('Entra'));
    await apriIlProfilo(tester);
    expect(find.text('Esporta tutto'), findsOneWidget);
    expect(find.text('Pronta: salva o condividi'), findsNothing);
  });
}
