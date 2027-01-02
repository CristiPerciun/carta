// La ricerca: quello che si scrive, quello che si trova, e quello che si apre.
import 'package:carta/cerca/cerca_page.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/scontrini/controlla_page.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../progetti/server_progetti.dart';

const telefono = Size(390, 844);

/// I progetti dei disegni, e gli articoli del disegno di Cerca.
ServerProgetti serverConArticoli() {
  final s = serverDeiDisegni();
  void articolo(
    String titolo,
    int quantita,
    String negozio,
    String data,
    String? progetto,
    int importo, [
    String? reso,
  ]) => s.articoli.add({
    'tipo': 'articolo',
    'titolo': titolo,
    'quantita': quantita,
    'negozio': negozio,
    'data': data,
    'progetto': progetto,
    'importo': importo,
    'reso_entro': reso,
    'spesa': 'da-$titolo',
    'scontrino': 'sc-$data',
    'righe': [s.articoli.length + 1],
  });
  articolo('Colla piastrelle C2, 25 kg', 2000, 'Tecnomat', '2027-01-16', 'Bagno', 2980, '2027-02-15');
  articolo('Silicone sanitario', 2000, 'Tecnomat', '2027-01-16', 'Bagno', 1290, '2027-02-15');
  articolo('Caffè macinato 250 g', 1000, 'Conad', '2027-01-15', null, 349);
  articolo('Piastrelle gres 60×60 grigio', 20000, 'Tecnomat', '2026-12-23', 'Bagno', 61240, '2027-01-22');
  articolo('Prosciutto', 250, 'Conad', '2025-03-02', null, 624);
  // questa spesa ha già i suoi articoli: il server non la ripete
  s.server.spese.remove('piastrelle');
  return s;
}

Future<void> cerca(WidgetTester tester, String testo) async {
  await tester.enterText(find.byType(TextField), testo);
  await tester.pump(const Duration(milliseconds: 500));
  await assesta(tester);
}

/// I titoli delle righe, dalla prima.
List<String> trovati(WidgetTester tester) => [
  for (final r in tester.widgetList<Premibile>(
    find.descendant(of: find.byType(SliverList), matching: find.byType(Premibile)),
  ))
    tester.widgetList<Text>(find.descendant(of: find.byWidget(r), matching: find.byType(Text))).first.data!,
];

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('ancora niente di scritto', (tester, misura) async {
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      expect(find.text('Cerca'), findsOneWidget);
      expect(find.text('Negozio, articolo o importo'), findsOneWidget);
      expect(find.textContaining('Prova con «silicone», «conad» o «29,80».'), findsOneWidget);
      await foto(tester, 'cerca/01 vuota $misura');
    });

    inOgniMisura('K1: «piastrelle», come nel disegno', (tester, misura) async {
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await cerca(tester, 'piastrelle');
      expect(find.text('2 articoli'), findsOneWidget);
      expect(find.text('Piastrelle gres 60×60 grigio (20)'), findsOneWidget);
      expect(find.text('Tecnomat, 23 dicembre · Bagno'), findsOneWidget);
      expect(find.text('Reso fino al 22 gennaio'), findsOneWidget);
      expect(find.text('612,40'), findsOneWidget);
      await foto(tester, 'cerca/02 piastrelle $misura');
    });

    inOgniMisura('K1: articoli e spese insieme, anche di altri anni', (tester, misura) async {
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await cerca(tester, 'co');
      expect(find.text('4 articoli, 3 spese'), findsOneWidget);
      await foto(tester, 'cerca/03 miste $misura');
      final ultimo = find.text('Conad, 2 marzo 2025');
      await tester.scrollUntilVisible(ultimo, 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Prosciutto (0,25)'), findsOneWidget);
      expect(find.text('29 agosto · Cucina', skipOffstage: false), findsOneWidget);
    });

    inOgniMisura('K4: niente trovato', (tester, misura) async {
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await cerca(tester, 'astronave');
      expect(
        find.text('Niente con queste parole. Prova con il nome del negozio, o con una parola sola.'),
        findsOneWidget,
      );
      expect(trovati(tester), isEmpty);
      await foto(tester, 'cerca/04 niente $misura');
    });

    inOgniMisura('K4: senza rete', (tester, misura) async {
      final server = serverConArticoli().server;
      await AppVera(server).apri(tester, '/cerca');
      server.guasto = Guasto.spento;
      await cerca(tester, 'piastrelle');
      expect(find.text('Non riesco a cercare'), findsOneWidget);
      expect(find.textContaining('Il Raspberry non risponde'), findsOneWidget);
      expect(find.textContaining('Le spese dei mesi già aperti si vedono lo stesso'), findsOneWidget);
      await foto(tester, 'cerca/05 senza rete $misura');
      server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(trovati(tester), hasLength(2));
    });

    inOgniMisura('più di sessanta', (tester, misura) async {
      final s = serverVuoto();
      for (var i = 0; i < 83; i++) {
        s.server.mettiSpesa(spesa('c$i', 100 + i, descrizione: 'Conad', data: DateTime(2027, 1, 16 - i)));
      }
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'conad');
      expect(find.text('I primi 60 di 83'), findsOneWidget);
      await foto(tester, 'cerca/06 tante $misura');
      final fondo = find.text('Ne restano fuori altri 23: aggiungi una parola, un mese o un importo.');
      await tester.scrollUntilVisible(fondo, 600, scrollable: find.byType(Scrollable).first);
      await assesta(tester);
      // il campo è rimasto in cima
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      await foto(tester, 'cerca/07 tante, in fondo $misura');
    });

    inOgniMisura('con la tastiera aperta', (tester, misura) async {
      tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await cerca(tester, 'piastrelle');
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      await foto(tester, 'cerca/08 con la tastiera $misura');
    });
  });

  group('che cosa si trova:', () {
    Future<void> trova(WidgetTester tester, String testo, List<String> titoli) async {
      await cerca(tester, testo);
      expect(trovati(tester), titoli, reason: testo);
    }

    testWidgets('K1: una parola, con o senza accenti e maiuscole, dal più recente', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await trova(tester, 'caffe', ['Caffè macinato 250 g']);
      await trova(tester, 'CAFFÈ', ['Caffè macinato 250 g']);
      await trova(tester, 'tecnomat', [
        'Colla piastrelle C2, 25 kg (2)',
        'Silicone sanitario (2)',
        'Piastrelle gres 60×60 grigio (20)',
      ]);
    });

    testWidgets('K2: un importo', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await trova(tester, '29,80', ['Colla piastrelle C2, 25 kg (2)']);
      await trova(tester, '480', ['Idraulico']);
    });

    testWidgets('K3: un mese, un anno, un progetto: più parole restringono', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await trova(tester, 'piastrelle bagno 2026', ['Piastrelle gres 60×60 grigio (20)']);
      await trova(tester, ' garage   novembre ', ['Luci LED']);
      expect(s.domande, ['piastrelle bagno 2026', 'garage novembre'], reason: 'le parole come le si è scritte');
    });
  });

  group('K9, perché si è trovato:', () {
    inOgniMisura('quello che nella riga non si vede', (tester, misura) async {
      final s = serverConArticoli();
      s.articoli
        ..add({
          'tipo': 'spesa',
          'titolo': 'Box doccia',
          'quantita': null,
          'negozio': null,
          'data': '2027-01-09',
          'progetto': 'Bagno',
          'importo': 38000,
          'reso_entro': null,
          'spesa': 'doccia',
          'scontrino': null,
          'perche': 'Nota: consegna al piano, chiamare prima il corriere al numero che ha lasciato',
        })
        ..add({
          'tipo': 'spesa',
          'titolo': 'Doccia, idraulico',
          'quantita': null,
          'negozio': null,
          'data': '2027-01-08',
          'progetto': null,
          'importo': 9000,
          'reso_entro': null,
          'spesa': 'idraulico-2',
          'scontrino': null,
          'perche': 'Contanti',
        });
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'doccia');
      expect(find.textContaining('9 gennaio · Bagno · Nota: consegna al piano'), findsOneWidget);
      expect(find.text('8 gennaio · Contanti'), findsOneWidget);
      await foto(tester, 'cerca/09 perché $misura');
    });
  });

  group('K10, scritto male:', () {
    inOgniMisura('si dice che cosa si è cercato al suo posto', (tester, misura) async {
      final s = serverConArticoli()..correzioni['siliccone'] = 'silicone';
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'siliccone');
      expect(find.text('Niente con «siliccone». Ecco «silicone»: 1 articolo'), findsOneWidget);
      expect(trovati(tester), ['Silicone sanitario (2)']);
      await foto(tester, 'cerca/10 corretto $misura');
      // riscritto giusto, non c'è più niente da dire
      await cerca(tester, 'silicone');
      expect(find.text('1 articolo'), findsOneWidget);
    });
  });

  group('K11, da confermare:', () {
    ServerProgetti conUnoScontrino() => serverConArticoli()
      ..daControllare.add({
        'scontrino': 'nuovo',
        'titolo': 'Zerbino cocco',
        'negozio': 'Tecnomat',
        'data': '2027-01-15',
        'importo': 1990,
      })
      ..daControllare.add({
        'scontrino': 'senza-data',
        'titolo': 'Zerbini & C.',
        'negozio': 'Zerbini & C.',
        'data': null,
        'importo': null,
      });

    inOgniMisura('si vede con gli altri', (tester, misura) async {
      await AppVera(conUnoScontrino().server).apri(tester, '/cerca');
      await cerca(tester, 'zerbin');
      expect(find.text('2 scontrini da confermare'), findsOneWidget);
      expect(find.text('Tecnomat, 15 gennaio, da confermare'), findsOneWidget);
      expect(find.text('da confermare'), findsOneWidget);
      await foto(tester, 'cerca/11 da confermare $misura');
    });

    testWidgets('toccandolo si va a controllarlo', (tester) async {
      schermo(tester, telefono);
      await AppVera(conUnoScontrino().server).apri(tester, '/cerca');
      await cerca(tester, 'zerbino');
      expect(find.text('1 scontrino da confermare'), findsOneWidget);
      await tocca(tester, find.text('Zerbino cocco'));
      expect(find.byType(ControllaPage), findsOneWidget);
      expect(indirizzoDi(tester), '/scontrino/nuovo');
    });
  });

  group('K12, mentre si scrive:', () {
    testWidgets('si chiede a ogni lettera, e una sola non è ancora una domanda', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'p');
      expect(find.textContaining('Prova con «silicone», «conad» o «29,80».'), findsOneWidget);
      for (final pezzo in ['pi', 'pia', 'pias']) {
        await tester.enterText(find.byType(TextField), pezzo);
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(s.domande, ['pi', 'pia', 'pias']);
      expect(trovati(tester), hasLength(2));
      // uno spazio in fondo non cambia la domanda
      await cerca(tester, 'pias ');
      expect(s.domande, ['pi', 'pia', 'pias']);
    });

    testWidgets('una domanda per volta: quando torna la risposta si chiede quello che intanto si è scritto', (
      tester,
    ) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      s.server.viaggio = const Duration(milliseconds: 100);
      for (final pezzo in ['si', 'sil', 'sili', 'silic']) {
        await tester.enterText(find.byType(TextField), pezzo);
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(s.domande.length, lessThan(2));
      await tester.pump(const Duration(milliseconds: 300));
      await assesta(tester);
      expect(s.domande, ['si', 'silic']);
      expect(trovati(tester), ['Silicone sanitario (2)']);
    });

    testWidgets('se la risposta tarda, dopo un po\' si chiede lo stesso', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      s.server.viaggio = const Duration(seconds: 5);
      await tester.enterText(find.byType(TextField), 'colla');
      await tester.pump(const Duration(milliseconds: 50));
      s.server.viaggio = const Duration(milliseconds: 100);
      await tester.enterText(find.byType(TextField), 'silicone');
      await tester.pump(const Duration(milliseconds: 380));
      expect(trovati(tester), isEmpty);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 200));
      expect(trovati(tester), ['Silicone sanitario (2)']);
      await tester.pump(const Duration(seconds: 7));
      await assesta(tester);
      expect(trovati(tester), ['Silicone sanitario (2)'], reason: 'quella vecchia non la copre');
    });

    testWidgets('«Niente» si dice solo quando è sicuro', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'xq');
      expect(find.textContaining('Niente con queste parole'), findsOneWidget);
      s.server.viaggio = const Duration(milliseconds: 300);
      await tester.enterText(find.byType(TextField), 'colla');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('Niente con queste parole'), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
      await assesta(tester);
      expect(trovati(tester), ['Colla piastrelle C2, 25 kg (2)']);
    });

    testWidgets('chi non vede sente quanti sono anche dopo un «Cerco…»', (tester) async {
      schermo(tester, telefono);
      final voci = tester.ensureSemantics(), s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'silicone');
      final prima = tester.getSemantics(find.text('1 articolo')).id;
      await cerca(tester, 'xq');
      s.server.viaggio = const Duration(milliseconds: 300);
      await cerca(tester, 'colla');
      // la riga che intanto è rimasta vuota, nel browser non parlerebbe più: questa è un'altra
      expect(tester.getSemantics(find.text('1 articolo')).id, isNot(prima));
      voci.dispose();
    });

    bool cursore(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

    testWidgets('svuotando, il cursore resta nel campo', semanticsEnabled: false, (tester) async {
      schermo(tester, telefono);
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await cerca(tester, 'colla');
      await tester.tap(find.byWidgetPredicate((w) => w is PulsanteIcona && w.etichetta == 'Svuota'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(cursore(tester), isTrue, reason: 'se no la tastiera del telefono si chiuderebbe');
      }
      await assesta(tester);
      expect(find.textContaining('Prova con «silicone», «conad» o «29,80».'), findsOneWidget);
    });

    testWidgets('con un lettore di schermo «Svuota» sparisce solo quando il cursore è tornato', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverConArticoli().server).apri(tester, '/cerca');
      await cerca(tester, 'colla');
      final svuota = find.bySemanticsLabel('Svuota');
      await tester.tap(svuota);
      await tester.pump();
      for (final (dopo, c, si) in [(100, false, true), (100, true, true), (150, true, false)]) {
        await tester.pump(Duration(milliseconds: dopo));
        expect(cursore(tester), c);
        expect(svuota, si ? findsOneWidget : findsNothing);
      }
      await cerca(tester, 'silicone');
      expect(trovati(tester), ['Silicone sanitario (2)']);
    });

    testWidgets('aprendo la pagina, o tornando nel campo, il Raspberry si prepara prima della prima lettera', (
      tester,
    ) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      expect(s.preparata, 1);
      FocusManager.instance.primaryFocus?.unfocus();
      await assesta(tester);
      await tocca(tester, find.byType(TextField));
      expect(s.preparata, 2);
      expect(s.domande, isEmpty);
    });

    testWidgets('se cade la rete mentre si scrive, conta l\'ultima domanda', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      s.server.guasto = Guasto.spento;
      await tester.enterText(find.byType(TextField), 'col');
      await tester.enterText(find.byType(TextField), 'colla');
      await tester.pump(const Duration(milliseconds: 500));
      await assesta(tester);
      expect(find.text('Non riesco a cercare'), findsOneWidget);
      s.server.guasto = null;
      await cerca(tester, 'coll');
      expect(trovati(tester), ['Colla piastrelle C2, 25 kg (2)']);
    });

    testWidgets('gli ultimi risultati restano finché arrivano i nuovi', (tester) async {
      schermo(tester, telefono);
      final server = serverConArticoli().server;
      await AppVera(server).apri(tester, '/cerca');
      await cerca(tester, 'piastrelle');
      server.viaggio = const Duration(seconds: 1);
      await tester.enterText(find.byType(TextField), 'silicone');
      await tester.pump(const Duration(seconds: 1));
      expect(trovati(tester), hasLength(2));
      await tester.pump(const Duration(seconds: 2));
      await assesta(tester);
      expect(trovati(tester), ['Silicone sanitario (2)']);
    });

    testWidgets('una risposta che arriva tardi non copre quella dopo', (tester) async {
      schermo(tester, telefono);
      final server = serverConArticoli().server;
      await AppVera(server).apri(tester, '/cerca');
      server.viaggio = const Duration(seconds: 3);
      await tester.enterText(find.byType(TextField), 'piastrelle');
      await tester.pump(const Duration(milliseconds: 400));
      server.viaggio = const Duration(milliseconds: 100);
      await cerca(tester, 'silicone');
      expect(trovati(tester), ['Silicone sanitario (2)']);
      await tester.pump(const Duration(seconds: 7));
      await assesta(tester);
      expect(trovati(tester), ['Silicone sanitario (2)']);
      // nemmeno se intanto il campo è stato svuotato
      server.viaggio = const Duration(seconds: 1);
      await tester.enterText(find.byType(TextField), 'colla');
      await tester.pump(const Duration(milliseconds: 400));
      await tocca(tester, find.bySemanticsLabel('Svuota'));
      await tester.pump(const Duration(seconds: 3));
      expect(trovati(tester), isEmpty);
      expect(find.textContaining('Prova con «silicone», «conad» o «29,80».'), findsOneWidget);
    });

    testWidgets('«Cerca» della tastiera non chiede due volte la stessa cosa', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await tester.enterText(find.byType(TextField), 'silicone');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await assesta(tester);
      expect(s.domande, ['silicone']);
    });

    testWidgets('se la rete torna mentre si vede il guasto, si cerca da soli', (tester) async {
      schermo(tester, telefono);
      final server = serverConArticoli().server, app = AppVera(server);
      await app.apri(tester, '/cerca');
      server.guasto = Guasto.spento;
      await cerca(tester, 'silicone');
      expect(find.text('Non riesco a cercare'), findsOneWidget);
      server.guasto = null;
      app.telefono.risveglio.add(null);
      await assesta(tester);
      expect(trovati(tester), ['Silicone sanitario (2)']);
    });
  });

  group('K5, toccando un risultato:', () {
    testWidgets('un articolo apre il suo scontrino, e tornando la ricerca è com\'era', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'silicone');
      expect(find.text('Reso fino al 15 febbraio'), findsOneWidget);
      await tocca(tester, find.text('Silicone sanitario (2)'));
      expect(find.byType(SpesaPage), findsOneWidget);
      // già sulla sua riga, e con quello che si cercava
      expect(indirizzoDi(tester), '/scontrino/sc-2027-01-16/spesa?righe=2&cercavi=silicone');
      Navigator.of(tester.element(find.byType(SpesaPage))).pop();
      await assesta(tester);
      expect(find.byType(CercaPage), findsOneWidget);
      expect(find.widgetWithText(TextField, 'silicone'), findsOneWidget);
      expect(trovati(tester), ['Silicone sanitario (2)']);
    });

    testWidgets('una spesa scritta a mano apre «Correggi»; corretta, il risultato cambia', (tester) async {
      schermo(tester, telefono);
      final server = serverConArticoli().server;
      await AppVera(server).apri(tester, '/cerca');
      await cerca(tester, 'idraulico');
      await tocca(tester, find.text('Idraulico'));
      expect(find.byType(CorreggiPage), findsOneWidget);
      await tocca(tester, find.text('Importo'));
      await tester.enterText(find.byType(TextField).last, '500');
      await tocca(tester, find.text('Fatto'));
      await tocca(tester, find.text('Salva le correzioni'));
      expect(find.byType(CercaPage), findsOneWidget);
      expect(find.text('500,00'), findsOneWidget);
    });

    testWidgets('passando a un\'altra parte e tornando, il testo c\'è ancora', (tester) async {
      schermo(tester, telefono);
      final s = serverConArticoli();
      await AppVera(s.server).apri(tester, '/cerca');
      await cerca(tester, 'silicone');
      await tocca(tester, find.bySemanticsLabel('Progetti'));
      await tocca(tester, find.bySemanticsLabel('Cerca').last);
      expect(find.widgetWithText(TextField, 'silicone'), findsOneWidget);
      expect(trovati(tester), ['Silicone sanitario (2)']);
    });
  });

  testWidgets('risultati nuovi si guardano dal primo', (tester) async {
    schermo(tester, telefono);
    final s = serverConArticoli();
    for (var i = 0; i < 40; i++) {
      s.server.mettiSpesa(spesa('c$i', 100 + i, descrizione: 'Esselunga', data: DateTime(2027, 1, 16 - i)));
    }
    await AppVera(s.server).apri(tester, '/cerca');
    await cerca(tester, 'esselunga');
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -1500));
    await assesta(tester);
    expect(find.text('Cerca').hitTestable(), findsNothing);
    await cerca(tester, 'silicone');
    expect(find.text('Cerca').hitTestable(), findsOneWidget);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, telefono);
    await AppVera(serverConArticoli().server).apri(tester, '/cerca');
    await cerca(tester, 'piastrelle');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
