import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/accesso/password_salvata.dart';
import 'package:carta/accesso/sessione.dart';
import 'package:carta/comune/deposito.dart';
import 'package:carta/comune/deposito_altrove.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/elenco_page.dart';

import 'attrezzi.dart';

const sbagliata = ErroreRete(TipoErrore.sessione, 'Email o password non giuste.');

FintaSessione fuori({Object? rifiuto}) => FintaSessione(Future.value(), rifiuto: rifiuto);

class CassaforteRotta implements Cassaforte {
  @override
  Future<String> chiudi(String testo) => throw StateError('niente chiave');

  @override
  Future<String?> apri(String chiuso) async => null;
}

Future<void> compila(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
  await tester.enterText(find.byType(TextField).last, 'inventata');
}

void main() {
  inOgniMisura('ci sta tutto', (tester, misura) async {
    await apri(tester, sessione: fuori());
    expect(find.byType(AccessoPage), findsOneWidget);
    await foto(tester, 'accesso/01 vuoto $misura');
  });

  inOgniMisura("ci sta tutto, con un errore e la tastiera", (tester, misura) async {
    const lungo = ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');
    await apri(tester, sessione: fuori(rifiuto: lungo));
    await compila(tester);
    tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
    await assesta(tester);
    await tocca(tester, find.text('Entra'));
    expect(find.text(lungo.messaggio), findsOneWidget);
    await foto(tester, 'accesso/02 errore e tastiera $misura');
  });

  testWidgets('si entra, e intanto non si può premere due volte', (tester) async {
    schermo(tester, const Size(390, 844));
    final sessione = fuori();
    await apri(tester, sessione: sessione);
    await compila(tester);
    await tester.tap(find.text('Entra'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Entro…'), findsOneWidget);
    await foto(tester, 'accesso/03 mentre entra 390x844');
    await tester.tap(find.text('Entro…'));
    await assesta(tester);
    expect(sessione.provati, [('prova@casa.test', 'inventata')]);
    expect(find.byType(MesePage), findsOneWidget);
  });

  testWidgets('A3: se la password è sbagliata lo dice, e resta quello che era scritto', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, sessione: fuori(rifiuto: sbagliata));
    await compila(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await assesta(tester);
    expect(find.text(sbagliata.messaggio), findsOneWidget);
    expect(find.text('prova@casa.test'), findsOneWidget);
    expect(find.byType(AccessoPage), findsOneWidget);
    await foto(tester, 'accesso/04 sbagliata 390x844');
  });

  testWidgets('senza email o password non si prova nemmeno', (tester) async {
    schermo(tester, const Size(390, 844));
    final sessione = fuori();
    await apri(tester, sessione: sessione);
    await tocca(tester, find.text('Entra'));
    expect(find.text("Servono l'email e la password."), findsOneWidget);
    expect(sessione.provati, isEmpty);
  });

  group('A7: «Salva la password»', () {
    final spunta = find.text('Salva la password su questo dispositivo'), salvata = find.text('Quella salvata');
    late DepositoMemoria telefono;
    setUp(() => telefono = DepositoMemoria());

    Future<ProviderContainer> apre(WidgetTester tester, FintaSessione sessione) async {
      schermo(tester, const Size(390, 844));
      await tester.pumpWidget(const SizedBox());
      return apri(tester, sessione: sessione, inoltre: [depositoProvider.overrideWithValue(telefono)]);
    }

    /// Entra con la spunta, e poi esce.
    Future<ProviderContainer> salva(WidgetTester tester) async {
      final c = await apre(tester, fuori());
      await compila(tester);
      await tocca(tester, spunta);
      await tocca(tester, find.text('Entra'));
      expect(find.byType(MesePage), findsOneWidget);
      await c.read(sessioneProvider.notifier).esci();
      await assesta(tester);
      return c;
    }

    testWidgets('con la spunta, la volta dopo basta toccare «Entra»', (tester) async {
      final c = await salva(tester);
      expect(find.text('prova@casa.test'), findsOneWidget);
      expect(salvata, findsOneWidget);
      expect(find.bySemanticsLabel('Mostra la password'), findsNothing, reason: 'si usa, non si legge');
      expect(telefono.voci.values.join(), isNot(contains('inventata')), reason: 'in chiaro non resta scritta');
      await foto(tester, 'accesso/05 salvata 390x844');
      await tocca(tester, find.text('Entra'));
      final sessione = c.read(sessioneProvider.notifier) as FintaSessione;
      expect(sessione.provati, [('prova@casa.test', 'inventata'), ('prova@casa.test', 'inventata')]);
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('senza spunta non resta niente, nemmeno quella di prima', (tester) async {
      await apre(tester, fuori());
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(telefono.voci.keys.where((k) => k.startsWith('password')), isEmpty);
    });

    testWidgets('togliendo la spunta sparisce subito, senza entrare', (tester) async {
      await salva(tester);
      await tocca(tester, spunta);
      expect(salvata, findsNothing);
      expect(telefono.voci.keys.where((k) => k.startsWith('password')), isEmpty);
      await tocca(tester, find.text('Entra'));
      expect(find.text("Servono l'email e la password."), findsOneWidget);
    });

    testWidgets('quella scritta vince su quella salvata, e con un altro account non si usa', (tester) async {
      final c = await salva(tester);
      final sessione = c.read(sessioneProvider.notifier) as FintaSessione;
      await tester.enterText(find.byType(TextField).first, 'altra@casa.test');
      await tester.pump();
      expect(salvata, findsNothing);
      await tocca(tester, find.text('Entra'));
      expect(sessione.provati, hasLength(1), reason: 'la password di un altro non si prova');
      await tester.enterText(find.byType(TextField).last, 'nuova');
      await tocca(tester, find.text('Entra'));
      expect(sessione.provati.last, ('altra@casa.test', 'nuova'));
      expect((await c.read(passwordSalvataProvider).leggi())!, (email: 'altra@casa.test', password: 'nuova'));
    });

    testWidgets('se nel frattempo è cambiata lo dice e la dimentica; se manca la rete no', (tester) async {
      final c = await salva(tester), sessione = c.read(sessioneProvider.notifier) as FintaSessione;
      sessione.rifiuto = const ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde.');
      await tocca(tester, find.text('Entra'));
      expect(find.text('Il Raspberry non risponde.'), findsOneWidget);
      expect(salvata, findsOneWidget);
      sessione.rifiuto = sbagliata;
      await tocca(tester, find.text('Entra'));
      expect(find.text('La password salvata non è più quella giusta: scrivi quella nuova.'), findsOneWidget);
      expect(salvata, findsNothing);
      expect(await c.read(passwordSalvataProvider).leggi(), isNull);
      sessione.rifiuto = null;
      await tester.enterText(find.byType(TextField).last, 'nuova');
      await tocca(tester, find.text('Entra'));
      expect((await c.read(passwordSalvataProvider).leggi())!.password, 'nuova');
    });

    testWidgets('se il telefono non riesce a salvarla si entra lo stesso, e lo dice', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, sessione: fuori(), inoltre: [cassaforteProvider.overrideWithValue(CassaforteRotta())]);
      await compila(tester);
      await tocca(tester, spunta);
      await tester.tap(find.text('Entra'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(MesePage), findsOneWidget);
      expect(find.text('Non sono riuscito a salvare la password su questo dispositivo'), findsOneWidget);
      await assesta(tester);
    });

    testWidgets('la casella ha un nome, e si tocca bene', (tester) async {
      final semantica = tester.ensureSemantics();
      await apre(tester, fuori());
      final casella = find.bySemanticsLabel('Salva la password su questo dispositivo');
      expect(tester.getSemantics(casella), isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true));
      await tocca(tester, spunta);
      expect(tester.getSemantics(casella), isSemantics(hasCheckedState: true, isChecked: true));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantica.dispose();
    });
  });

  testWidgets('la password si può vedere', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, sessione: fuori());
    await compila(tester);
    TextField password() => tester.widget<TextField>(find.byType(TextField).last);
    expect(password().obscureText, isTrue);
    await tocca(tester, find.bySemanticsLabel('Mostra la password'));
    expect(password().obscureText, isFalse);
    await tocca(tester, find.bySemanticsLabel('Nascondi la password'));
    expect(password().obscureText, isTrue);
  });

  testWidgets('il gestore delle password sa che cosa mettere', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, sessione: fuori());
    final campi = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(campi.first.autofillHints, contains(AutofillHints.username));
    expect(campi.last.autofillHints, contains(AutofillHints.password));
    expect(find.ancestor(of: find.byType(TextField).first, matching: find.byType(AutofillGroup)), findsOneWidget);
  });

  group('A2: dopo essere entrati si va dove si stava andando:', () {
    testWidgets("l'elenco di un mese", (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/spese/2026-12', sessione: fuori());
      expect(indirizzoDi(tester), '/accesso?da=%2Fspese%2F2026-12');
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(find.byType(ElencoPage), findsOneWidget);
      expect(find.text('Dicembre'), findsOneWidget);
    });

    testWidgets('una spesa', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/spesa/2027-01/bar', sessione: fuori());
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(find.byType(CorreggiPage), findsOneWidget);
      // aperta da sola: chiudendola si va al mese
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('il mese, se non si andava da nessuna parte', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, sessione: fuori());
      expect(indirizzoDi(tester), '/accesso');
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(indirizzoDi(tester), '/');
    });

    testWidgets("mai fuori dall'app", (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, indirizzo: '/accesso?da=https%3A%2F%2Fesempio.test', sessione: fuori());
      await compila(tester);
      await tocca(tester, find.text('Entra'));
      expect(indirizzoDi(tester), '/');
    });
  });

  testWidgets('A1: finché non si sa chi è entrato non si mostra niente, poi si va dritti al posto giusto', (
    tester,
  ) async {
    schermo(tester, const Size(390, 844));
    final lenta = Future<Sessione?>.delayed(const Duration(milliseconds: 400), () => io);
    await apri(tester, indirizzo: '/spese/2027-01', sessione: FintaSessione(lenta), aspetta: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(AccessoPage), findsNothing);
    expect(find.byType(ElencoPage), findsNothing);
    await assesta(tester);
    expect(find.byType(ElencoPage), findsOneWidget);
  });
}
