// La pagina di un progetto: quanto resta, resi, spese, documenti per la detrazione, la cartella; e come si modifica, si
// segna finito e si elimina.
import 'package:carta/comune/file.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/progetti/progetti_page.dart';
import 'package:carta/progetti/progetto_page.dart';
import 'package:carta/spese/frase.dart';
import 'package:carta/spese/nuova_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_progetti.dart';

const telefono = Size(390, 844);
const muto = 'Il Raspberry non risponde: manca la rete, oppure è fermo.';

/// La riga che contiene [scritta]: tutta si tocca.
Finder riga(String scritta) => find.ancestor(of: find.text(scritta).last, matching: find.byType(Premibile)).first;

/// Porta in vista quello che è più in basso, e lo tocca.
Future<void> toccaRiga(WidgetTester tester, String scritta) => tocca(tester, find.text(scritta).last);

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('P3 e P6: il Bagno dei disegni', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/bagno');
      for (final scritta in [
        'Restano',
        '€\u00A03.107,40',
        'Si può ancora rendere',
        'Tecnomat, fino al 22 gennaio',
        '6 giorni',
        '13 gennaio',
        '7 gennaio, bonifico',
        'Reso raccordi',
        '−36,80',
        'Fattura e bonifico ci sono',
        'Manca la ricevuta della carta',
      ]) {
        expect(find.text(scritta), findsOneWidget, reason: scritta);
      }
      expect(find.text('Speso 1.392,60', findRichText: true), findsOneWidget);
      expect(find.text('Budget 4.500,00', findRichText: true), findsOneWidget);
      await foto(tester, 'progetto/01 bagno $misura');
      await tester.ensureVisible(find.text('Raccogli tutto in una cartella'));
      await assesta(tester);
      await foto(tester, 'progetto/02 bagno in fondo $misura');
    });

    inOgniMisura('P4: oltre il budget', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/cucina');
      expect(find.text('Oltre il budget'), findsOneWidget);
      expect(find.text('€\u00A0240,50'), findsOneWidget);
      // il lavoro è finito l'anno scorso, ma ad agosto ce n'è stato uno solo
      expect(find.text('29 agosto'), findsOneWidget);
      expect(find.text('Per la detrazione'), findsNothing);
      expect(find.text('Raccogli tutto in una cartella'), findsNothing);
      await foto(tester, 'progetto/03 oltre il budget $misura');
    });

    inOgniMisura('senza budget, senza spese, con una nota e un nome lungo', (tester, misura) async {
      final s = serverVuoto();
      s.server.mettiProgetto('a', 'Ristrutturazione del corridoio al piano di sopra');
      s.server.progetti['a']!['nota'] = 'Chiedere il preventivo prima dell\'estate, e misurare le porte.';
      await AppVera(s.server).apri(tester, '/progetti/a');
      expect(find.text('Senza budget'), findsOneWidget);
      expect(find.text('Ancora nessuna spesa'), findsOneWidget);
      await foto(tester, 'progetto/04 senza budget $misura');
    });

    inOgniMisura('mai arrivato, e il Raspberry non risponde', (tester, misura) async {
      final server = serverDeiDisegni().server..guasto = Guasto.spento;
      await AppVera(server).apri(tester, '/progetti/bagno');
      expect(find.text('Il progetto non arriva'), findsOneWidget);
      await foto(tester, 'progetto/05 non arriva $misura');
      server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(find.text('€\u00A03.107,40'), findsOneWidget);
    });

    inOgniMisura('P3: mai aperto e senza rete, il budget si vede lo stesso: lo sa già la lista', (
      tester,
      misura,
    ) async {
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti');
      server.guasto = Guasto.spento;
      await tocca(tester, find.text('Bagno'));
      expect(find.text('Bagno'), findsOneWidget);
      expect(find.text('€\u00A03.107,40'), findsOneWidget);
      expect(find.text('Il progetto non arriva'), findsOneWidget);
      await foto(tester, 'progetto/15 mai aperto, senza rete $misura');
      server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Mobile lavabo'), findsWidgets);
      expect(find.text('Il progetto non arriva'), findsNothing);
    });

    inOgniMisura("P3: l'ultimo visto, e il Raspberry non risponde", (tester, misura) async {
      final server = serverDeiDisegni().server, prima = AppVera(server);
      await prima.apri(tester, '/progetti/bagno');
      await tester.pumpWidget(const SizedBox());
      server.guasto = Guasto.spento;
      await AppVera(server, deposito: prima.telefono.deposito).apri(tester, '/progetti/bagno');
      expect(find.text('Il Raspberry non risponde: dati di oggi alle 10:00'), findsOneWidget);
      expect(find.text('€\u00A03.107,40'), findsOneWidget);
      await foto(tester, 'progetto/06 ultimo visto $misura');
    });

    inOgniMisura('un progetto che non c\'è più', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/altro');
      expect(find.text("Questo progetto non c'è più"), findsOneWidget);
      await foto(tester, 'progetto/07 non si trova $misura');
      await tocca(tester, find.text('Vai ai progetti'));
      expect(find.byType(ProgettiPage), findsOneWidget);
    });

    inOgniMisura('P6 e P7: i documenti di una spesa', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Manca la ricevuta della carta');
      expect(find.text('Ricevuta della carta'), findsOneWidget);
      expect(find.text('mobile.pdf'), findsOneWidget);
      await foto(tester, 'progetto/08 documenti $misura');
    });

    inOgniMisura('P9 e P10: modificare, segnare finito, non poter eliminare', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/bagno');
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.text('Finito'));
      await foto(tester, 'progetto/09 modifica $misura');
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      expect(find.text('Non si può eliminare'), findsOneWidget);
      await foto(tester, 'progetto/10 ha delle spese $misura');
    });

    inOgniMisura('P8: la cartella pronta', (tester, misura) async {
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Raccogli tutto in una cartella');
      await tester.ensureVisible(find.text('2 spese, 3 documenti'));
      await assesta(tester);
      await foto(tester, 'progetto/11 cartella pronta $misura');
    });
  });

  group('P3, che cosa si apre:', () {
    Future<void> apre(WidgetTester tester, String scritta, String indirizzo) async {
      schermo(tester, telefono);
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/bagno');
      await toccaRiga(tester, scritta);
      expect(indirizzoDi(tester), indirizzo);
    }

    testWidgets('da «Si può ancora rendere» lo scontrino', (tester) async {
      await apre(tester, 'Tecnomat, fino al 22 gennaio', '/scontrino/sc-piastrelle/spesa');
    });
    testWidgets('da una spesa con lo scontrino, lo scontrino', (tester) async {
      await apre(tester, '23 dicembre', '/scontrino/sc-piastrelle/spesa');
    });
    testWidgets('da una scritta a mano, «Correggi»', (tester) async {
      await apre(tester, '28 dicembre', '/spesa/2026-12/rubinetteria');
    });
    testWidgets('da un rimborso, «Correggi»', (tester) async {
      await apre(tester, 'Reso raccordi', '/spesa/2026-12/raccordi');
    });
  });

  testWidgets('P3: quando non resta tempo si legge subito', (tester) async {
    schermo(tester, telefono);
    final s = serverDeiDisegni();
    s.resi
      ..add({'progetto': 'bagno', 'scontrino': 'a', 'titolo': 'Colla', 'negozio': 'Tecnomat', 'entro': '2027-01-16'})
      ..add({'progetto': 'bagno', 'scontrino': 'b', 'titolo': 'Fughe', 'negozio': '', 'entro': '2027-01-17'})
      // finito mentre il telefono era senza rete
      ..add({'progetto': 'bagno', 'scontrino': 'c', 'titolo': 'Profili', 'negozio': '', 'entro': '2027-01-15'});
    await AppVera(s.server).apri(tester, '/progetti/bagno');
    expect(find.text('Tecnomat, fino a oggi'), findsOneWidget);
    expect(find.text('oggi'), findsOneWidget);
    expect(find.text('Fino a domani'), findsOneWidget);
    expect(find.text('1 giorno'), findsOneWidget);
    expect(find.text('Profili'), findsNothing);
  });

  group('P5, «Aggiungi» tra le spese:', () {
    testWidgets('apre «Nuova spesa» con il progetto già scelto; salvata, si torna qui e si vede', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/bagno');
      await tocca(tester, find.text('Aggiungi').first);
      expect(indirizzoDi(tester), '/nuova?progetto=bagno');
      await tester.enterText(find.byType(TextField), 'colla 10');
      await assesta(tester);
      await tocca(tester, find.text('Salva la spesa'));

      expect(find.byType(NuovaPage), findsNothing);
      expect(indirizzoDi(tester), '/progetti/bagno');
      expect(find.text('Salvata: Colla, €\u00A010,00'), findsOneWidget);
      expect(find.text('€\u00A03.097,40'), findsOneWidget);
      expect(find.text('Colla'), findsOneWidget);
      expect(server.spese.values.last['progetto'], 'bagno');
    });

    testWidgets('tornando qui non si vede mai il conto di prima, nemmeno per un fotogramma', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/bagno');
      await tocca(tester, find.text('Aggiungi').first);
      await tester.enterText(find.byType(TextField), 'colla 10');
      await assesta(tester);
      server.viaggio = const Duration(milliseconds: 60);
      await tester.tap(find.text('Salva la spesa'));
      final visti = <String>{};
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        for (final conto in ['€\u00A03.107,40', '€\u00A03.097,40', '€\u00A03.087,40']) {
          if (find.text(conto).evaluate().isNotEmpty) visti.add(conto);
        }
      }
      expect(find.byType(NuovaPage), findsNothing);
      expect(visti, {'€\u00A03.097,40'}, reason: 'né senza la spesa, né con la spesa due volte');
      expect(server.spese.values.last['descrizione'], 'Colla');
    });

    testWidgets('senza rete la spesa si vede lo stesso, segnata come da inviare', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/bagno');
      server.guasto = Guasto.spento;
      await tocca(tester, find.text('Aggiungi').first);
      await tester.enterText(find.byType(TextField), 'colla 10');
      await assesta(tester);
      await tocca(tester, find.text('Salva la spesa'));
      expect(find.text('€\u00A03.097,40'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Ancora da inviare')), findsOneWidget);
      await foto(tester, 'progetto/12 spesa in coda 390x844');
    });
  });

  group('P7, «Aggiungi» un documento:', () {
    testWidgets('una foto o un PDF, legato alla spesa; e la riga cambia', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni(), app = AppVera(s.server, scelta: () async => unFile('ricevuta & carta.pdf'));
      await app.apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Mobile lavabo');
      await tocca(tester, riga('Ricevuta della carta'));
      expect(app.scelte, [false], reason: 'la scelta di iPhone offre anche la fotocamera');
      final nuovo = s.file.values.last;
      expect((nuovo['genere'], nuovo['nome'], nuovo['spesa']), ('bonifico', 'ricevuta & carta.pdf', 'lavabo'));
      expect(find.text('ricevuta & carta.pdf'), findsOneWidget);
      expect(find.text('Manca'), findsNothing);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Fattura e ricevuta della carta ci sono'), findsOneWidget);
    });

    testWidgets('si può annullare, e aggiungerne altri oltre a quelli che servono', (tester) async {
      schermo(tester, telefono);
      FileScelto? scelto;
      final s = serverDeiDisegni();
      await AppVera(s.server, scelta: () async => scelto).apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Fattura e bonifico ci sono');
      await tocca(tester, riga('Altro documento'));
      expect(s.file, hasLength(3));
      scelto = unFile('pagina 2.jpg');
      await tocca(tester, riga('Altro documento'));
      expect((s.file.values.last['genere'], s.file.values.last['spesa']), ('altro', 'idraulico'));
      expect(find.text('pagina 2.jpg'), findsOneWidget);
    });

    testWidgets('se il Raspberry non risponde resta scelto, e «Riprova» non lo manda due volte', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni(), app = AppVera(s.server, scelta: () async => unFile('ricevuta.pdf'));
      await app.apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Manca la ricevuta della carta');
      s.server.prossimi.add(Guasto.risposta); // arriva, ma non si sa
      await tocca(tester, riga('Ricevuta della carta'));
      expect(find.text(muto), findsOneWidget);
      expect(find.text('Non ancora mandato: ricevuta.pdf'), findsOneWidget);
      await foto(tester, 'progetto/13 documento non mandato 390x844');
      await tocca(tester, find.text('Riprova'));
      expect(app.scelte, hasLength(1), reason: 'non si sceglie di nuovo');
      expect(s.file.values.where((f) => f['nome'] == 'ricevuta.pdf'), hasLength(1));
      expect(find.text(muto), findsNothing);
      expect(find.text('ricevuta.pdf'), findsOneWidget);
    });

    testWidgets('un file che non va lo dice, e se ne sceglie un altro', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      Future<FileScelto?> Function() scelta = () => Future.error(const ErroreFile('Pesa più di 10 MB'));
      final app = AppVera(s.server, scelta: () => scelta());
      await app.apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Manca la ricevuta della carta');
      await tocca(tester, riga('Ricevuta della carta'));
      expect(find.text('Pesa più di 10 MB'), findsOneWidget);
      // il telefono lo prende per buono, il server no
      scelta = () async => unFile('strano.pdf', contenuto: 'GIF89a');
      await tocca(tester, riga('Ricevuta della carta'));
      expect(find.text('Questo file non è una foto né un PDF'), findsOneWidget);
      expect(find.text('Manca'), findsOneWidget);
      scelta = () async => unFile('buono.pdf');
      await tocca(tester, riga('Ricevuta della carta'));
      expect(find.text('buono.pdf'), findsOneWidget);
      expect(find.text('Questo file non è una foto né un PDF'), findsNothing);
    });

    testWidgets('uno sbagliato si toglie, dopo averlo chiesto', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      await AppVera(s.server).apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Manca la ricevuta della carta');
      await tocca(tester, find.bySemanticsLabel('Togli mobile.pdf'));
      expect(find.text('Togli «mobile.pdf»?'), findsOneWidget);
      await tocca(tester, find.text('Lascialo'));
      expect(s.file, contains('f3'));
      await tocca(tester, find.bySemanticsLabel('Togli mobile.pdf'));
      await tocca(tester, find.text('Toglilo'));
      expect(s.file, isNot(contains('f3')));
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Mancano la fattura e la ricevuta della carta'), findsOneWidget);
    });

    testWidgets('P6: in contanti la detrazione non vale, e si va a correggere la spesa', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni();
      s.server.spese['lavabo']!['pagamento'] = 'contanti';
      await AppVera(s.server).apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Pagata in contanti: la detrazione non vale');
      expect(indirizzoDi(tester), '/spesa/2027-01/lavabo');
    });
  });

  group('P8, «Raccogli tutto in una cartella»:', () {
    testWidgets('prima si prepara, e con un altro tocco si salva o si condivide', (tester) async {
      schermo(tester, telefono);
      final app = AppVera(serverDeiDisegni().server);
      await app.apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Raccogli tutto in una cartella');
      expect(app.condivisi, isEmpty, reason: 'il tocco è finito da un pezzo: iPhone direbbe di no');
      expect(find.text('2 spese, 3 documenti'), findsOneWidget);
      await toccaRiga(tester, 'Pronta: salva o condividi');
      expect(app.condivisi, [('Bagno - documenti.zip', 'PK documenti di bagno')]);
      // si può dare anche a qualcun altro
      await toccaRiga(tester, 'Pronta: salva o condividi');
      expect(app.condivisi, hasLength(2));
    });

    testWidgets('mentre si prepara lo dice, e chi esce e torna la trova', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server, app = AppVera(server);
      await app.apri(tester, '/progetti/bagno');
      await tester.ensureVisible(find.text('Raccogli tutto in una cartella'));
      server.viaggio = const Duration(seconds: 20);
      await tester.tap(find.text('Raccogli tutto in una cartella'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Raccolgo…'), findsOneWidget);
      expect(find.text('Può volerci un minuto. Se esci di qui va avanti lo stesso.'), findsOneWidget);
      await foto(tester, 'progetto/14 raccolgo 390x844');
      server.viaggio = Duration.zero;
      await tester.tap(find.bySemanticsLabel('Mese'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.bySemanticsLabel('Progetti').last);
      await tester.pump(const Duration(seconds: 40));
      await assesta(tester);
      await tester.ensureVisible(find.text('Pronta: salva o condividi'));
      expect(server.richieste.where((r) => r.endsWith('documenti.zip')), hasLength(1));
    });

    testWidgets('con un documento in più quella di prima non va più bene', (tester) async {
      schermo(tester, telefono);
      final s = serverDeiDisegni(), app = AppVera(s.server, scelta: () async => unFile('ricevuta.pdf'));
      await app.apri(tester, '/progetti/bagno');
      await toccaRiga(tester, 'Raccogli tutto in una cartella');
      expect(find.text('Pronta: salva o condividi'), findsOneWidget);
      await toccaRiga(tester, 'Manca la ricevuta della carta');
      await tocca(tester, riga('Ricevuta della carta'));
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Pronta: salva o condividi'), findsNothing);
      expect(find.text('Raccogli tutto in una cartella'), findsOneWidget);
    });

    testWidgets('se non si riesce lo dice, e si riprova', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server, app = AppVera(server);
      await app.apri(tester, '/progetti/bagno');
      server.guasto = Guasto.spento;
      await toccaRiga(tester, 'Raccogli tutto in una cartella');
      expect(find.text(muto), findsOneWidget);
      server.guasto = null;
      await toccaRiga(tester, 'Raccogli tutto in una cartella');
      app.guastoCondividi = StateError('troppo tardi');
      await toccaRiga(tester, 'Pronta: salva o condividi');
      expect(find.text('Qualcosa non ha funzionato. Riprova.'), findsOneWidget);
      app.guastoCondividi = null;
      await toccaRiga(tester, 'Pronta: salva o condividi');
      expect(app.condivisi, hasLength(1));
      expect(find.text('Qualcosa non ha funzionato. Riprova.'), findsNothing);
    });
  });

  group('modificare:', () {
    testWidgets('nome e budget; la pagina e la lista cambiano', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/bagno');
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      expect(tester.widget<Pulsante>(find.widgetWithText(Pulsante, 'Salva le modifiche')).onTap, isNull);
      await tester.enterText(find.byType(TextField).at(0), 'Bagno grande');
      await tester.enterText(find.byType(TextField).at(1), '5.000,50');
      await assesta(tester);
      await tocca(tester, find.text('Salva le modifiche'));
      expect((server.progetti['bagno']!['nome'], server.progetti['bagno']!['budget']), ('Bagno grande', 500050));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Bagno grande'), findsOneWidget);
      expect(find.text('€\u00A03.607,90'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.text('restano €\u00A03.607,90 di 5.000,50'), findsOneWidget);
    });

    testWidgets('uscendo con delle correzioni si chiede', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/bagno');
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tester.enterText(find.byType(TextField).at(2), 'Prima le tracce');
      await assesta(tester);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Continua a correggere'));
      expect(find.text('Prima le tracce'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Lascia perdere'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(server.progetti['bagno']!['nota'], '');
    });

    testWidgets('P9: segnato finito prende la data di oggi, e le frasi non lo propongono più', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      final app = await AppVera(server).apri(tester, '/progetti/bagno');
      Avvio avvio() => app.read(avvioProvider).requireValue;
      String? della(String frase) => leggiFrase(frase, oggi: DateTime(2027, 1, 16), avvio: avvio()).progetto;
      expect(della('colla 10 per il bagno'), 'bagno');

      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.text('Finito'));
      expect(find.text('Prende la data di oggi. Le frasi non lo propongono più, ma le spese restano.'), findsOneWidget);
      await tocca(tester, find.text('Salva le modifiche'));
      expect((server.progetti['bagno']!['stato'], server.progetti['bagno']!['fine']), ('finito', '2027-01-16'));
      expect(find.text('Finito'), findsOneWidget);
      expect(find.text('Avanzati'), findsOneWidget);
      expect(della('colla 10 per il bagno'), isNull);
      expect(della('colla 10 progetto bagno'), 'bagno', reason: 'nominato apposta vale ancora');

      // e si può tornare indietro
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.text('In corso').last);
      await tocca(tester, find.text('Salva le modifiche'));
      expect((server.progetti['bagno']!['stato'], server.progetti['bagno']!['fine']), ('in_corso', null));
    });
  });

  group('P10, eliminare:', () {
    testWidgets('senza spese si elimina, dopo averlo chiesto', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/terrazzo');
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      expect(find.text('Elimini «Terrazzo»?'), findsOneWidget);
      await tocca(tester, find.text('Lascialo'));
      expect(server.progetti, contains('terrazzo'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      await tocca(tester, find.text('Eliminalo'));
      expect(server.progetti, isNot(contains('terrazzo')));
      expect(indirizzoDi(tester), '/progetti');
      expect(find.byType(ProgettoPage), findsNothing);
      expect(find.text('Terrazzo'), findsNothing);
      expect(find.text('Eliminato: Terrazzo'), findsOneWidget);
    });

    testWidgets('con delle spese lo dice, e propone «finito»', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/bagno');
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      expect(find.text('Non si può eliminare'), findsOneWidget);
      await tocca(tester, find.text("Lascialo com'è"));
      expect(server.progetti['bagno']!['stato'], 'in_corso');
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      await tocca(tester, find.text('Segna come finito'));
      expect((server.progetti['bagno']!['stato'], server.progetti['bagno']!['fine']), ('finito', '2027-01-16'));
      expect(server.richieste, isNot(contains('DELETE /progetti/bagno')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Finito'), findsOneWidget);
    });

    testWidgets('contano anche le spese non ancora partite', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server, app = AppVera(server);
      final c = await app.apri(tester, '/progetti/terrazzo');
      server.guastoScritture = Guasto.spento;
      await c.read(codaProvider.notifier).salva(spesa('v', 5000, progetto: 'terrazzo'));
      await assesta(tester);
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      expect(find.text('Non si può eliminare'), findsOneWidget);
      expect(server.progetti, contains('terrazzo'));
    });

    testWidgets('se è il server a dire di no, si legge la sua frase', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/terrazzo');
      server.mettiSpesa(spesa('altrove', 5000, progetto: 'terrazzo')); // dal PC: qui non si sa ancora
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      await tocca(tester, find.text('Eliminalo'));
      expect(find.textContaining('Questo progetto ha delle spese: segnalo come finito.'), findsOneWidget);
      await tocca(tester, find.text('Segna come finito'));
      expect(server.progetti['terrazzo']!['stato'], 'finito');
    });

    testWidgets('uno già finito non si può segnare finito di nuovo: lo dice e basta', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/cucina');
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      expect(find.text('Non si può eliminare. Con lui andrebbero perse 3 spese.'), findsOneWidget);
    });

    testWidgets('senza rete non si elimina niente, e lo dice', (tester) async {
      schermo(tester, telefono);
      final server = serverDeiDisegni().server;
      await AppVera(server).apri(tester, '/progetti/terrazzo');
      server.guasto = Guasto.spento;
      await tocca(tester, find.bySemanticsLabel('Modifica il progetto'));
      await tocca(tester, find.bySemanticsLabel('Elimina il progetto'));
      await tocca(tester, find.text('Eliminalo'));
      expect(find.text(muto), findsOneWidget);
      expect(server.progetti, contains('terrazzo'));
    });
  });

  testWidgets('chi ha chiesto meno movimento vede tutto subito al suo posto', (tester) async {
    schermo(tester, const Size(390, 1400));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    final server = serverDeiDisegni().server, app = AppVera(server);
    await app.apri(tester, '/progetti/bagno');
    server.guasto = Guasto.spento;
    app.telefono.risveglio.add(null);
    await assesta(tester);
    expect(find.text('Il Raspberry non risponde: dati di oggi alle 10:00'), findsOneWidget);
    await toccaRiga(tester, 'Raccogli tutto in una cartella');
    expect(find.text(muto), findsOneWidget);
    server.guasto = null;
    app.telefono.risveglio.add(null);
    await assesta(tester);
    expect(find.text('Il Raspberry non risponde: dati di oggi alle 10:00'), findsNothing);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, const Size(390, 1400));
    await AppVera(serverDeiDisegni().server).apri(tester, '/progetti/bagno');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await toccaRiga(tester, 'Manca la ricevuta della carta');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
