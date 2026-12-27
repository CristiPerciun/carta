import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/accesso/accesso_page.dart';
import 'package:quaderno_app/comune/parti.dart';
import 'package:quaderno_app/comune/rete.dart';
import 'package:quaderno_app/mese/mese_page.dart';
import 'package:quaderno_app/spese/bozza.dart';
import 'package:quaderno_app/spese/elenco_page.dart';
import 'package:quaderno_app/spese/nuova_page.dart';
import 'package:quaderno_app/spese/spesa.dart';

import 'attrezzi.dart';

/// Il valore scritto a destra in una delle righe.
String riga(WidgetTester tester, String nome) {
  final r = find.ancestor(of: find.text(nome), matching: find.byType(Premibile));
  final testi = tester.widgetList<Text>(find.descendant(of: r, matching: find.byType(Text)));
  return testi.last.data!.replaceAll('\u00A0', ' ');
}

bool acceso(WidgetTester tester, String pulsante) =>
    tester.widget<Pulsante>(find.widgetWithText(Pulsante, pulsante)).onTap != null;

Future<void> scrivi(WidgetTester tester, String frase) async {
  await tester.enterText(find.byType(TextField).first, frase);
  await assesta(tester);
}

const pieno = ErroreRete(TipoErrore.guasto, 'Non riesco a salvarla su questo dispositivo: forse manca spazio.');

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('vuota', (tester, misura) async {
      await apri(tester, indirizzo: '/nuova');
      expect(find.text('Conad 42,50 ieri'), findsOneWidget);
      expect(riga(tester, 'Importo'), '—');
      expect(riga(tester, 'Quando'), 'oggi, sabato 16 gennaio');
      expect(acceso(tester, 'Salva la spesa'), isFalse);
      await foto(tester, 'nuova/01 vuota $misura');
    });

    inOgniMisura('la frase dei disegni', (tester, misura) async {
      await apri(tester, indirizzo: '/nuova');
      await scrivi(tester, 'vernice 38 euro progetto bagno');
      expect(find.text('Conad 42,50 ieri').hitTestable(), findsNothing);
      expect(riga(tester, 'Importo'), '€ 38,00');
      expect(riga(tester, 'Dove o cosa'), 'Vernice');
      expect(riga(tester, 'Categoria'), 'Casa e lavori');
      expect(riga(tester, 'Progetto'), 'Bagno');
      expect(riga(tester, 'È una spesa'), 'Di casa');
      expect(find.text('Tocca una riga per correggerla'), findsOneWidget);
      expect(acceso(tester, 'Salva la spesa'), isTrue);
      await foto(tester, 'nuova/02 capita $misura');
    });

    inOgniMisura('salvare non riesce', (tester, misura) async {
      await apri(tester, indirizzo: '/nuova', coda: FintaCoda()..guasto = pieno);
      await scrivi(tester, 'bar 3,20');
      await tocca(tester, find.text('Salva la spesa'));
      expect(find.text(pieno.messaggio), findsOneWidget);
      expect(find.text('bar 3,20'), findsOneWidget);
      await foto(tester, 'nuova/03 non salvata $misura');
    });

    inOgniMisura('i fogli delle righe', (tester, misura) async {
      await apri(tester, indirizzo: '/nuova');
      await scrivi(tester, 'vernice 38 euro progetto bagno');
      for (final (i, nome) in ['Importo', 'Dove o cosa', 'Quando', 'Categoria', 'Progetto', 'Pagato con'].indexed) {
        await tocca(tester, find.text(nome));
        expect(find.text(nome), findsNWidgets(2), reason: 'il foglio «$nome» si apre');
        await foto(
          tester,
          'nuova/${i + 4} foglio $nome $misura'
              .replaceFirst('/4', '/04')
              .replaceFirst('/5', '/05')
              .replaceFirst('/6', '/06')
              .replaceFirst('/7', '/07')
              .replaceFirst('/8', '/08')
              .replaceFirst('/9', '/09'),
        );
        await tocca(tester, find.bySemanticsLabel('Chiudi').last);
      }
    });

    inOgniMisura('con la tastiera aperta', (tester, misura) async {
      final alta = tester.view.physicalSize.height * .42;
      tester.view.viewInsets = FakeViewPadding(bottom: alta);
      await apri(tester, indirizzo: '/nuova');
      await scrivi(tester, 'bar 3,20');
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      expect(find.text('Salva la spesa').hitTestable(), findsOneWidget);
      await foto(tester, 'nuova/10 con la tastiera $misura');
      await tocca(tester, find.text('Importo'));
      expect(find.text('Fatto').hitTestable(), findsOneWidget);
      await foto(tester, 'nuova/11 importo con la tastiera $misura');
    });
  });

  group('scrivere:', () {
    inOgniMisura('tornando al mese la spesa si vede, sopra la frase «Salvata»', (tester, misura) async {
      await apri(tester);
      // dal pulsante che c'è sempre, senza spostare la pagina
      await tester.tap(find.bySemanticsLabel('Nuova spesa'));
      await assesta(tester);
      await scrivi(tester, 'gelato 3,20');
      await tocca(tester, find.text('Salva la spesa'));
      final riga = tester.getRect(find.text('Gelato'));
      final avviso = tester.getRect(find.byType(SnackBar));
      expect(riga.bottom, lessThan(avviso.top + 8));
      expect(find.text('Gelato').hitTestable(), findsOneWidget);
      await foto(tester, 'nuova/12 salvata $misura');
    });

    testWidgets('«bar 3,20» si salva e si torna al mese', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda();
      final app = await apri(tester, coda: coda);
      await tocca(tester, find.text('Scrivi'));
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      await scrivi(tester, 'bar 3,20');
      expect(app.read(bozzaProvider).piena, isTrue);
      await tocca(tester, find.text('Salva la spesa'));

      expect(find.byType(NuovaPage), findsNothing);
      expect(indirizzoDi(tester), '/');
      expect(find.text('Salvata: Bar, €\u00A03,20'), findsOneWidget);
      expect(app.read(bozzaProvider).piena, isFalse);
      final salvata = coda.state.single.dopo!;
      expect(
        (salvata.importo, salvata.data, salvata.categoria, salvata.ambito),
        (320, oggi, 'fuori', Ambito.personale),
      );
    });

    testWidgets('gli esempi riempiono il campo', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova', coda: coda);
      await tocca(tester, find.text('idraulico 480 bonifico il 7'));
      expect(riga(tester, 'Importo'), '€ 480,00');
      expect(riga(tester, 'Pagato con'), 'Bonifico');
      expect(riga(tester, 'Quando'), 'giovedì 7 gennaio');

      // non è tra le ultime: si dice dov'è
      await tocca(tester, find.text('Salva la spesa'));
      expect(find.text('Salvata: Idraulico, €\u00A0480,00, giovedì 7'), findsOneWidget);
      await tocca(tester, find.text('Vedi'));
      expect(find.byType(ElencoPage), findsOneWidget);
    });

    testWidgets('dice che cosa manca', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/nuova');
      expect(find.text('Oppure tocca le righe e riempile a mano'), findsOneWidget);
      await scrivi(tester, 'bar');
      expect(find.text("Manca l'importo"), findsOneWidget);
      expect(acceso(tester, 'Salva la spesa'), isFalse);
      await scrivi(tester, '3,20');
      expect(find.text('Manca il negozio o che cosa hai comprato'), findsOneWidget);
    });

    testWidgets('una correzione resta anche continuando a scrivere', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova', coda: coda);
      await scrivi(tester, 'bar 3,20');
      await tocca(tester, find.text('Categoria'));
      await tocca(tester, find.text('Persona'));
      await tocca(tester, find.text('È una spesa'));
      await tocca(tester, find.text('Pagato con'));
      await tocca(tester, find.text('Contanti'));
      expect(riga(tester, 'È una spesa'), 'Di casa');

      await scrivi(tester, 'bar 4,20 ieri');
      expect(riga(tester, 'Importo'), '€ 4,20');
      expect(riga(tester, 'Quando'), 'ieri, venerdì 15 gennaio');
      expect(riga(tester, 'Categoria'), 'Persona');
      expect(riga(tester, 'È una spesa'), 'Di casa');
      expect(riga(tester, 'Pagato con'), 'Contanti');

      await tocca(tester, find.text('Salva la spesa'));
      final s = coda.state.single.dopo!;
      expect((s.categoria, s.ambito, s.pagamento), ('persona', Ambito.casa, Pagamento.contanti));
    });

    testWidgets('tornando da un foglio si continua la frase, non la si riscrive', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      await apri(tester, indirizzo: '/nuova');
      await scrivi(tester, 'bar 3,20');
      // dal campo, con il fuoco ancora lì, si apre la domanda e si torna indietro
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      await tocca(tester, find.text('Continua a scrivere'));
      final campo = tester.widget<EditableText>(find.byType(EditableText));
      expect(campo.focusNode.hasFocus, isTrue);
      expect(campo.controller.selection.isCollapsed, isTrue);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('senza categorie il foglio dice perché', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/nuova', dati: const AsyncLoading());
      await scrivi(tester, 'bar 3,20');
      await tocca(tester, find.text('Categoria'));
      expect(find.text('Arrivano appena il Raspberry risponde.'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Chiudi').last);
      // salvare si può lo stesso
      expect(acceso(tester, 'Salva la spesa'), isTrue);
    });

    testWidgets('si può fare tutto dalle righe, senza frase', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova', coda: coda);

      await tocca(tester, find.text('Importo'));
      await tester.enterText(find.byType(TextField).last, 'dodici');
      await tocca(tester, find.text('Fatto'));
      expect(find.text('Scrivi un importo, per esempio 42,50'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '1.234,56');
      await tocca(tester, find.text('Fatto'));
      expect(riga(tester, 'Importo'), '€ 1.234,56');

      await tocca(tester, find.text('Dove o cosa'));
      await tester.enterText(find.byType(TextField).last, '  Ikea ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await assesta(tester);
      expect(riga(tester, 'Dove o cosa'), 'Ikea');

      await tocca(tester, find.text('Quando'));
      await tocca(tester, find.text('5'));
      await tocca(tester, find.text('Fatto'));
      expect(riga(tester, 'Quando'), 'martedì 5 gennaio');

      // il lavoro di un progetto è di casa
      expect(riga(tester, 'È una spesa'), 'Personale');
      await tocca(tester, find.text('Progetto'));
      await tocca(tester, find.text('Garage'));
      expect(riga(tester, 'Progetto'), 'Garage');
      expect(riga(tester, 'È una spesa'), 'Di casa');
      await tocca(tester, find.text('È una spesa'));
      expect(riga(tester, 'È una spesa'), 'Personale');
      await tocca(tester, find.text('Progetto'));
      await tocca(tester, find.text('Nessuno').last);
      expect(riga(tester, 'Progetto'), 'Nessuno');

      await tocca(tester, find.text('Salva la spesa'));
      final s = coda.state.single.dopo!;
      expect(
        (s.importo, s.descrizione, s.data, s.categoria, s.progetto),
        (123456, 'Ikea', DateTime(2027, 1, 5), Categoria.senza, null),
      );
    });

    testWidgets('se non si salva resta tutto lì, e riprovando non diventa doppia', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda()..guasto = pieno;
      final app = await apri(tester, indirizzo: '/nuova', coda: coda);
      await scrivi(tester, 'bar 3,20');
      await tocca(tester, find.text('Salva la spesa'));
      expect(find.text(pieno.messaggio), findsOneWidget);
      expect(riga(tester, 'Importo'), '€ 3,20');
      expect(app.read(bozzaProvider).piena, isTrue);

      coda.guasto = null;
      await tocca(tester, find.text('Salva la spesa'));
      expect(find.byType(MesePage), findsOneWidget);
      expect(coda.chiamate, hasLength(2));
      expect(coda.chiamate.toSet(), hasLength(1), reason: 'lo stesso id');
    });
  });

  group('la tastiera:', () {
    testWidgets('sul computer Invio salva ed Esc chiude', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      final coda = FintaCoda();
      await apri(tester, coda: coda);
      await tocca(tester, find.text('Scrivi'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      expect(find.byType(NuovaPage), findsNothing);

      await tocca(tester, find.text('Scrivi'));
      await scrivi(tester, 'bar');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await assesta(tester);
      expect(coda.chiamate, isEmpty, reason: "manca l'importo");
      await scrivi(tester, 'bar 3,20');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await assesta(tester);
      expect(coda.chiamate, hasLength(1));
      expect(find.byType(NuovaPage), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Invio su una riga la apre, non salva', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova', coda: coda);
      await scrivi(tester, 'bar 3,20');
      // dal campo alla prima riga: le frasi d'esempio non ci sono più
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await assesta(tester);
      await foto(tester, 'nuova/13 riga scelta con Tab 1280x800');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await assesta(tester);
      expect(find.text('Fatto'), findsOneWidget);
      expect(coda.chiamate, isEmpty);
      // Esc chiude il foglio, e poi chiede se si può chiudere la pagina
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      expect(find.text('Fatto'), findsNothing);
      expect(find.byType(NuovaPage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('sul telefono «fine» chiude la tastiera e basta', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda();
      await apri(tester, indirizzo: '/nuova', coda: coda);
      await scrivi(tester, 'bar 3,20');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await assesta(tester);
      expect(coda.chiamate, isEmpty);
      expect(find.byType(NuovaPage), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isFalse);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('uscire:', () {
    testWidgets('senza niente di scritto si esce subito', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/nuova');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(MesePage), findsOneWidget);
      expect(find.byType(NuovaPage), findsNothing);
    });

    testWidgets('con qualcosa di scritto si chiede', (tester) async {
      schermo(tester, const Size(390, 844));
      final app = await apri(tester);
      await tocca(tester, find.text('Scrivi'));
      await scrivi(tester, 'bar 3,20');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      await foto(tester, 'nuova/14 uscire 390x844');
      await tocca(tester, find.text('Continua a scrivere'));
      expect(find.text('bar 3,20'), findsOneWidget);
      expect(app.read(bozzaProvider).piena, isTrue);

      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Butta via'));
      expect(find.byType(NuovaPage), findsNothing);
      expect(app.read(bozzaProvider).piena, isFalse);
      await tocca(tester, find.text('Scrivi'));
      expect(find.text('bar 3,20'), findsNothing);
    });

    testWidgets('anche con «indietro» del browser', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.text('Scrivi'));
      await scrivi(tester, 'bar 3,20');
      await indietroDelBrowser(tester, '/');
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      // un altro «indietro» non fa comparire due domande
      await indietroDelBrowser(tester, '/');
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      await tocca(tester, find.text('Continua a scrivere'));
      expect(find.text('bar 3,20'), findsOneWidget);
      expect(indirizzoDi(tester), '/nuova');

      await indietroDelBrowser(tester, '/');
      await tocca(tester, find.text('Butta via'));
      expect(find.byType(NuovaPage), findsNothing);
      expect(indirizzoDi(tester), '/');
    });

    testWidgets("se scade l'accesso la frase si ritrova dopo essere rientrati", (tester) async {
      schermo(tester, const Size(390, 844));
      final sessione = FintaSessione(Future.value(io));
      await apri(tester, sessione: sessione);
      await tocca(tester, find.text('Scrivi'));
      await scrivi(tester, 'bar 3,20');
      await tocca(tester, find.text('Categoria'));
      await tocca(tester, find.text('Persona'));

      sessione.scade();
      await assesta(tester);
      expect(find.byType(AccessoPage), findsOneWidget);
      expect(find.text('Butti via quello che hai scritto?'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
      await tester.enterText(find.byType(TextField).last, 'inventata');
      await tocca(tester, find.text('Entra'));
      expect(find.byType(NuovaPage), findsOneWidget);
      expect(find.text('bar 3,20'), findsOneWidget);
      expect(riga(tester, 'Categoria'), 'Persona');
    });
  });
}
