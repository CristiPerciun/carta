// La pagina Anno e l'elenco di una categoria, dentro l'app vera (rami T1-T6).
import 'package:carta/anno/anno_page.dart';
import 'package:carta/anno/categoria_page.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/tema.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/mese/riquadri.dart';
import 'package:carta/progetti/progetti_page.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/nuova_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_anni.dart';

const telefono = Size(390, 844);

Finder riga(String nome) => find.bySemanticsLabel(RegExp('^$nome, '));
Finder anno(int n) => find.bySemanticsLabel(RegExp('^$n, '));

/// I colori delle barre in alto, una per anno.
List<Color?> colori(WidgetTester tester) => [
  for (final n in [2023, 2024, 2025, 2026, 2027])
    (tester
                .widget<AnimatedContainer>(find.descendant(of: anno(n), matching: find.byType(AnimatedContainer)).last)
                .decoration!
            as BoxDecoration)
        .color,
];

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('T1: gli anni dei disegni', (tester, misura) async {
      await AppVera(serverDeiDisegni()).apri(tester, '/anno');
      expect(find.text('2027'), findsWidgets);
      expect(find.text('FINO AL 16 GENNAIO'), findsOneWidget);
      expect(find.text('€\u00A0130'), findsOneWidget);
      expect(find.text('70 in più del 2026, allo stesso giorno'), findsOneWidget);
      expect(find.text('Per categoria'), findsOneWidget);
      expect(riga('Alimentari'), findsOneWidget);
      await foto(tester, 'anno/01 in corso $misura');
      await tocca(tester, anno(2025));
      expect(find.text('€\u00A060.205'), findsOneWidget);
      expect(find.text('Senza i progetti 17.905 · 2.525 in più del 2024'), findsOneWidget);
      await foto(tester, 'anno/02 con un progetto grande $misura');
      await tester.drag(find.byType(AnnoPage), const Offset(0, -2000));
      await assesta(tester);
      expect(find.text('42.300').hitTestable(), findsOneWidget);
      await foto(tester, 'anno/03 in fondo $misura');
    });

    inOgniMisura('T3: il primo anno, cominciato a metà', (tester, misura) async {
      await AppVera(serverDeiDisegni()).apri(tester, '/anno/2023');
      expect(find.text('DA GIUGNO'), findsOneWidget);
      expect(find.text('da giu'), findsOneWidget);
      expect(find.text('Nessuna spesa nei progetti'), findsOneWidget);
      expect(find.textContaining('del 2022'), findsNothing);
      await foto(tester, 'anno/04 il primo $misura');
    });

    inOgniMisura('tanti anni, e cifre lunghe', (tester, misura) async {
      final server = serverVuoto()..mettiProgetto('casa', 'Casa nuova');
      for (var a = 2014; a <= 2027; a++) {
        server
          ..mettiSpesa(spesa('a$a', 9999900 + a, data: DateTime(a, 1, 3)))
          ..mettiSpesa(spesa('b$a', a * 10, data: DateTime(a, 1, 4), categoria: 'abbonamenti'))
          ..mettiSpesa(spesa('c$a', 99999900, data: DateTime(a, 1, 5), progetto: 'casa'));
      }
      await AppVera(server).apri(tester, '/anno');
      expect(anno(2027).hitTestable(), findsOneWidget, reason: 'si parte dagli ultimi');
      // Tutta la cifra scelta sta nel riquadro, anche se è più larga della sua colonna
      final cifra = tester.getRect(find.descendant(of: anno(2027), matching: find.text('100.222')));
      final riquadro = tester.getRect(find.byType(Riquadro));
      expect((cifra.right <= riquadro.right, cifra.left >= riquadro.left), (true, true));
      await foto(tester, 'anno/05 tanti anni $misura');
    });

    inOgniMisura('un anno solo', (tester, misura) async {
      await AppVera(serverVuoto()..mettiSpesa(spesa('a', 4250, data: DateTime(2027, 1, 3)))).apri(tester, '/anno');
      expect(find.text('Le barrette sono gli anni, ogni riga ha la sua misura'), findsNothing);
      expect(find.text('43'), findsNWidgets(2));
      await foto(tester, 'anno/06 uno solo $misura');
    });

    inOgniMisura('ancora nessuna spesa', (tester, misura) async {
      await AppVera(serverVuoto()).apri(tester, '/anno');
      expect(find.text('Ancora nessuna spesa'), findsOneWidget);
      await foto(tester, 'anno/07 vuota $misura');
      await tocca(tester, find.text('Scrivi la prima'));
      expect(find.byType(NuovaPage), findsOneWidget);
    });

    inOgniMisura('mai arrivati, e il Raspberry non risponde', (tester, misura) async {
      final server = serverDeiDisegni()..guasto = Guasto.spento;
      await AppVera(server).apri(tester, '/anno');
      expect(find.text('Gli anni non arrivano'), findsOneWidget);
      await foto(tester, 'anno/08 non arrivano $misura');
      server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Per categoria'), findsOneWidget);
    });

    inOgniMisura('T6: gli ultimi visti, e il Raspberry non risponde', (tester, misura) async {
      final server = serverDeiDisegni(), prima = AppVera(server);
      await prima.apri(tester, '/anno');
      await tester.pumpWidget(const SizedBox());
      server.guasto = Guasto.spento;
      await AppVera(server, deposito: prima.telefono.deposito).apri(tester, '/anno');
      expect(find.text('Il Raspberry non risponde: dati di oggi alle 10:00'), findsOneWidget);
      expect(find.text('€\u00A0130'), findsOneWidget);
      await foto(tester, 'anno/09 ultimi visti $misura');
    });

    inOgniMisura('T5: le spese di una categoria', (tester, misura) async {
      await AppVera(serverDeiDisegni()).apri(tester, '/anno/2026/alimentari');
      expect(find.text('Alimentari'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('€\u00A05.061,00'), findsOneWidget);
      expect(find.text('3 spese'), findsOneWidget);
      expect(find.text('16 gen'), findsOneWidget);
      await foto(tester, 'anno/10 una categoria $misura');
    });

    inOgniMisura('T5: una categoria senza spese, e una che non arriva', (tester, misura) async {
      final server = serverDeiDisegni();
      await AppVera(server).apri(tester, '/anno/2027/salute');
      expect(find.text('Nessuna spesa nel 2027, a parte quelle dei progetti.'), findsOneWidget);
      await foto(tester, 'anno/11 categoria vuota $misura');
      server.guasto = Guasto.spento;
      await tester.pumpWidget(const SizedBox());
      await AppVera(server).apri(tester, '/anno/2027/salute');
      expect(find.text('Le spese non arrivano'), findsOneWidget);
      server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Nessuna spesa nel 2027, a parte quelle dei progetti.'), findsOneWidget);
    });
  });

  testWidgets('T1: «Mese | Anno» va avanti e indietro', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/');
    await tocca(tester, find.text('Anno'));
    expect((find.byType(AnnoPage).evaluate().length, indirizzoDi(tester)), (1, '/anno'));
    await tocca(tester, anno(2025));
    // «Anno» è già quella che si guarda: non riporta all'ultimo
    await tocca(tester, find.text('Anno'));
    expect(indirizzoDi(tester), '/anno/2025');
    await tocca(tester, find.text('Mese'));
    expect((find.byType(MesePage).evaluate().length, indirizzoDi(tester)), (1, '/'));
  });

  testWidgets("T2: toccando un anno cambiano le cifre, l'ordine delle righe no", (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/anno');
    List<double> dove() => [
      for (final nome in ['Alimentari', 'Casa e lavori', 'Trasporti', 'Bollette', 'Altro', 'Progetti'])
        tester.getTopLeft(riga(nome)).dy,
    ];
    await tocca(tester, anno(2024));
    final prima = dove();
    expect(prima, [...prima]..sort(), reason: 'dalla più grande degli ultimi due anni');
    expect(riga('Casa e lavori'), findsOneWidget);
    expect(find.bySemanticsLabel('Casa e lavori, 2.240 euro nel 2024'), findsOneWidget);
    await tocca(tester, anno(2025));
    expect(find.bySemanticsLabel('Casa e lavori, 5.120 euro nel 2025, 2.880 in più del 2024'), findsOneWidget);
    expect(dove(), prima);
    // Tutti gli anni sono la stessa pagina: «indietro» torna al Mese
    expect(find.byType(AnnoPage), findsOneWidget);
  });

  testWidgets('le barre partono dal colore che si vede', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/anno');
    const spento = Sistem.n500, acceso = Sistem.muschio;
    expect(colori(tester), [spento, spento, spento, spento, acceso]);
    Color? dipinto(int n) =>
        (tester
                    .widget<Container>(
                      find.descendant(
                        of: find.descendant(of: anno(n), matching: find.byType(AnimatedContainer)).last,
                        matching: find.byType(Container),
                      ),
                    )
                    .decoration!
                as BoxDecoration)
            .color;
    await tester.tap(anno(2025));
    await tester.pump();
    await tester.pump();
    expect((dipinto(2025), dipinto(2027)), (spento, acceso), reason: 'il primo fotogramma è quello di prima');
    await tester.pump(const Duration(milliseconds: 90));
    expect(dipinto(2025), isNot(anyOf(spento, acceso)));
    await assesta(tester);
    expect((dipinto(2025), dipinto(2027)), (acceso, spento));
  });

  testWidgets('T5: una categoria si apre, e «indietro» torna allo stesso anno', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/anno');
    await tocca(tester, anno(2026));
    await tocca(tester, riga('Alimentari'));
    expect(indirizzoDi(tester), '/anno/2026/alimentari');
    expect(find.byType(CategoriaPage), findsOneWidget);
    await tocca(tester, find.text('Conad').first);
    expect(find.byType(CorreggiPage), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    expect(indirizzoDi(tester), '/anno/2026');
    expect(find.text('Speso nel 2026'), findsOneWidget);
  });

  testWidgets('T4: i progetti portano ai progetti', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/anno/2025');
    await tocca(tester, riga('Progetti'));
    expect((find.byType(ProgettiPage).evaluate().length, indirizzoDi(tester)), (1, '/progetti'));
  });

  testWidgets("T2: da un anno all'altro le colonne restano sotto il dito", (tester) async {
    schermo(tester, const Size(320, 568));
    await AppVera(serverDeiDisegni()).apri(tester, '/anno');
    final posto = tester.getRect(anno(2025)), corta = find.text('70 in più del 2026, allo stesso giorno');
    final riga = tester.getSize(corta).height;
    for (final n in [2026, 2025, 2024, 2023]) {
      await tester.tap(anno(n));
      await assesta(tester);
      expect((find.text('Speso nel $n').evaluate().length, tester.getRect(anno(2025))), (1, posto));
      if (n == 2026) expect(tester.getSize(find.textContaining('Senza i progetti')).height, greaterThan(riga));
    }
  });

  testWidgets('T2: un anno che non c\'è mostra l\'ultimo', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/anno/2011');
    expect(find.text('Speso nel 2027'), findsOneWidget);
  });

  testWidgets('T2: aprendo un anno lontano, la sua colonna è già in vista', (tester) async {
    schermo(tester, const Size(320, 568));
    final server = serverVuoto();
    for (var a = 2008; a <= 2027; a++) {
      server.mettiSpesa(spesa('a$a', 100000 + a, data: DateTime(a, 1, 3)));
    }
    await AppVera(server).apri(tester, '/anno/2010');
    expect(anno(2010).hitTestable(), findsOneWidget);
    expect(anno(2027).hitTestable(), findsNothing);
    // Toccandone un altro la fila resta ferma
    final prima = tester.getTopLeft(anno(2010));
    await tester.tap(anno(2011));
    await assesta(tester);
    expect((tester.getTopLeft(anno(2010)), find.text('Speso nel 2011').evaluate().length), (prima, 1));
  });

  testWidgets('T6: tirando giù si rilegge', (tester) async {
    schermo(tester, telefono);
    final server = serverDeiDisegni();
    await AppVera(server).apri(tester, '/anno');
    server.mettiSpesa(spesa('altrove', 10000, categoria: 'salute')); // dal PC
    await tester.fling(find.text('Speso nel 2027'), const Offset(0, 400), 1000);
    await assesta(tester);
    expect(find.text('€\u00A0230'), findsOneWidget);
    expect(riga('Salute'), findsOneWidget);
  });

  testWidgets('«indietro» del browser dalla categoria e poi al mese', (tester) async {
    schermo(tester, telefono);
    await AppVera(serverDeiDisegni()).apri(tester, '/');
    await tocca(tester, find.text('Anno'));
    await tocca(tester, anno(2025));
    await tocca(tester, riga('Casa e lavori'));
    await indietroDelBrowser(tester, '/anno/2025');
    expect((find.byType(CategoriaPage).evaluate().length, find.text('Speso nel 2025').evaluate().length), (0, 1));
    await indietroDelBrowser(tester, '/');
    expect(find.byType(MesePage), findsOneWidget);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, telefono);
    for (final indirizzo in ['/anno', '/anno/2025/casa']) {
      await AppVera(serverDeiDisegni()).apri(tester, indirizzo);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await tester.pumpWidget(const SizedBox());
    }
    expect(find.byType(Pulsante), findsNothing);
    semantica.dispose();
  });
}
