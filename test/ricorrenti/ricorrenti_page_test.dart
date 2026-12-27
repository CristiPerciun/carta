import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/ricorrenti/ricorrente.dart';
import 'package:carta/ricorrenti/ricorrenti.dart';
import 'package:carta/ricorrenti/ricorrenti_page.dart';
import 'package:carta/ricorrenti/voce_page.dart';

import 'attrezzi_ricorrenti.dart';

final daGas = DaScrivere(ricorrente: 'gas', nome: 'Gas', data: DateTime(2027, 1, 10), ultima: 12050);
final gas = voce(
  'gas',
  'Gas',
  variabile: true,
  categoria: 'bollette',
  cadenza: const Cadenza(3, Unita.mese),
  inizio: DateTime(2026, 1, 10),
  prossima: DateTime(2027, 4, 10),
);

/// Il pulsante [scritta] si può toccare.
bool acceso(WidgetTester tester, String scritta) =>
    tester.widget<Pulsante>(find.widgetWithText(Pulsante, scritta).first).onTap != null;

/// Il campo dell'importo di [nome].
Finder campo(String nome) => find.descendant(
  of: find.ancestor(of: find.text(nome), matching: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_DaScrivere')),
  matching: find.byType(TextField),
);

Future<void> scrivi(WidgetTester tester, Finder campo, String testo) async {
  await tester.enterText(campo, testo);
  await assesta(tester);
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('V2, V3, V7 e V8 · la pagina dei disegni', (tester, misura) async {
      await apri(tester);
      expect(find.text('Bolletta della luce'), findsOneWidget, reason: 'da scrivere, e non anche in arrivo');
      expect(find.text('scade il 20'), findsOneWidget);
      expect(find.text("L'ultima volta era 71,20"), findsOneWidget);
      expect(find.text('Entro il 1° febbraio, poi si rinnova'), findsOneWidget);
      expect(find.text('16 giorni'), findsOneWidget);
      expect(find.text('Da novembre costa 2 euro in più'), findsOneWidget);
      expect(find.text('Queste si registrano da sole alla scadenza.'), findsOneWidget);
      expect(find.textContaining("1.256,68 all'anno, senza le bollette", findRichText: true), findsOneWidget);
      await foto(tester, 'ricorrenti/01 pagina $misura');
      await tester.drag(find.byType(RicorrentiPage), const Offset(0, -2000));
      await assesta(tester);
      await foto(tester, 'ricorrenti/02 pagina in fondo $misura');
    });

    inOgniMisura('il primo giorno', (tester, misura) async {
      await apri(tester, ricorrenti: FinteRicorrenti.con(const Ricorrenti()));
      expect(find.textContaining('al mese', findRichText: true), findsNothing);
      await foto(tester, 'ricorrenti/03 primo giorno $misura');
      await tocca(tester, find.text('Aggiungi la prima'));
      expect(find.byType(VocePage), findsOneWidget);
    });

    inOgniMisura('V5 · dopo giorni spenti: più scadenze insieme, dati vecchi, nomi lunghi e importi grandi', (
      tester,
      misura,
    ) async {
      const lungo = 'Assicurazione della casa, del garage e di quello che c\'è dentro';
      await apri(
        tester,
        ricorrenti: FinteRicorrenti.con(
          Ricorrenti(
            voci: [
              luce,
              voce(
                'lunga',
                lungo,
                importo: 98765432,
                abbonamento: true,
                preavviso: 60,
                prossima: DateTime(2028, 3, 3),
                disdireEntro: oggi,
                fine: DateTime(2031, 12, 31),
                cadenza: const Cadenza(18, Unita.mese),
              ),
              voce('gas', 'Supercalifragilistichespiralidoso', variabile: true, prossima: DateTime(2027, 4, 10)),
              corso,
            ],
            daScrivere: [
              DaScrivere(ricorrente: 'gas', nome: 'Supercalifragilistichespiralidoso', data: DateTime(2026, 12, 28)),
              DaScrivere(ricorrente: 'luce', nome: lungo, data: DateTime(2027, 1, 17), ultima: 98765432),
            ],
            mese: 8230453,
            anno: 98765432,
          ),
          lette: DateTime(2027, 1, 15, 21, 40),
          vecchia: true,
        ),
      );
      expect(find.text('Il Raspberry non risponde: dati di ieri alle 21:40'), findsOneWidget);
      expect(find.text('scaduta il 28 dicembre'), findsOneWidget);
      expect(find.text('È la prima volta'), findsOneWidget);
      await foto(tester, 'ricorrenti/04 nomi lunghi $misura');
      await tocca(tester, find.text('Quelle finite (1)'));
      await tester.drag(find.byType(RicorrentiPage), const Offset(0, -3000));
      await assesta(tester);
      expect(find.text('Finita il 10 giugno 2026'), findsOneWidget);
      await foto(tester, 'ricorrenti/05 nomi lunghi in fondo $misura');
    });

    inOgniMisura('mentre arrivano e se non arrivano', (tester, misura) async {
      final finte = FinteRicorrenti();
      await apri(tester, ricorrenti: finte);
      expect(find.text('Leggo le ricorrenti…'), findsOneWidget);
      finte.state = const AsyncError(assente, StackTrace.empty);
      await assesta(tester);
      expect(find.text(assente.messaggio), findsOneWidget);
      await foto(tester, 'ricorrenti/06 guasto $misura');
      finte.chiamate.clear();
      await tocca(tester, find.text('Riprova'));
      expect(finte.chiamate, ['aggiorna']);
    });

    inOgniMisura('V4 e V9 · scritto, non riuscito, da saltare', (tester, misura) async {
      final finte = FinteRicorrenti.con(Ricorrenti(voci: [luce, gas], daScrivere: [daGas, daLuce]))..guasto = assente;
      await apri(tester, ricorrenti: finte);
      await scrivi(tester, campo('Gas'), '118,20');
      await tocca(tester, find.text('Salva').first);
      expect(find.text(assente.messaggio), findsOneWidget);
      await foto(tester, 'ricorrenti/07 non riuscito $misura');
      finte.guasto = null;
      await tocca(tester, find.text('Salva').first);
      expect(find.text('Gas registrata'), findsOneWidget);
      await foto(tester, 'ricorrenti/08 registrata $misura');
      await tocca(tester, find.text('Salta questa volta'));
      expect(find.text('Salti questa volta?'), findsOneWidget);
      await foto(tester, 'ricorrenti/09 saltare $misura');
    });
  });

  group('V3 e V4 · gli importi da scrivere:', () {
    testWidgets('si scrive, si salva, e resta la conferma', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      expect(acceso(tester, 'Salva'), isFalse);
      for (final no in ['0', 'tanto', '12,345', '1000000']) {
        await scrivi(tester, campo('Bolletta della luce'), no);
        expect(acceso(tester, 'Salva'), isFalse, reason: no);
      }
      await scrivi(tester, campo('Bolletta della luce'), '73,4');
      expect(acceso(tester, 'Salva'), isTrue);
      await tocca(tester, find.text('Salva'));

      expect(finte.chiamate.last, startsWith('scrivi luce 2027-01-20 7340 '));
      expect(find.text('Bolletta della luce registrata'), findsOneWidget);
      expect(find.text('73,40'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(
        ProviderScope.containerOf(tester.element(find.byType(RicorrentiPage))).read(importiScrittiProvider),
        isEmpty,
      );
    });

    testWidgets('se non riesce resta scritto, e riprovando la spesa è la stessa', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno)..guasto = assente;
      await apri(tester, ricorrenti: finte);
      await scrivi(tester, campo('Bolletta della luce'), '73,40');
      await tocca(tester, find.text('Salva'));
      expect(find.text(assente.messaggio), findsOneWidget);
      expect(find.widgetWithText(TextField, '73,40'), findsOneWidget);
      // correggendo la frase se ne va
      await scrivi(tester, campo('Bolletta della luce'), '73,50');
      expect(find.text(assente.messaggio), findsNothing);
      await tocca(tester, find.text('Salva'));
      final [a, b] = finte.chiamate.where((c) => c.startsWith('scrivi')).toList();
      expect(a.split(' ').last, b.split(' ').last);
    });

    testWidgets('mentre il server risponde non si può salvare due volte', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno)..attesa = const Duration(seconds: 2);
      await apri(tester, ricorrenti: finte);
      await scrivi(tester, campo('Bolletta della luce'), '73,40');
      await tester.tap(find.text('Salva'));
      await tester.pump();
      expect(acceso(tester, 'Salva'), isFalse);
      await tester.tap(find.text('Salva'));
      await tester.tap(find.text('Salta questa volta'));
      await tester.pump(const Duration(seconds: 2));
      await assesta(tester);
      expect(finte.chiamate.where((c) => c.startsWith('scrivi') || c.startsWith('salta')), hasLength(1));
    });

    testWidgets('Invio salva, e se manca l\'importo no', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      await scrivi(tester, campo('Bolletta della luce'), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await assesta(tester);
      expect(finte.chiamate.where((c) => c.startsWith('scrivi')), isEmpty);
      await scrivi(tester, campo('Bolletta della luce'), '73,40');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await assesta(tester);
      expect(finte.chiamate.where((c) => c.startsWith('scrivi')), hasLength(1));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('una passata e la prossima: la prima si scrive, l\'altra è in arrivo', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(
        tester,
        ricorrenti: FinteRicorrenti.con(Ricorrenti(voci: [gas], daScrivere: [daGas])),
      );
      expect(find.text("scaduta il 10"), findsOneWidget);
      expect(find.text("Ogni 3 mesi, l'importo cambia"), findsOneWidget);
      expect(find.text("L'importo te lo chiedo una settimana prima della scadenza."), findsOneWidget);
      expect(
        find.textContaining('al mese', findRichText: true),
        findsNothing,
        reason: 'di quelle che cambiano non si sa',
      );
    });

    testWidgets('A5 · se scade l\'accesso l\'importo scritto si ritrova dopo essere rientrati', (tester) async {
      schermo(tester, const Size(390, 844));
      final sessione = FintaSessione(Future.value(io));
      await apri(tester, sessione: sessione);
      await scrivi(tester, campo('Bolletta della luce'), '73,40');
      sessione.scade();
      await assesta(tester);
      expect(find.byType(AccessoPage), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
      await tester.enterText(find.byType(TextField).last, 'inventata');
      await tocca(tester, find.text('Entra'));
      expect(find.widgetWithText(TextField, '73,40'), findsOneWidget);
      expect(acceso(tester, 'Salva'), isTrue);
    });
  });

  group('V9 · saltare:', () {
    testWidgets('si chiede, e in evidenza c\'è di non farlo', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      await tocca(tester, find.text('Salta questa volta'));
      expect(find.textContaining('la scadenza del 20 gennaio non si registra'), findsOneWidget);
      expect(tester.widget<Pulsante>(find.widgetWithText(Pulsante, 'Lasciala')).primario, isTrue);
      await tocca(tester, find.text('Lasciala'));
      expect(finte.chiamate.where((c) => c.startsWith('salta')), isEmpty);

      await tocca(tester, find.text('Salta questa volta'));
      await tocca(tester, find.text('Saltala'));
      expect(finte.chiamate.last, 'salta luce 2027-01-20');
      expect(find.text('Saltata: Bolletta della luce, il 20 gennaio'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('se non riesce resta da scrivere', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, ricorrenti: FinteRicorrenti.con(disegno)..guasto = assente);
      await tocca(tester, find.text('Salta questa volta'));
      await tocca(tester, find.text('Saltala'));
      expect(find.text(assente.messaggio), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });
  });

  group('V8 · «Se vuoi disdire»:', () {
    for (final (giorni, siVede) in [(31, false), (30, true), (1, true), (0, true), (-1, false)]) {
      testWidgets('a $giorni giorni dall\'ultimo utile ${siVede ? 'si vede' : 'no'}', (tester) async {
        schermo(tester, const Size(390, 844));
        final entro = DateTime(2027, 1, 16 + giorni);
        await apri(
          tester,
          ricorrenti: FinteRicorrenti.con(
            Ricorrenti(
              voci: [
                voce(
                  'a',
                  'Assicurazione',
                  abbonamento: true,
                  preavviso: 30,
                  prossima: DateTime(2027, 2, 15 + giorni),
                  disdireEntro: entro,
                ),
              ],
            ),
          ),
        );
        expect(find.text('Se vuoi disdire'), siVede ? findsOneWidget : findsNothing);
        if (!siVede) return;
        expect(
          find.text(switch (giorni) {
            0 => 'oggi',
            1 => '1 giorno',
            _ => '30 giorni',
          }),
          findsOneWidget,
        );
        if (giorni == 0) expect(find.text('Entro oggi, poi si rinnova'), findsOneWidget);
      });
    }

    testWidgets('toccandola si apre la voce, per chiuderla', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.text('Entro il 1° febbraio, poi si rinnova'));
      expect(indirizzoDi(tester), '/ricorrenti/assicurazione');
    });
  });

  group('arrivando da «Ti aspettano»:', () {
    /// Dalla pagina Mese, come fa la riga di «Ti aspettano».
    Future<void> vai(WidgetTester tester, String indirizzo) async {
      GoRouter.of(tester.element(find.byType(Scaffold).last)).go(indirizzo);
      await assesta(tester);
    }

    Ricorrenti tante(List<DaScrivere> daScrivere) => Ricorrenti(voci: [luce, gas], daScrivere: daScrivere, mese: 1);
    final sette = [
      for (var i = 1; i <= 7; i++) DaScrivere(ricorrente: 'v$i', nome: 'Voce $i', data: DateTime(2027, 1, 10)),
      daLuce,
    ];

    inOgniMisura('il campo giusto è sullo schermo, pronto da scrivere', (tester, misura) async {
      await apri(tester, indirizzo: '/', ricorrenti: FinteRicorrenti.con(tante(sette)));
      await vai(tester, '/ricorrenti?scrivi=luce');
      expect(campo('Bolletta della luce').hitTestable(), findsOneWidget);
      expect(tester.widget<TextField>(campo('Bolletta della luce')).focusNode!.hasFocus, isTrue);
      expect(indirizzoDi(tester), '/ricorrenti', reason: 'vale una volta sola');
      await foto(tester, 'ricorrenti/10 da Ti aspettano $misura');
    });

    testWidgets('anche se le voci arrivano dopo, e se la pagina era stata lasciata in fondo', (tester) async {
      schermo(tester, const Size(390, 640));
      final finte = FinteRicorrenti();
      await apri(tester, indirizzo: '/', ricorrenti: finte);
      finte.attesaLettura = const Duration(seconds: 1);
      GoRouter.of(tester.element(find.byType(Scaffold).last)).go('/ricorrenti?scrivi=luce');
      await tester.pump();
      await tester.pump();
      finte
        ..metti(tante(sette))
        ..attesaLettura = Duration.zero;
      await tester.pump(const Duration(seconds: 2));
      await assesta(tester);
      expect(campo('Bolletta della luce').hitTestable(), findsOneWidget);

      await tester.drag(find.byType(RicorrentiPage), const Offset(0, 2000));
      await assesta(tester);
      expect(campo('Bolletta della luce').hitTestable(), findsNothing);
      await vai(tester, '/');
      await vai(tester, '/ricorrenti?scrivi=luce');
      expect(campo('Bolletta della luce').hitTestable(), findsOneWidget);
    });

    testWidgets('se qualcuno l\'ha già scritto si resta in cima, e non si salta più tardi', (tester) async {
      schermo(tester, const Size(390, 640));
      final finte = FinteRicorrenti.con(tante(sette.take(7).toList()));
      await apri(tester, indirizzo: '/', ricorrenti: finte);
      await vai(tester, '/ricorrenti?scrivi=luce');
      expect(find.text('Ricorrenti').hitTestable(), findsOneWidget);
      finte.metti(tante(sette));
      await assesta(tester);
      expect(find.text('Ricorrenti').hitTestable(), findsOneWidget);
    });
  });

  group('la pagina:', () {
    testWidgets('V2 · dice che cosa si registra da sola', (tester) async {
      schermo(tester, const Size(390, 844));
      Future<void> dice(List<Ricorrente> voci, String frase) async {
        await apri(tester, ricorrenti: FinteRicorrenti.con(Ricorrenti(voci: voci)));
        expect(find.text(frase), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }

      await dice([palestra], 'Questa si registra da sola alla scadenza.');
      await dice([palestra, internet], 'Queste si registrano da sole alla scadenza.');
      await dice([
        palestra,
        gas,
      ], "Si registrano da sole alla scadenza. Se l'importo cambia te lo chiedo una settimana prima.");
    });

    testWidgets('senza voci che cambiano il costo è di tutte', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, ricorrenti: FinteRicorrenti.con(Ricorrenti(voci: [palestra], mese: 4500, anno: 54000)));
      expect(find.textContaining('bollette', findRichText: true), findsNothing);
      expect(find.textContaining("540,00 all'anno", findRichText: true), findsOneWidget);
    });

    testWidgets('una data lontana dice l\'anno, e una fine si vede', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(
        tester,
        ricorrenti: FinteRicorrenti.con(
          Ricorrenti(
            voci: [
              voce('a', 'Rate del divano', prossima: DateTime(2027, 2, 5), fine: DateTime(2027, 6, 5)),
              voce('b', 'Bombola', cadenza: const Cadenza(2, Unita.anno), prossima: DateTime(2028, 3, 3)),
            ],
          ),
        ),
      );
      expect(find.text('Ogni mese, fino al 5 giugno'), findsOneWidget);
      expect(find.text('3 mar\n2028'), findsOneWidget);
    });

    testWidgets('le finite non danno fastidio, ma ci si arriva', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, ricorrenti: FinteRicorrenti.con(Ricorrenti(voci: [palestra, corso])));
      expect(find.text('Corso di ceramica'), findsNothing);
      await tocca(tester, find.text('Quelle finite (1)'));
      await tocca(tester, find.text('Corso di ceramica'));
      expect(indirizzoDi(tester), '/ricorrenti/corso');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Nascondi quelle finite'));
      expect(find.text('Corso di ceramica'), findsNothing);
    });

    testWidgets('tornando sulla pagina rilegge, e le conferme di prima non ci sono più', (tester) async {
      schermo(tester, const Size(390, 844));
      final finte = FinteRicorrenti.con(disegno);
      await apri(tester, ricorrenti: finte);
      expect(finte.chiamate, ['aggiorna']);
      await scrivi(tester, campo('Bolletta della luce'), '73,40');
      await tocca(tester, find.text('Salva'));
      await tocca(tester, find.bySemanticsLabel('Mese'));
      finte.chiamate.clear();
      await tocca(tester, find.bySemanticsLabel('Ricorrenti').last);
      expect(finte.chiamate, ['aggiorna']);
      expect(find.text('Bolletta della luce registrata'), findsNothing);
      // tirando giù, anche
      await tester.fling(find.text('In arrivo'), const Offset(0, 500), 1000);
      await assesta(tester);
      expect(finte.chiamate, ['aggiorna', 'aggiorna']);
    });

    testWidgets('dal più si aggiunge, da una riga si cambia', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.bySemanticsLabel('Nuova voce ricorrente'));
      expect(indirizzoDi(tester), '/ricorrenti/nuova');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(indirizzoDi(tester), '/ricorrenti');
      await tocca(tester, find.text('Palestra'));
      expect(indirizzoDi(tester), '/ricorrenti/palestra');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Bolletta della luce'));
      expect(indirizzoDi(tester), '/ricorrenti/luce');
    });

    testWidgets('chi ha chiesto meno movimento fa tutto lo stesso, senza vederne', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      schermo(tester, const Size(390, 640));
      final sei = [
        for (var i = 1; i <= 6; i++) DaScrivere(ricorrente: 'v$i', nome: 'Voce $i', data: DateTime(2027, 1, 10)),
      ];
      await apri(
        tester,
        indirizzo: '/ricorrenti?scrivi=luce',
        ricorrenti: FinteRicorrenti.con(Ricorrenti(voci: [luce], daScrivere: [...sei, daLuce])),
      );
      expect(campo('Bolletta della luce').hitTestable(), findsOneWidget);
      await scrivi(tester, campo('Bolletta della luce'), '73,40');
      await tester.tap(find.text('Salva').hitTestable().last);
      await tester.pump();
      await tester.pump();
      expect(find.text('Bolletta della luce registrata'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
      final semantica = tester.ensureSemantics();
      schermo(tester, const Size(390, 844));
      for (final (indirizzo, dati) in [
        ('/ricorrenti', disegno),
        ('/ricorrenti', const Ricorrenti()),
        ('/ricorrenti/palestra', disegno),
        ('/ricorrenti/nuova', disegno),
      ]) {
        await apri(tester, indirizzo: indirizzo, ricorrenti: FinteRicorrenti.con(dati));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline), reason: indirizzo);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: indirizzo);
        await tester.pumpWidget(const SizedBox());
      }
      semantica.dispose();
    });
  });
}
