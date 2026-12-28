// S10 e S11: la nota di una spesa, e i suoi documenti che si aprono da lì.
import 'package:carta/comune/file.dart';
import 'package:carta/progetti/progetto_page.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/documento_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_progetti.dart';

const telefono = Size(390, 844), idraulico = '/spesa/2027-01/idraulico';

void main() {
  group('S10, la nota:', () {
    inOgniMisura('si legge tutta', (tester, misura) async {
      final s = serverDeiDisegni();
      s.server.spese['idraulico']!['nota'] = 'Acconto. Il saldo a fine lavori,\nchiamare Marco la settimana prima.';
      await AppVera(s.server).apri(tester, idraulico);
      await tester.ensureVisible(find.textContaining('Il saldo a fine lavori'));
      await assesta(tester);
      expect(find.textContaining('chiamare Marco la settimana prima.'), findsOneWidget);
      await foto(tester, 'correggi/10 nota e documenti $misura');
    });

    testWidgets('si scrive, si corregge e si toglie', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      final app = AppVera(s.server);
      await app.apri(tester, idraulico);
      Future<void> scrivi(String prima, String testo) async {
        await tester.ensureVisible(find.text('Nota'));
        await tocca(tester, find.text(prima));
        await tester.enterText(find.byType(TextField), testo);
        await foto(tester, 'correggi/11 foglio della nota');
        await tocca(tester, find.text('Fatto'));
        await tocca(tester, find.text('Salva le correzioni'));
      }

      await scrivi('Nessuna', '  Chiamare Marco\ndomani ');
      expect(s.server.spese['idraulico']!['nota'], 'Chiamare Marco\ndomani');
      expect(find.byType(CorreggiPage), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await app.apri(tester, idraulico);
      await scrivi('Chiamare Marco\ndomani', '');
      expect(s.server.spese['idraulico']!['nota'], '');
    });

    testWidgets('chiudendo il foglio, o lasciandola uguale, non c\'è niente da salvare', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      s.server.spese['idraulico']!['nota'] = 'Com\'era';
      await AppVera(s.server).apri(tester, idraulico);
      await tester.ensureVisible(find.text('Nota'));
      await tocca(tester, find.text('Com\'era'));
      await tocca(tester, find.text('Fatto'));
      expect(find.text('Tocca una riga per correggerla'), findsOneWidget);
    });
  });

  group('S11, i documenti:', () {
    inOgniMisura('si vedono nella spesa, e si aprono', (tester, misura) async {
      final s = serverDeiDisegni();
      await AppVera(s.server).apri(tester, idraulico);
      await tester.ensureVisible(find.text('fattura 12.pdf'));
      await assesta(tester);
      expect(find.text('Documenti'), findsOneWidget);
      expect(find.text('Fattura'), findsOneWidget);
      await foto(tester, 'correggi/12 documenti $misura');
      await tocca(tester, find.text('fattura 12.pdf'));
      expect(find.byType(DocumentoPage), findsOneWidget);
      expect(indirizzoDi(tester), startsWith('$idraulico/file/'));
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(CorreggiPage), findsOneWidget);
    });

    testWidgets('si aggiunge, e compare lì; tolto, se ne va', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      final app = AppVera(s.server, scelta: () async => unFile('ricevuta.pdf'));
      await app.apri(tester, idraulico);
      await tester.ensureVisible(find.text('Aggiungi'));
      await tocca(tester, find.text('Aggiungi'));
      expect(find.textContaining('Per la detrazione servono'), findsOneWidget);
      await tocca(tester, find.text('Altro documento'));
      expect(app.massimo, pesoMassimo);
      Navigator.of(tester.element(find.textContaining('Per la detrazione servono'))).pop();
      await assesta(tester);
      expect(find.text('ricevuta.pdf'), findsOneWidget);
      // e il progetto lo sa
      expect(s.file.values.where((f) => f['spesa'] == 'idraulico' && f['genere'] == 'altro'), hasLength(1));
      await tocca(tester, find.text('Aggiungi'));
      await tocca(tester, find.bySemanticsLabel('Togli ricevuta.pdf'));
      await tocca(tester, find.text('Toglilo'));
      Navigator.of(tester.element(find.textContaining('Per la detrazione servono'))).pop();
      await assesta(tester);
      expect(find.text('ricevuta.pdf'), findsNothing);
    });

    testWidgets('una spesa senza documenti lo propone in fondo, anche se non è in detrazione', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      s.server.mettiSpesa(spesa('bici', 32000, descrizione: 'Bicicletta', data: DateTime(2027, 1, 9)));
      final app = AppVera(s.server, scelta: () async => unFile('fattura bici.pdf'));
      await app.apri(tester, '/spesa/2027-01/bici');
      expect(find.text('Documenti'), findsNothing);
      await tester.ensureVisible(find.text('Aggiungi un documento'));
      await assesta(tester);
      await foto(tester, 'correggi/13 senza documenti');
      await tocca(tester, find.text('Aggiungi un documento'));
      expect(find.text('Una foto o un PDF: resta con la spesa, e lo riapri da lì.'), findsOneWidget);
      await tocca(tester, find.text('Fattura'));
      Navigator.of(tester.element(find.textContaining('resta con la spesa'))).pop();
      await assesta(tester);
      expect(find.text('fattura bici.pdf'), findsOneWidget);
      expect(find.text('Aggiungi un documento'), findsNothing);
    });

    testWidgets('senza rete non se ne parla, e il resto della spesa si corregge lo stesso', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      final app = AppVera(s.server);
      await app.apri(tester, '/spese/2027-01');
      s.server.guasto = Guasto.spento;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await assesta(tester);
      await tocca(tester, find.text('Idraulico'));
      expect(find.byType(CorreggiPage), findsOneWidget);
      expect(find.text('Documenti'), findsNothing);
      expect(find.text('Aggiungi un documento'), findsNothing);
      expect(find.text('Nota'), findsOneWidget);
    });

    testWidgets('se il documento non c\'è più lo dice, e si torna alla spesa', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDeiDisegni().server).apri(tester, '$idraulico/file/mai-visto');
      expect(find.text("Questo documento non c'è più"), findsOneWidget);
      await tocca(tester, find.text('Torna alla spesa'));
      expect(find.byType(CorreggiPage), findsOneWidget);
      expect(find.byType(ProgettoPage), findsNothing);
    });
  });
}
