import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/ricorrenti/bozza_voce.dart';
import 'package:carta/ricorrenti/ricorrente.dart';
import 'package:carta/ricorrenti/ricorrenti_page.dart';
import 'package:carta/ricorrenti/voce_page.dart';
import 'package:carta/spese/spesa.dart';

import 'attrezzi_ricorrenti.dart';

/// Il valore a destra in una delle righe.
String riga(WidgetTester tester, String nome) =>
    tester.widget<RigaValore>(find.widgetWithText(RigaValore, nome)).valore;

bool scelta(WidgetTester tester, String pillola) =>
    tester.widget<Pillola>(find.widgetWithText(Pillola, pillola)).scelta;

bool acceso(WidgetTester tester, String pulsante) =>
    tester.widget<Pulsante>(find.widgetWithText(Pulsante, pulsante)).onTap != null;

Finder get nome => find.byType(TextField).first;
Finder get importo => find.byType(TextField).at(1);

Future<void> scrivi(WidgetTester tester, Finder campo, String testo) async {
  await tester.enterText(campo, testo);
  await assesta(tester);
}

/// Sceglie un giorno del mese che si vede nel calendario, dopo [avanti] mesi.
Future<void> giorno(WidgetTester tester, String quale, String numero, {int avanti = 0}) async {
  await tocca(tester, find.text(quale));
  for (var i = 0; i < avanti; i++) {
    await tocca(tester, find.byIcon(Icons.chevron_right));
  }
  await tocca(tester, find.text(numero).last);
  await tocca(tester, find.text('Fatto'));
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('V1 · una voce nuova', (tester, misura) async {
      await apri(tester, indirizzo: '/ricorrenti/nuova');
      expect(acceso(tester, 'Salva la voce'), isFalse);
      await foto(tester, 'voce/01 nuova $misura');
      await scrivi(tester, nome, 'palestra');
      expect(find.text("Manca l'importo"), findsOneWidget);
      await scrivi(tester, importo, '45');
      await giorno(tester, 'La prima volta', '5', avanti: 1);
      expect(find.text('Si registra da sola il 5 di ogni mese, la prima volta il 5 febbraio.'), findsOneWidget);
      expect(acceso(tester, 'Salva la voce'), isTrue);
      await foto(tester, 'voce/02 nuova piena $misura');
      await tester.drag(find.byType(VocePage), const Offset(0, -2000));
      await assesta(tester);
      await foto(tester, 'voce/03 nuova piena in fondo $misura');
    });

    inOgniMisura('V6, V7 e V10 · una voce da cambiare o da chiudere, con la frase più lunga che c\'è', (
      tester,
      misura,
    ) async {
      await apri(
        tester,
        indirizzo: '/ricorrenti/x',
        ricorrenti: FinteRicorrenti.con(
          Ricorrenti(
            voci: [
              voce(
                'x',
                'Assicurazione della casa, del garage e di quello che c\'è dentro',
                variabile: true,
                cadenza: const Cadenza(15, Unita.mese),
                inizio: DateTime(2026, 11, 29),
                fine: DateTime(2031, 12, 31),
                abbonamento: true,
                preavviso: 45,
                prossima: DateTime(2028, 2, 29),
              ),
            ],
          ),
        ),
      );
      expect(find.text('15 mesi'), findsOneWidget);
      expect(find.textContaining("nei mesi corti l'ultimo giorno"), findsOneWidget);
      await foto(tester, 'voce/04 modifica $misura');
      await tester.drag(find.byType(VocePage), const Offset(0, -2000));
      await assesta(tester);
      await foto(tester, 'voce/05 modifica in fondo $misura');
      await tocca(tester, find.bySemanticsLabel('Chiudi la voce'));
      expect(find.text('Chiudi questa voce?'), findsOneWidget);
      await foto(tester, 'voce/06 chiudere $misura');
    });

    inOgniMisura('V1 e V8 · i fogli', (tester, misura) async {
      await apri(tester, indirizzo: '/ricorrenti/palestra');
      for (final (i, (cosa, titolo)) in const [
        ('La prima volta', 'La prima volta'),
        ('Fino a', 'Fino a'),
        ('Per disdire', 'Per disdire'),
        ('Categoria', 'Categoria'),
        ('Pagato con', 'Pagato con'),
        ('Progetto', 'Progetto'),
        ('Altro', 'Ogni quanto'),
      ].indexed) {
        await tocca(tester, find.text(cosa));
        expect(find.text(titolo), findsNWidgets(2), reason: 'il foglio «$titolo» si apre');
        await foto(tester, 'voce/${'${i + 7}'.padLeft(2, '0')} foglio $titolo $misura');
        await tocca(tester, find.bySemanticsLabel('Chiudi').last);
      }
      await tocca(tester, find.text('Per disdire'));
      await tocca(tester, find.text('Altri giorni prima…'));
      await foto(tester, 'voce/14 foglio Quanti giorni $misura');
    });

    inOgniMisura('con la tastiera aperta', (tester, misura) async {
      tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
      await apri(tester, indirizzo: '/ricorrenti/nuova');
      await scrivi(tester, nome, 'Palestra');
      expect(nome.hitTestable(), findsOneWidget);
      expect(find.text('Salva la voce').hitTestable(), findsOneWidget);
      await foto(tester, 'voce/15 con la tastiera $misura');
    });

    inOgniMisura('il server non risponde, o la voce non c\'è', (tester, misura) async {
      final finte = FinteRicorrenti.con(disegno)..guasto = assente;
      await apri(tester, indirizzo: '/ricorrenti/palestra', ricorrenti: finte);
      await scrivi(tester, importo, '48');
      await tocca(tester, find.text('Salva le modifiche'));
      expect(find.text(assente.messaggio), findsOneWidget);
      await foto(tester, 'voce/16 non salvata $misura');
      await tester.pumpWidget(const SizedBox());
      await apri(tester, indirizzo: '/ricorrenti/sparita');
      expect(find.text("Questa voce non c'è più"), findsOneWidget);
      await foto(tester, 'voce/17 sparita $misura');
    });
  });

  group('V1 · una voce nuova:', () {
    testWidgets('bastano nome, importo e giorno; il resto è proposto', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      await tocca(tester, find.bySemanticsLabel('Nuova voce ricorrente'));
      expect(tester.widget<TextField>(nome).autofocus, isTrue);
      expect(find.text('Affitto, bollette, abbonamenti: quello che torna'), findsOneWidget);
      await scrivi(tester, nome, 'palestra');
      await scrivi(tester, importo, '45,00');
      expect(find.text('Manca il giorno della prima volta'), findsOneWidget);
      await giorno(tester, 'La prima volta', '5', avanti: 1);
      expect(riga(tester, 'La prima volta'), 'venerdì 5 febbraio');
      expect(riga(tester, 'Categoria'), 'Persona', reason: 'la palestra si riconosce');
      await tocca(tester, find.text('Salva la voce'));

      final v = finte.salvata!;
      expect(
        (v.nome, v.importo, v.variabile, v.cadenza, v.inizio, v.fine),
        ('Palestra', 4500, false, Cadenza.mensile, DateTime(2027, 2, 5), null),
      );
      expect(
        (v.categoria, v.ambito, v.pagamento, v.progetto, v.abbonamento, v.preavviso),
        ('persona', Ambito.personale, Pagamento.carta, null, false, null),
      );
      expect(v.id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(v.modificata, greaterThan(1700000000000));
      expect(find.byType(VocePage), findsNothing);
      expect(indirizzoDi(tester), '/ricorrenti');
      expect(find.text('Salvata: Palestra, la prima volta il 5 febbraio'), findsOneWidget);
    });

    testWidgets('una bolletta: cambia ogni volta, ogni due mesi, con l\'addebito', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, indirizzo: '/ricorrenti/nuova', ricorrenti: finte);
      await scrivi(tester, nome, 'Acqua');
      await scrivi(tester, importo, '30');
      await tocca(tester, find.text('Cambia ogni volta'));
      expect(find.byType(TextField), findsOneWidget, reason: "l'importo non si scrive adesso");
      await tocca(tester, find.text('2 mesi'));
      await giorno(tester, 'La prima volta', '28');
      expect(
        find.text(
          "Scade il 28, ogni 2 mesi. La prima volta il 28 gennaio, poi il 28 marzo. L'importo te lo chiedo una settimana prima.",
        ),
        findsOneWidget,
      );
      await tocca(tester, find.text('Salva la voce'));
      final v = finte.salvata!;
      expect((v.variabile, v.importo, v.cadenza), (true, null, const Cadenza(2, Unita.mese)));
      expect((v.categoria, v.ambito, v.pagamento), ('bollette', Ambito.casa, Pagamento.addebito));
      expect(v.corpo()['importo'], isNull);
    });

    testWidgets('dice che cosa manca, e che cosa non va', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/ricorrenti/nuova');
      await scrivi(tester, importo, '12');
      expect(find.text('Manca il nome'), findsOneWidget);
      await scrivi(tester, nome, 'Affitto');
      await scrivi(tester, importo, 'tanto');
      expect(find.text("L'importo si scrive così: 42,50"), findsOneWidget);
      await scrivi(tester, importo, '650');
      expect(riga(tester, 'Categoria'), 'Casa e lavori');
      expect(acceso(tester, 'Salva la voce'), isFalse);
    });

    testWidgets('quello che si sceglie vince su quello che si propone', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, indirizzo: '/ricorrenti/nuova', ricorrenti: finte);
      await tocca(tester, find.text('Categoria'));
      await tocca(tester, find.text('Salute'));
      await tocca(tester, find.text('Pagato con'));
      await tocca(tester, find.text('Bonifico'));
      await tocca(tester, find.text('Progetto'));
      expect(find.text('Terrazzo'), findsNothing, reason: 'è finito');
      await tocca(tester, find.text('Garage'));
      expect(riga(tester, 'È una spesa'), 'Di casa', reason: 'il lavoro di un progetto è di casa');
      await tocca(tester, find.text('È una spesa'));
      await scrivi(tester, nome, 'Palestra');
      await scrivi(tester, importo, '45');
      await giorno(tester, 'La prima volta', '20');
      await tocca(tester, find.text('Salva la voce'));
      final v = finte.salvata!;
      expect(
        (v.categoria, v.pagamento, v.progetto, v.ambito),
        ('salute', Pagamento.bonifico, 'garage', Ambito.personale),
      );
    });

    testWidgets('senza rete resta tutto scritto, e riprovando la voce è la stessa', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno)..guasto = assente;
      final app = await apri(tester, indirizzo: '/ricorrenti/nuova', ricorrenti: finte);
      await scrivi(tester, nome, 'Palestra');
      await scrivi(tester, importo, '45');
      await giorno(tester, 'La prima volta', '20');
      await tocca(tester, find.text('Salva la voce'));
      expect(find.text(assente.messaggio), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Palestra'), findsOneWidget);
      expect(app.read(bozzaVoceProvider).piena, isTrue);
      finte.guasto = const ErroreRete(TipoErrore.rifiutata, "Questa categoria non c'è più: scegline un'altra");
      await tocca(tester, find.text('Salva la voce'));
      expect(find.text("Questa categoria non c'è più: scegline un'altra"), findsOneWidget);
      finte.guasto = null;
      await tocca(tester, find.text('Salva la voce'));
      expect(finte.chiamate.where((c) => c.startsWith('salva')).toSet(), hasLength(1));
      expect(app.read(bozzaVoceProvider).piena, isFalse);
      // aperta da sola, si torna all'elenco
      expect(indirizzoDi(tester), '/ricorrenti');
    });

    testWidgets('mentre salva non si salva due volte', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno)..attesa = const Duration(seconds: 1);
      await apri(tester, indirizzo: '/ricorrenti/palestra', ricorrenti: finte);
      await scrivi(tester, importo, '48');
      await tester.tap(find.text('Salva le modifiche'));
      await tester.pump();
      expect(find.text('Salvo…'), findsOneWidget);
      await tester.tap(find.text('Salvo…'));
      await tester.pump(const Duration(seconds: 1));
      await assesta(tester);
      expect(finte.chiamate.where((c) => c.startsWith('salva')), hasLength(1));
      expect(find.byType(RicorrentiPage), findsOneWidget);
    });
  });

  testWidgets('V6 · il 31 si può scegliere, e si dice che cosa succede nei mesi corti', (tester) async {
    schermo(tester, const Size(390, 844));
    final finte = FinteRicorrenti.con(disegno);
    await apri(tester, indirizzo: '/ricorrenti/nuova', ricorrenti: finte);
    await scrivi(tester, nome, 'Affitto');
    await scrivi(tester, importo, '650');
    await giorno(tester, 'La prima volta', '31');
    expect(
      find.text(
        "Si registra da sola il 31 di ogni mese, nei mesi corti l'ultimo giorno. La prima volta il 31 gennaio.",
      ),
      findsOneWidget,
    );
    await tocca(tester, find.text('Salva la voce'));
    expect(finte.salvata!.inizio, DateTime(2027, 1, 31));
  });

  group('ogni quanto e fino a quando:', () {
    testWidgets('una cadenza fuori dalle solite', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/ricorrenti/palestra');
      expect(scelta(tester, 'Mese'), isTrue);
      await tocca(tester, find.text('Altro'));
      await scrivi(tester, find.byType(TextField).last, '61');
      await tocca(tester, find.text('settimane'));
      await tocca(tester, find.text('Fatto'));
      expect(find.text('Scrivi un numero da 1 a 60'), findsOneWidget);
      await scrivi(tester, find.byType(TextField).last, '5');
      await tocca(tester, find.text('Fatto'));
      expect(scelta(tester, '5 settimane'), isTrue);
      expect(scelta(tester, 'Mese'), isFalse);
      expect(find.textContaining('ogni 5 settimane'), findsOneWidget);
      await tocca(tester, find.text('Anno'));
      expect(scelta(tester, 'Altro'), isFalse);
    });

    testWidgets('la fine si mette e si toglie, e se non resta niente lo dice', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, indirizzo: '/ricorrenti/palestra', ricorrenti: finte);
      await giorno(tester, 'Fino a', '6', avanti: 1);
      expect(riga(tester, 'Fino a'), 'sabato 6 febbraio');
      expect(find.text('Si registra da sola una volta sola, il 5 febbraio.'), findsOneWidget);
      await giorno(tester, 'Fino a', '4');
      expect(find.text('Finisce qui: da adesso non si registra più niente.'), findsOneWidget);
      expect(acceso(tester, 'Salva le modifiche'), isTrue, reason: 'chiuderla così è un modo buono');
      await tocca(tester, find.text('Fino a'));
      await tocca(tester, find.text('Non finisce').last);
      expect(riga(tester, 'Fino a'), 'Non finisce');
      expect(acceso(tester, 'Salva le modifiche'), isFalse, reason: "è com'era");
    });

    testWidgets('una voce nuova già finita non si salva', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/ricorrenti/nuova');
      await scrivi(tester, nome, 'Corso');
      await scrivi(tester, importo, '60');
      await giorno(tester, 'La prima volta', '20');
      await giorno(tester, 'Fino a', '20');
      expect(find.text('Si registra da sola una volta sola, il 20 gennaio.'), findsOneWidget);
      await giorno(tester, 'La prima volta', '25');
      expect(find.text('Così finisce prima di cominciare: sposta la fine, o toglila.'), findsOneWidget);
      expect(acceso(tester, 'Salva la voce'), isFalse);
    });
  });

  group('V8 · per disdire:', () {
    testWidgets('si sceglie quanto prima, anche fuori dai soliti', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, indirizzo: '/ricorrenti/palestra', ricorrenti: finte);
      expect(riga(tester, 'Per disdire'), 'Non è un abbonamento');
      await tocca(tester, find.text('Per disdire'));
      await tocca(tester, find.text('30 giorni prima'));
      expect(riga(tester, 'Per disdire'), '30 giorni prima');
      await tocca(tester, find.text('Per disdire'));
      await tocca(tester, find.text('Altri giorni prima…'));
      await scrivi(tester, find.byType(TextField).last, '45');
      await tocca(tester, find.text('Fatto'));
      expect(riga(tester, 'Per disdire'), '45 giorni prima');
      await tocca(tester, find.text('Salva le modifiche'));
      expect((finte.salvata!.abbonamento, finte.salvata!.preavviso), (true, 45));
    });

    testWidgets('un abbonamento senza preavviso resta com\'è cambiando altro', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, indirizzo: '/ricorrenti/film', ricorrenti: finte);
      expect(riga(tester, 'Per disdire'), 'Quando si vuole');
      await scrivi(tester, nome, 'Film');
      await tocca(tester, find.text('Salva le modifiche'));
      expect((finte.salvata!.abbonamento, finte.salvata!.preavviso), (true, null));
    });
  });

  group('V7 · cambiare:', () {
    testWidgets('il prezzo dice da quando vale', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      await tocca(tester, find.text('Palestra'));
      expect(find.widgetWithText(TextField, '45,00'), findsOneWidget);
      expect(acceso(tester, 'Salva le modifiche'), isFalse);
      await scrivi(tester, importo, '48');
      expect(
        find.text('Da €\u00A045,00 a €\u00A048,00 dal 5 febbraio. Le spese già registrate restano com\'erano.'),
        findsOneWidget,
      );
      await tocca(tester, find.text('Salva le modifiche'));
      final v = finte.salvata!;
      expect((v.id, v.importo, v.inizio, v.categoria), ('palestra', 4800, DateTime(2026, 1, 5), 'persona'));
      expect(v.modificata, greaterThan(palestra.modificata), reason: "anche con l'orologio del telefono indietro");
      expect(find.text('Cambiata: Palestra'), findsOneWidget);
      expect(indirizzoDi(tester), '/ricorrenti');
    });

    testWidgets('rimettendo tutto com\'era non c\'è niente da salvare né da perdere', (tester) async {
      schermo(tester, const Size(390, 844));
      final app = await apri(tester, indirizzo: '/ricorrenti/palestra');
      await scrivi(tester, importo, '48');
      expect(app.read(bozzaVoceProvider).piena, isTrue);
      await scrivi(tester, importo, '45');
      expect(app.read(bozzaVoceProvider).piena, isFalse);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(VocePage), findsNothing);
    });
  });

  group('V10 · chiudere o eliminare:', () {
    testWidgets('con delle spese si chiude: lo dice prima, e in evidenza c\'è di lasciarla', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      await tocca(tester, find.text('Palestra'));
      await tocca(tester, find.bySemanticsLabel('Chiudi la voce'));
      expect(
        find.text('Palestra: da oggi non si registra più niente. Le 13 spese già registrate restano.'),
        findsOneWidget,
      );
      expect(tester.widget<Pulsante>(find.widgetWithText(Pulsante, 'Lasciala')).primario, isTrue);
      await tocca(tester, find.text('Lasciala'));
      expect(finte.chiamate.where((c) => c.startsWith('togli')), isEmpty);
      await tocca(tester, find.bySemanticsLabel('Chiudi la voce'));
      await tocca(tester, find.text('Chiudila'));
      expect(finte.chiamate, contains('togli palestra'));
      expect(find.text('Chiusa: Palestra'), findsOneWidget);
      expect(indirizzoDi(tester), '/ricorrenti');
    });

    testWidgets('con una sola, e senza nessuna', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/ricorrenti/internet');
      await tocca(tester, find.bySemanticsLabel('Chiudi la voce'));
      expect(find.textContaining('La spesa già registrata resta.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, indirizzo: '/ricorrenti/assicurazione', ricorrenti: finte);
      await tocca(tester, find.bySemanticsLabel('Elimina la voce'));
      expect(find.text('Elimini questa voce?'), findsOneWidget);
      expect(find.text('Assicurazione casa non ha ancora registrato spese: sparisce del tutto.'), findsOneWidget);
      await tocca(tester, find.text('Eliminala'));
      expect(find.text('Eliminata: Assicurazione casa'), findsOneWidget);
    });

    testWidgets('se non riesce resta com\'è, e lo dice', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/ricorrenti/palestra', ricorrenti: FinteRicorrenti.con(disegno)..guasto = assente);
      await tocca(tester, find.bySemanticsLabel('Chiudi la voce'));
      await tocca(tester, find.text('Chiudila'));
      expect(find.text(assente.messaggio), findsOneWidget);
      expect(find.byType(VocePage), findsOneWidget);
    });

    testWidgets('una finita con delle spese non si chiude di nuovo, ma si può riaprire', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(Ricorrenti(voci: [corso]));
      await apri(tester, indirizzo: '/ricorrenti/corso', ricorrenti: finte);
      expect(find.bySemanticsLabel('Chiudi la voce'), findsNothing);
      await tocca(tester, find.text('Fino a'));
      await tocca(tester, find.text('Non finisce'));
      expect(find.text('Si registra da sola il 10 di ogni mese, la prossima volta il 10 febbraio.'), findsOneWidget);
      await tocca(tester, find.text('Salva le modifiche'));
      expect(finte.salvata!.fine, isNull);
    });
  });

  group('uscire:', () {
    testWidgets('con qualcosa di scritto si chiede, anche con «indietro» del browser', (tester) async {
      schermo(tester, const Size(390, 844));
      final app = await apri(tester);
      await tocca(tester, find.bySemanticsLabel('Nuova voce ricorrente'));
      await scrivi(tester, nome, 'Palestra');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      expect(tester.widget<Pulsante>(find.widgetWithText(Pulsante, 'Continua a scrivere')).primario, isTrue);
      await tocca(tester, find.text('Continua a scrivere'));
      await indietroDelBrowser(tester, '/ricorrenti');
      await indietroDelBrowser(tester, '/ricorrenti');
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget, reason: 'una domanda sola');
      await tocca(tester, find.text('Butta via'));
      expect(find.byType(VocePage), findsNothing);
      expect(app.read(bozzaVoceProvider).vuota, isTrue);
      await tocca(tester, find.bySemanticsLabel('Nuova voce ricorrente'));
      expect(find.widgetWithText(TextField, 'Palestra'), findsNothing);
    });

    testWidgets('cambiandone una le parole sono altre', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.text('Palestra'));
      await scrivi(tester, importo, '48');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Lasci perdere le modifiche?'), findsOneWidget);
      await tocca(tester, find.text('Lascia perdere'));
      await tocca(tester, find.text('Palestra'));
      expect(find.widgetWithText(TextField, '45,00'), findsOneWidget);
    });

    testWidgets('A5 · se scade l\'accesso quello che è scritto si ritrova', (tester) async {
      schermo(tester, const Size(390, 844));
      final sessione = FintaSessione(Future.value(io));
      await apri(tester, sessione: sessione);
      await tocca(tester, find.bySemanticsLabel('Nuova voce ricorrente'));
      await scrivi(tester, nome, 'Palestra');
      await tocca(tester, find.text('Anno'));
      sessione.scade();
      await assesta(tester);
      expect(find.byType(AccessoPage), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
      await tester.enterText(find.byType(TextField).last, 'inventata');
      await tocca(tester, find.text('Entra'));
      expect(find.widgetWithText(TextField, 'Palestra'), findsOneWidget);
      expect(scelta(tester, 'Anno'), isTrue);
    });

    testWidgets('sul computer Invio va avanti e poi salva, Esc chiude', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      await tocca(tester, find.text('Palestra'));
      await scrivi(tester, nome, 'Palestra nuova');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await assesta(tester);
      expect(tester.widget<TextField>(importo).focusNode!.hasFocus, isTrue);
      await scrivi(tester, importo, '50');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await assesta(tester);
      expect((finte.salvata!.nome, finte.salvata!.importo), ('Palestra nuova', 5000));
      await tocca(tester, find.text('Internet'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      expect(find.byType(VocePage), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  testWidgets('chi ha chiesto meno movimento passa da un importo all\'altro senza vederne', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/ricorrenti/palestra');
    for (final (pillola, campi) in const [('Cambia ogni volta', 1), ('Sempre uguale', 2)]) {
      await tester.tap(find.text(pillola));
      await tester.pump();
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(campi), reason: pillola);
    }
  });

  testWidgets('aperta dal suo indirizzo aspetta le voci, e se non arrivano si riprova', (tester) async {
    schermo(tester, const Size(390, 844));
    final finte = FinteRicorrenti();
    await apri(tester, indirizzo: '/ricorrenti/palestra', ricorrenti: finte);
    expect(find.text('Cerco la voce…'), findsOneWidget);
    finte.state = const AsyncError(assente, StackTrace.empty);
    await assesta(tester);
    await tocca(tester, find.text('Riprova'));
    expect(finte.chiamate, ['aggiorna']);
    finte.metti(disegno);
    await assesta(tester);
    expect(find.widgetWithText(TextField, 'Palestra'), findsOneWidget);
  });
}
