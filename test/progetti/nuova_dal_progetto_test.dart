// «Nuova spesa» aperta da un progetto (P5), la fotocamera al posto della frase, e la detrazione.
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/file.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/scontrini/scatta_page.dart';
import 'package:carta/scontrini/scatto.dart';
import 'package:carta/spese/bozza.dart';
import 'package:carta/spese/nuova_page.dart';
import 'package:carta/spese/spesa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schermate/attrezzi.dart';

const telefono = Size(390, 844);

/// Il valore scritto a destra in una delle righe.
String riga(WidgetTester tester, String nome) {
  final r = find.ancestor(of: find.text(nome), matching: find.byType(Premibile));
  final testi = tester.widgetList<Text>(find.descendant(of: r, matching: find.byType(Text)));
  return testi.last.data!.replaceAll('\u00A0', ' ');
}

Future<void> scrivi(WidgetTester tester, String frase) async {
  await tester.enterText(find.byType(TextField).first, frase);
  await assesta(tester);
}

void main() {
  group('P5, ci sta tutto:', () {
    inOgniMisura('il progetto è già scelto', (tester, misura) async {
      await apri(tester, indirizzo: '/nuova?progetto=bagno');
      expect(riga(tester, 'Progetto'), 'Bagno');
      expect(riga(tester, 'È una spesa'), 'Di casa');
      expect(find.text('Oppure tocca le righe e riempile a mano'), findsOneWidget);
      await foto(tester, 'nuova/20 dal progetto $misura');
      await scrivi(tester, 'idraulico 480 bonifico il 7');
      await tocca(tester, find.text('In detrazione'));
      expect(riga(tester, 'In detrazione'), 'Sì, tieni la carta fino a fine 2042');
      await foto(tester, 'nuova/21 in detrazione $misura');
    });
  });

  group('P5, il progetto già scelto:', () {
    testWidgets('vale come se lo dicesse la frase: di casa, e la categoria dei lavori se non se ne capisce un\'altra', (
      tester,
    ) async {
      schermo(tester, telefono);
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova?progetto=bagno', coda: coda);
      await scrivi(tester, 'cosa strana 12');
      expect(riga(tester, 'Categoria'), 'Casa e lavori');
      await scrivi(tester, 'bar 12');
      expect(riga(tester, 'Categoria'), 'Fuori casa');
      expect((riga(tester, 'Progetto'), riga(tester, 'È una spesa')), ('Bagno', 'Di casa'));
      await tocca(tester, find.text('Salva la spesa'));
      final s = coda.state.single.dopo!;
      expect((s.progetto, s.ambito, s.categoria, s.detrazione), ('bagno', Ambito.casa, 'fuori', false));
    });

    testWidgets('la frase può nominarne un altro', (tester) async {
      schermo(tester, telefono);
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova?progetto=bagno', coda: coda);
      await scrivi(tester, 'scaffali 60 per il garage');
      expect(riga(tester, 'Progetto'), 'Garage');
      // tolto dalla frase, torna quello della pagina da cui si viene
      await scrivi(tester, 'scaffali 60');
      expect(riga(tester, 'Progetto'), 'Bagno');
    });

    testWidgets('si corregge a mano: un altro, o nessuno', (tester) async {
      schermo(tester, telefono);
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova?progetto=bagno', coda: coda);
      await scrivi(tester, 'cosa strana 12');
      await tocca(tester, find.text('Progetto'));
      await tocca(tester, find.text('Garage'));
      expect(riga(tester, 'Progetto'), 'Garage');
      await tocca(tester, find.text('Progetto'));
      await tocca(tester, find.text('Nessuno').last);
      expect(riga(tester, 'Progetto'), 'Nessuno');
      expect((riga(tester, 'Categoria'), riga(tester, 'È una spesa')), ('Da scegliere', 'Personale'));
      await tocca(tester, find.text('Salva la spesa'));
      expect(coda.state.single.dopo!.progetto, isNull);
    });

    testWidgets('uno che non esiste non conta', (tester) async {
      schermo(tester, telefono);
      await apri(tester, indirizzo: '/nuova?progetto=boh');
      expect(riga(tester, 'Progetto'), 'Nessuno');
    });

    testWidgets('non è qualcosa di scritto: uscendo non si chiede niente', (tester) async {
      schermo(tester, telefono);
      final app = await apri(tester, indirizzo: '/nuova?progetto=bagno');
      expect(app.read(bozzaProvider).piena, isFalse);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(NuovaPage), findsNothing);
    });

    testWidgets("A5: se scade l'accesso si ritrova quello che era scritto, e il progetto", (tester) async {
      schermo(tester, telefono);
      final sessione = FintaSessione(Future.value(io));
      await apri(tester, indirizzo: '/nuova?progetto=bagno', sessione: sessione);
      await scrivi(tester, 'colla 10');
      sessione.scade();
      await assesta(tester);
      expect(find.byType(AccessoPage), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
      await tester.enterText(find.byType(TextField).last, 'inventata');
      await tocca(tester, find.text('Entra'));
      expect(find.text('colla 10'), findsOneWidget);
      expect(riga(tester, 'Progetto'), 'Bagno');
    });

    testWidgets('salvando si torna alla pagina del progetto, anche se questa si è aperta da sola', (tester) async {
      schermo(tester, telefono);
      await apri(tester, indirizzo: '/nuova?progetto=bagno');
      await scrivi(tester, 'colla 10');
      await tocca(tester, find.text('Salva la spesa'));
      expect(indirizzoDi(tester), '/progetti/bagno');
      expect(find.text('Vedi'), findsNothing);
    });

    testWidgets('se la spesa è finita altrove si può andare a vederla', (tester) async {
      schermo(tester, telefono);
      await apri(tester, indirizzo: '/nuova?progetto=bagno');
      await scrivi(tester, 'scaffali 60 per il garage');
      await tocca(tester, find.text('Salva la spesa'));
      expect(indirizzoDi(tester), '/progetti/bagno');
      await tocca(tester, find.text('Vedi'));
      expect(indirizzoDi(tester), '/spese/2027-01');
    });
  });

  group('la detrazione:', () {
    testWidgets('di una spesa senza progetto non se ne parla', (tester) async {
      schermo(tester, telefono);
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova', coda: coda);
      await scrivi(tester, 'vernice 38');
      expect(find.text('In detrazione'), findsNothing);
      await scrivi(tester, 'vernice 38 progetto bagno');
      expect(riga(tester, 'In detrazione'), 'No');
      await tocca(tester, find.text('In detrazione'));
      // cambiata idea sul progetto, la detrazione va via con lui
      await scrivi(tester, 'vernice 38');
      expect(find.text('In detrazione'), findsNothing);
      await tocca(tester, find.text('Salva la spesa'));
      expect(coda.state.single.dopo!.detrazione, isFalse);
    });

    testWidgets('P6: segnata, resta segnata', (tester) async {
      schermo(tester, telefono);
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova?progetto=bagno', coda: coda);
      await scrivi(tester, 'idraulico 480 bonifico');
      await tocca(tester, find.text('In detrazione'));
      await scrivi(tester, 'idraulico 500 bonifico');
      await tocca(tester, find.text('Salva la spesa'));
      expect((coda.state.single.dopo!.detrazione, coda.state.single.dopo!.importo), (true, 50000));
    });
  });

  group('la fotocamera al posto della frase:', () {
    late List<bool> aperture;
    late FileScelto? foto;
    setUp(() {
      aperture = [];
      foto = null;
    });
    final scelta = prendiFileProvider.overrideWithValue(({
      bool fotocamera = false,
      int massimo = pesoMassimo,
      bool scontrino = false,
    }) async {
      aperture.add(fotocamera);
      return foto;
    });

    testWidgets('si apre dentro il tocco, con il progetto già scelto', (tester) async {
      schermo(tester, telefono);
      final app = await apri(tester, indirizzo: '/nuova?progetto=bagno', inoltre: [scelta]);
      await tester.tap(find.bySemanticsLabel('Scatta lo scontrino'));
      expect(aperture, [true], reason: 'prima di ogni attesa: dopo, iPhone non la aprirebbe');
      await assesta(tester);
      expect(find.byType(ScattaPage), findsOneWidget);
      expect(app.read(scattoProvider).progetto, 'bagno');
    });

    testWidgets('con qualcosa di scritto prima si chiede, e chi continua non perde niente', (tester) async {
      schermo(tester, telefono);
      final app = await apri(tester, indirizzo: '/nuova', inoltre: [scelta]);
      await scrivi(tester, 'vernice 38 progetto bagno');
      await tocca(tester, find.bySemanticsLabel('Scatta lo scontrino'));
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      expect(aperture, isEmpty);
      await tocca(tester, find.text('Continua a scrivere'));
      expect(find.byType(ScattaPage), findsNothing);
      expect(find.text('vernice 38 progetto bagno'), findsOneWidget);
      expect(app.read(bozzaProvider).piena, isTrue);

      await tocca(tester, find.bySemanticsLabel('Scatta lo scontrino'));
      await tester.tap(find.text('Butta via'));
      await tester.pump();
      expect(aperture, [true], reason: 'subito dopo il tocco della risposta');
      await assesta(tester);
      expect(find.byType(ScattaPage), findsOneWidget);
      expect(app.read(scattoProvider).progetto, 'bagno', reason: 'quello nominato nella frase');
      expect(app.read(bozzaProvider).piena, isFalse);
      // lasciata anche la foto, «Nuova spesa» è davvero vuota
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(NuovaPage), findsOneWidget);
      expect(find.text('vernice 38 progetto bagno'), findsNothing);
      expect(riga(tester, 'Importo'), '—');
    });
  });
}
