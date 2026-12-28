import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/spese/elenco_page.dart';
import 'package:carta/spese/nuova_page.dart';

import 'attrezzi.dart';

void main() {
  for (final (i, (indirizzo, titolo)) in const [
    ('/progetti', 'Progetti'),
    ('/ricorrenti', 'Ricorrenti'),
    ('/cerca', 'Cerca'),
  ].indexed) {
    inOgniMisura('ci sta tutto, $titolo', (tester, misura) async {
      await apri(tester, indirizzo: indirizzo);
      // «Progetti» è anche il nome di una linguetta
      expect(find.text(titolo), findsNWidgets(titolo == 'Progetti' ? 2 : 1));
      await foto(tester, 'barra/0${i + 1} $titolo $misura');
    });
  }

  inOgniMisura('ci sta tutto, una pagina che non esiste', (tester, misura) async {
    await apri(tester, indirizzo: '/spese/2027-13');
    expect(find.text("Questa pagina non c'è"), findsOneWidget);
    await foto(tester, 'barra/04 non esiste $misura');
    await tocca(tester, find.text('Vai al mese'));
    expect(find.byType(MesePage), findsOneWidget);
  });

  testWidgets('la barra porta alle cinque parti', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    for (final (nome, indirizzo) in const [
      ('Progetti', '/progetti'),
      ('Ricorrenti', '/ricorrenti'),
      ('Cerca', '/cerca'),
      ('Mese', '/'),
    ]) {
      await tocca(tester, find.bySemanticsLabel(nome).last);
      expect(indirizzoDi(tester), indirizzo);
    }
    await tocca(tester, find.bySemanticsLabel('Nuova spesa'));
    expect(find.byType(NuovaPage), findsOneWidget);
    expect(indirizzoDi(tester), '/nuova');
  });

  testWidgets('ogni parte resta com\'era quando ci si torna', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    await tester.drag(find.byType(MesePage), const Offset(0, -200));
    await assesta(tester);
    final prima = tester.getTopLeft(find.text('Ultime spese'));
    await tocca(tester, find.bySemanticsLabel('Cerca'));
    await tocca(tester, find.bySemanticsLabel('Mese'));
    expect(tester.getTopLeft(find.text('Ultime spese')), prima);
  });

  testWidgets('la frase in basso di prima non copre il pulsante della pagina che si apre', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    avvisa(ScaffoldMessenger.of(tester.element(find.byType(MesePage))), 'Nuovo progetto: Soffitta');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Nuovo progetto: Soffitta'), findsOneWidget);
    await tocca(tester, find.text('Scrivi'));
    expect(find.byType(NuovaPage), findsOneWidget);
    expect(find.text('Nuovo progetto: Soffitta'), findsNothing);
  });

  testWidgets('«Nuova spesa» si apre sopra la parte dove si è, e chiudendola si resta lì', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/progetti');
    await tocca(tester, find.bySemanticsLabel('Nuova spesa'));
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    expect(indirizzoDi(tester), '/progetti');
  });

  testWidgets("toccando «Mese» dall'elenco si torna alla prima pagina", (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/spese/2026-12');
    expect(find.byType(ElencoPage), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Mese'));
    expect(find.byType(ElencoPage), findsNothing);
    expect(indirizzoDi(tester), '/');
  });

  testWidgets('la pagina nuova compare da quella che si vede, senza salti', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester);
    await tester.tap(find.bySemanticsLabel('Nuova spesa'));
    await tester.pump();
    await tester.pump();
    double velo() => tester
        .widgetList<FadeTransition>(find.ancestor(of: find.byType(NuovaPage), matching: find.byType(FadeTransition)))
        .map((f) => f.opacity.value)
        .reduce((a, b) => a * b);
    expect(velo(), 0, reason: 'il primo fotogramma è quello di prima');
    await tester.pump(const Duration(milliseconds: 90));
    expect(velo(), inExclusiveRange(0, 1));
    await assesta(tester);
    expect(velo(), 1);
  });

  testWidgets('chi ha chiesto meno movimento non ne vede', (tester) async {
    schermo(tester, const Size(390, 844));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    await apri(tester);
    await tester.tap(find.bySemanticsLabel('Nuova spesa'));
    await tester.pump();
    await tester.pump();
    final veli = tester.widgetList<FadeTransition>(
      find.ancestor(of: find.byType(NuovaPage), matching: find.byType(FadeTransition)),
    );
    expect(veli.every((f) => f.opacity.value == 1), isTrue);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, const Size(390, 844));
    for (final indirizzo in ['/', '/spese/2027-01', '/nuova', '/spesa/2027-01/conad', '/progetti']) {
      await apri(tester, indirizzo: indirizzo);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline), reason: indirizzo);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: indirizzo);
      await tester.pumpWidget(const SizedBox());
    }
    await apri(tester, sessione: FintaSessione(Future.value()));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
