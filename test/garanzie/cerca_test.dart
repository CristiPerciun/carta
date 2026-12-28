// G11: le garanzie si trovano da «Cerca», con il nome, il modello o la matricola.
import 'package:carta/garanzie/garanzia_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_garanzie.dart';

Future<void> cerca(WidgetTester tester, String testo) async {
  await tester.enterText(find.byType(TextField), testo);
  await tester.pump(const Duration(milliseconds: 400));
  await assesta(tester);
}

void main() {
  inOgniMisura('G11: ci sta tutto', (tester, misura) async {
    await AppVera(serverDelleGaranzie().server).apri(tester, '/cerca');
    await cerca(tester, 'stov');
    expect(find.text('1 garanzia'), findsOneWidget);
    expect(find.text('In garanzia fino al 4 dicembre 2028'), findsOneWidget);
    await foto(tester, 'garanzie/30 cerca $misura');
  });

  testWidgets('G11: con la matricola si trova, e toccandola si apre', (tester) async {
    schermo(tester, const Size(390, 844));
    await AppVera(serverDelleGaranzie().server).apri(tester, '/cerca');
    await cerca(tester, '0324');
    await tocca(tester, find.text('Lavastoviglie'));
    expect(find.byType(GaranziaPage), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    expect(indirizzoDi(tester), '/cerca');
    await cerca(tester, 'a');
    await cerca(tester, 'zz');
    expect(find.textContaining('Niente con queste parole'), findsOneWidget);
    await cerca(tester, 'stampante');
    expect(find.text("Finita a settembre, il libretto c'è"), findsOneWidget);
  });
}
