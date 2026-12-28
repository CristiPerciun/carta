// L'interruttore degli avvisi nel Profilo, in tutti i suoi stati; e che cosa succede nell'app quando se ne tocca uno.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/avvisi/avvisi.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/ricorrenti/ricorrenti.dart';
import 'package:carta/ricorrenti/ricorrenti_page.dart';
import 'package:carta/spese/bozza.dart';
import 'package:carta/spese/nuova_page.dart';

import '../ricorrenti/attrezzi_ricorrenti.dart' show FinteRicorrenti, disegno;
import '../schermate/attrezzi.dart';

class FintiAvvisi extends AvvisiNotifier {
  FintiAvvisi(this.iniziale);

  final Avvisi iniziale;
  final chiamate = <String>[];

  /// Come va a finire l'avviso di prova: vero, falso, o un errore.
  Object esito = true;

  @override
  Avvisi build() => iniziale;

  @override
  Future<void> accendi() async {
    chiamate.add('accendi');
    state = const Avvisi(StatoAvvisi.chiede);
  }

  @override
  Future<void> spegni() async {
    chiamate.add('spegni');
    state = const Avvisi(StatoAvvisi.spenti);
  }

  @override
  Future<bool> prova() async {
    chiamate.add('prova');
    if (esito is! bool) throw esito;
    return esito as bool;
  }

  void diventa(StatoAvvisi stato, [String? errore]) => state = Avvisi(stato, errore: errore);
}

Future<FintiAvvisi> profilo(WidgetTester tester, StatoAvvisi stato, {String? errore}) async {
  final avvisi = FintiAvvisi(Avvisi(stato, errore: errore));
  await apri(tester, inoltre: [avvisiProvider.overrideWith(() => avvisi)]);
  await tocca(tester, find.bySemanticsLabel('Profilo'));
  return avvisi;
}

bool acceso(WidgetTester tester) => tester.widget<Interruttore>(find.byType(Interruttore)).acceso;

void main() {
  for (final (i, (stato, frase)) in const [
    (StatoAvvisi.spenti, 'Scontrini letti, importi da scrivere'),
    (StatoAvvisi.chiede, 'Rispondi alla domanda del telefono.'),
    (StatoAvvisi.accende, 'Li accendo…'),
    (StatoAvvisi.accesi, 'Scontrini letti, importi da scrivere'),
    (StatoAvvisi.negati, 'Sono bloccati.'),
    (StatoAvvisi.soloDallaHome, "Su iPhone arrivano solo all'app aggiunta alla schermata Home"),
    (StatoAvvisi.impossibili, 'Questo browser non li sa mostrare.'),
  ].indexed) {
    inOgniMisura('N1 · ci sta tutto, ${stato.name}', (tester, misura) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await profilo(tester, stato);
      expect(find.textContaining(frase), findsOneWidget);
      final siCambia = i < 4;
      expect(find.byType(Interruttore), siCambia ? findsOneWidget : findsNothing);
      if (siCambia) expect(acceso(tester), stato != StatoAvvisi.spenti);
      expect(find.text('Mandami un avviso di prova'), stato == StatoAvvisi.accesi ? findsOneWidget : findsNothing);
      await foto(tester, 'avvisi/0${i + 1} ${stato.name} $misura');
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('N1 · si accendono e si spengono toccando la riga', (tester) async {
    schermo(tester, const Size(390, 844));
    final avvisi = await profilo(tester, StatoAvvisi.spenti);
    // subito, nello stesso tocco: se no iPhone non chiede il permesso
    await tester.tap(find.text('Avvisi'));
    expect(avvisi.chiamate, ['accendi']);
    await assesta(tester);
    // mentre il telefono chiede non si può toccare di nuovo
    await tocca(tester, find.text('Avvisi'));
    expect(avvisi.chiamate, ['accendi']);
    avvisi.diventa(StatoAvvisi.accesi);
    await assesta(tester);
    await tocca(tester, find.byType(Interruttore));
    expect(avvisi.chiamate, ['accendi', 'spegni']);
    expect(acceso(tester), isFalse);
  });

  testWidgets('N1 · se non riesce dice perché', (tester) async {
    schermo(tester, const Size(390, 844));
    await profilo(tester, StatoAvvisi.spenti, errore: 'Il servizio che consegna gli avvisi non risponde.');
    expect(find.text('Il servizio che consegna gli avvisi non risponde.'), findsOneWidget);
  });

  testWidgets('N1 · se è negato dice dove riaccenderlo, su iPhone, su Android e sul computer', (tester) async {
    schermo(tester, const Size(390, 844));
    for (final (dove, frase) in const [
      (TargetPlatform.iOS, "apri le Impostazioni dell'iPhone, poi Notifiche, poi Carta"),
      (TargetPlatform.android, 'apri le Impostazioni del telefono, poi App'),
      (TargetPlatform.windows, "tocca l'icona accanto all'indirizzo del sito"),
      (TargetPlatform.macOS, "tocca l'icona accanto all'indirizzo del sito"),
    ]) {
      debugDefaultTargetPlatformOverride = dove;
      await profilo(tester, StatoAvvisi.negati);
      expect(find.textContaining(frase), findsOneWidget, reason: dove.name);
      await tester.pumpWidget(const SizedBox());
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('l\'avviso di prova dice com\'è andato', (tester) async {
    schermo(tester, const Size(390, 844));
    final avvisi = await profilo(tester, StatoAvvisi.accesi);
    for (final (esito, frase) in [
      (true, 'Mandato: compare tra qualche secondo.'),
      (false, 'Non è partito. Spegni gli avvisi, riaccendili e riprova.'),
      (const ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde.'), 'Il Raspberry non risponde.'),
    ]) {
      avvisi.esito = esito;
      await tocca(tester, find.text('Mandami un avviso di prova'));
      expect(find.text(frase), findsOneWidget);
    }
    expect(avvisi.chiamate, ['prova', 'prova', 'prova']);
  });

  testWidgets('si tocca bene, e chi ascolta sa se sono accesi', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, const Size(390, 844));
    await profilo(tester, StatoAvvisi.accesi);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(
      tester.getSemantics(find.text('Avvisi')),
      matchesSemantics(
        label: 'Avvisi\nScontrini letti, importi da scrivere, e quello che sta per scadere: resi, disdette e garanzie.',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasToggledState: true,
        isToggled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantica.dispose();
  });

  group('N6 · toccato un avviso, la pagina cambia indirizzo da sola (web/index.html):', () {
    // Per l'app è come se qualcuno avesse scritto l'indirizzo nella barra del browser
    final ricorrenti = ricorrentiProvider.overrideWith(() => FinteRicorrenti.con(disegno));

    testWidgets('l\'app va alla pagina giusta', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, inoltre: [ricorrenti]);
      await indietroDelBrowser(tester, '/ricorrenti');
      expect(find.byType(RicorrentiPage), findsOneWidget);
      expect(indirizzoDi(tester), '/ricorrenti');
      await indietroDelBrowser(tester, '/');
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('con una spesa scritta a metà prima si chiede, e scegliendo di continuare non si perde', (
      tester,
    ) async {
      schermo(tester, const Size(390, 844));
      final app = await apri(tester, inoltre: [ricorrenti]);
      await tocca(tester, find.text('Scrivi'));
      await tester.enterText(find.byType(TextField), 'bar 3,20');
      await assesta(tester);
      await indietroDelBrowser(tester, '/ricorrenti');
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      await tocca(tester, find.text('Continua a scrivere'));
      expect(find.byType(NuovaPage), findsOneWidget);
      expect(find.text('bar 3,20'), findsOneWidget);
      expect(indirizzoDi(tester), '/nuova');
      expect(app.read(bozzaProvider).piena, isTrue);

      await indietroDelBrowser(tester, '/ricorrenti');
      await tocca(tester, find.text('Butta via'));
      expect(find.byType(RicorrentiPage), findsOneWidget);
    });

    testWidgets('se nessuno è entrato si va all\'accesso, e poi lì', (tester) async {
      schermo(tester, const Size(390, 844));
      final sessione = FintaSessione(Future.value());
      await apri(tester, sessione: sessione, inoltre: [ricorrenti]);
      await indietroDelBrowser(tester, '/ricorrenti');
      await tester.enterText(find.byType(TextField).first, 'prova@casa.test');
      await tester.enterText(find.byType(TextField).last, 'inventata');
      await tocca(tester, find.text('Entra'));
      expect(find.byType(RicorrentiPage), findsOneWidget);
    });
  });
}
