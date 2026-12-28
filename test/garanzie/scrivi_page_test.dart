// Una garanzia nuova, da uno scontrino, da una spesa o scritta da zero; e una da correggere.
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/file.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/garanzie/garanzia_page.dart';
import 'package:carta/garanzie/garanzie_page.dart';
import 'package:carta/garanzie/scrivi_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scontrini/server_scontrini.dart' show Json, articolo;
import 'server_garanzie.dart';

const telefono = Size(390, 844), dalloScontrino = '/garanzie/nuova?scontrino=cucina';

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);
bool acceso(WidgetTester tester, String scritta) => tester.widget<Pulsante>(pulsante(scritta)).onTap != null;

/// Il campo con quel nome.
Finder campo(String nome) => find.descendant(
  of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == nome),
  matching: find.byType(TextField),
);

String scritto(WidgetTester tester, String nome) => tester.widget<TextField>(campo(nome)).controller!.text;

Future<void> scriviIn(WidgetTester tester, String nome, String testo) async {
  await tester.ensureVisible(campo(nome));
  await tester.enterText(campo(nome), testo);
  await assesta(tester);
}

/// Un acquisto da Euronics del 28 novembre, con tre articoli.
ServerGaranzie conScontrino() {
  final s = senzaGaranzie();
  s.compra('cucina', 'Euronics', '2026-11-28', [
    ('Cavo HDMI 2 m', 1490),
    ('Lavastoviglie LV-600', 54900),
    ('Tostapane', 3990),
  ]);
  return s;
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('G2 e G4: dallo scontrino', (tester, misura) async {
      await AppVera(conScontrino().server).apri(tester, dalloScontrino);
      expect(find.text('Dallo scontrino di Euronics'), findsOneWidget);
      expect(find.text('28 novembre, €\u00A0603,80'), findsOneWidget);
      expect(scritto(tester, "Che cos'è"), 'Lavastoviglie LV-600', reason: "l'articolo più caro");
      expect(find.text('Fino al 28 novembre 2028. Sono i due anni di legge.', findRichText: true), findsOneWidget);
      await foto(tester, 'garanzie/20 nuova $misura');
      await tester.drag(find.byType(ScriviGaranziaPage), const Offset(0, -4000));
      await assesta(tester);
      expect(find.text("Un PDF, una foto o l'indirizzo di una pagina"), findsOneWidget);
      await foto(tester, 'garanzie/21 nuova in fondo $misura');
    });

    inOgniMisura('G3: scritta da zero', (tester, misura) async {
      await AppVera(senzaGaranzie().server).apri(tester, '/garanzie/nuova');
      expect(find.text("Scrivi che cos'è"), findsOneWidget);
      expect(acceso(tester, 'Salva'), isFalse);
      expect(find.text('16 gennaio 2027'), findsOneWidget);
      await foto(tester, 'garanzie/22 da zero $misura');
    });

    inOgniMisura('G5: il foglio del libretto, e quello che si è scelto', (tester, misura) async {
      final app = AppVera(conScontrino().server, scelta: () async => unFile('libretto della lavastoviglie LV-600.pdf'));
      await app.apri(tester, dalloScontrino);
      await tocca(tester, find.text('Libretto'));
      expect(find.text("L'indirizzo di una pagina"), findsOneWidget);
      await foto(tester, 'garanzie/23 libretto $misura');
      await tocca(tester, find.text('Un PDF o una foto'));
      expect(find.text('libretto della lavastoviglie LV-600.pdf'), findsOneWidget);
      await foto(tester, 'garanzie/24 libretto scelto $misura');
    });

    inOgniMisura('da correggere', (tester, misura) async {
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/lavastoviglie/modifica');
      expect(find.text('Modifica la garanzia'), findsOneWidget);
      expect(scritto(tester, 'Negozio'), 'Euronics');
      expect(acceso(tester, 'Salva le modifiche'), isFalse);
      expect(find.text('Libretto'), findsNothing, reason: 'i documenti stanno nella sua pagina');
      await foto(tester, 'garanzie/25 da correggere $misura');
    });
  });

  group('G2: dallo scontrino', () {
    testWidgets('si salva con il negozio, il giorno e la spesa, e si apre la sua pagina', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino();
      await AppVera(s.server).apri(tester, dalloScontrino);
      await scriviIn(tester, "Che cos'è", 'Lavastoviglie');
      await tocca(tester, find.text('28 novembre 2026'));
      await tocca(tester, find.byIcon(Icons.chevron_right));
      await tocca(tester, find.text('4').last);
      await tocca(tester, find.text('Fatto'));
      expect(find.text('Fino al 4 dicembre 2028. Sono i due anni di legge.', findRichText: true), findsOneWidget);
      await tocca(tester, pulsante('Salva'));
      final corpo = s.ultima!;
      expect(
        [
          for (final c in ['nome', 'negozio', 'comprata', 'consegnata', 'mesi', 'fine', 'spesa']) corpo[c],
        ],
        ['Lavastoviglie', 'Euronics', '2026-11-28', '2026-12-04', 24, null, 'spesa-cucina'],
      );
      expect(indirizzoDi(tester), startsWith('/garanzie/'));
      expect(find.byType(GaranziaPage), findsOneWidget);
      expect(find.text('Salvata: Lavastoviglie, fino al 4 dicembre 2028'), findsOneWidget);
      expect(pulsante('Mostra scontrino'), findsOneWidget);
    });

    testWidgets('un altro articolo', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino();
      await AppVera(s.server).apri(tester, dalloScontrino);
      await tocca(tester, find.text('Un altro articolo'));
      expect(find.text('Che cosa tieni?'), findsOneWidget);
      await tocca(tester, find.text('Tostapane'));
      expect(scritto(tester, "Che cos'è"), 'Tostapane');
      await tocca(tester, pulsante('Salva'));
      expect((s.ultima!['nome'], s.ultima!['spesa']), ('Tostapane', 'spesa-cucina'));
    });

    testWidgets('la seconda volta si propone un altro articolo; quelli resi mai', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino()..metti('gia', 'Lavastoviglie LV-600', '2026-11-28', altro: {'spesa': 'spesa-cucina'});
      final articoli = (s.scontrini.scontrini['cucina']!['articoli'] as List<dynamic>).cast<Json>();
      articoli.add({...articolo(4, 'Aspirapolvere', 19900, resi: 1000), 'spesa': 'spesa-cucina'});
      final app = AppVera(s.server);
      // Dalla pagina della spesa: le garanzie già tenute sono arrivate
      await app.apri(tester, '/scontrino/cucina/spesa');
      await tocca(tester, find.text('Aggiungi'));
      expect(scritto(tester, "Che cos'è"), 'Tostapane');
      await tocca(tester, find.text('Un altro articolo'));
      expect(find.text('Aspirapolvere'), findsNothing);
    });

    testWidgets('di uno scontrino diviso, la spesa è quella dell\'articolo', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino(), sc = s.scontrini.scontrini['cucina']!;
      final prima = (sc['spese'] as List<dynamic>).first as Json;
      final altra = {...prima, 'id': 'nel-garage', 'importo': 3990};
      s.server.spese['nel-garage'] = altra;
      sc['spese'] = [prima, altra];
      ((sc['articoli'] as List<dynamic>)[2] as Json)['spesa'] = 'nel-garage';
      await AppVera(s.server).apri(tester, dalloScontrino);
      await tocca(tester, find.text('Un altro articolo'));
      await tocca(tester, find.text('Tostapane'));
      await tocca(tester, pulsante('Salva'));
      expect(s.ultima!['spesa'], 'nel-garage');
    });

    testWidgets('senza articoli il nome si scrive', (tester) async {
      schermo(tester, telefono);
      final s = senzaGaranzie()..compra('cucina', 'Euronics', '2026-11-28', []);
      await AppVera(s.server).apri(tester, dalloScontrino);
      expect(scritto(tester, "Che cos'è"), '');
      expect(find.text('Un altro articolo'), findsNothing);
      expect(scritto(tester, 'Negozio'), 'Euronics');
    });

    testWidgets('se non arriva si riprova, e se non c\'è la si scrive a mano', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino();
      s.server.guasto = Guasto.spento;
      await AppVera(s.server).apri(tester, dalloScontrino);
      expect(find.text('La spesa non arriva'), findsOneWidget);
      s.server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(scritto(tester, "Che cos'è"), 'Lavastoviglie LV-600');
    });
  });

  group('G2: da una spesa scritta a mano', () {
    ServerGaranzie conSpesa() => senzaGaranzie()
      ..server.mettiSpesa(
        spesa('tv', 39900, data: DateTime(2027, 1, 9), descrizione: 'MediaWorld', categoria: 'altro'),
      );

    testWidgets('il negozio è il suo nome, che cosa si è comprato si scrive', (tester) async {
      schermo(tester, telefono);
      final s = conSpesa();
      await AppVera(s.server).apri(tester, '/garanzie/nuova?spesa=tv&mese=2027-01');
      expect(find.text('Dalla spesa «MediaWorld»'), findsOneWidget);
      expect(find.text('9 gennaio, €\u00A0399,00'), findsOneWidget);
      expect(scritto(tester, 'Negozio'), 'MediaWorld');
      expect(acceso(tester, 'Salva'), isFalse);
      await scriviIn(tester, "Che cos'è", 'Televisore');
      await tocca(tester, pulsante('Salva'));
      expect((s.ultima!['consegnata'], s.ultima!['spesa']), ('2027-01-09', 'tv'));
      // Dalla garanzia si torna alla spesa
      await tester.drag(find.byType(GaranziaPage), const Offset(0, -4000));
      await assesta(tester);
      await tocca(tester, find.text('MediaWorld, 9 gennaio, €\u00A0399,00'));
      expect(indirizzoDi(tester), '/spesa/2027-01/tv');
    });

    testWidgets('dalla pagina della spesa: prima «Tieni la garanzia», poi lei', (tester) async {
      schermo(tester, telefono);
      final s = conSpesa();
      await AppVera(s.server).apri(tester, '/spesa/2027-01/tv');
      await tocca(tester, find.text('Tieni la garanzia'));
      await scriviIn(tester, "Che cos'è", 'Televisore');
      await tocca(tester, pulsante('Salva'));
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(indirizzoDi(tester), '/spesa/2027-01/tv');
      expect(find.text('In garanzia fino al 9 gennaio 2029'), findsOneWidget);
      expect(find.text('Tieni la garanzia'), findsNothing);
      await foto(tester, 'garanzie/26 dalla spesa');
      await tocca(tester, find.text('Televisore'));
      expect(find.byType(GaranziaPage), findsOneWidget);
    });

    testWidgets('E11: di quello che si consuma non se ne parla', (tester) async {
      schermo(tester, telefono);
      final s = senzaGaranzie()..server.mettiSpesa(spesa('conad', 4250, data: DateTime(2027, 1, 9)));
      await AppVera(s.server).apri(tester, '/spesa/2027-01/conad');
      expect(find.text('Segna un rimborso'), findsOneWidget);
      expect(find.text('Tieni la garanzia'), findsNothing);
    });

    testWidgets('una spesa che non c\'è più: la garanzia si scrive a mano', (tester) async {
      schermo(tester, telefono);
      await AppVera(senzaGaranzie().server).apri(tester, '/garanzie/nuova?spesa=mai-vista&mese=2027-01');
      expect(find.text("Questa spesa non c'è più"), findsOneWidget);
      await tocca(tester, find.text('Scrivila a mano'));
      expect(campo("Che cos'è"), findsOneWidget);
    });
  });

  group('G3 e G4: da zero, e quanto dura', () {
    testWidgets('le durate solite, e un\'altra data', (tester) async {
      schermo(tester, telefono);
      final s = senzaGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/nuova');
      await scriviIn(tester, "Che cos'è", ' Forno ');
      for (final (anni, frase) in const [
        ('5 anni', 'Fino al 16 gennaio 2032. I primi due anni sono di legge, gli altri della marca.'),
        ('10 anni', 'Fino al 16 gennaio 2037. I primi due anni sono di legge, gli altri della marca.'),
        ('2 anni', 'Fino al 16 gennaio 2029. Sono i due anni di legge.'),
      ]) {
        await tocca(tester, find.text(anni));
        expect(find.text(frase, findRichText: true), findsOneWidget);
      }
      await tocca(tester, find.text("Un'altra data"));
      await tocca(tester, find.text('20').last);
      await tocca(tester, find.text('Fatto'));
      expect(
        find.text(
          'Fino al 20 gennaio 2029. I primi due anni sono di legge, gli altri della marca.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      await tocca(tester, pulsante('Salva'));
      expect(
        (s.ultima!['nome'], s.ultima!['mesi'], s.ultima!['fine'], s.ultima!['comprata'], s.ultima!['spesa']),
        ('Forno', null, '2029-01-20', null, null),
      );
    });

    testWidgets('dall\'elenco: «+», si salva, e «indietro» torna all\'elenco', (tester) async {
      schermo(tester, telefono);
      await AppVera(senzaGaranzie().server).apri(tester, '/garanzie');
      await tocca(tester, find.bySemanticsLabel('Nuova garanzia'));
      await scriviIn(tester, "Che cos'è", 'Frullatore');
      await tocca(tester, pulsante('Salva'));
      expect(find.byType(GaranziaPage), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.byType(GaranziePage), findsOneWidget);
      expect(find.text('Frullatore'), findsOneWidget);
    });

    testWidgets('sul computer Invio salva, Esc chiede', (tester) async {
      sulComputer();
      schermo(tester, const Size(1280, 800));
      final s = senzaGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/nuova');
      await scriviIn(tester, "Che cos'è", 'Frullatore');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await assesta(tester);
      expect(find.text('Butti via quello che hai scritto?'), findsOneWidget);
      await tocca(tester, find.text('Continua a scrivere'));
      await tester.showKeyboard(campo("Che cos'è"));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await assesta(tester);
      expect(s.ultima!['nome'], 'Frullatore');
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('G5: con i documenti', () {
    testWidgets('partono dopo la garanzia, uno alla volta', (tester) async {
      schermo(tester, telefono);
      final file = [unFile('libretto.pdf'), unFile('etichetta.jpg')];
      final s = conScontrino(), app = AppVera(s.server, scelta: () async => file.removeAt(0));
      await app.apri(tester, dalloScontrino);
      await tocca(tester, find.text('Libretto'));
      await tocca(tester, find.text('Un PDF o una foto'));
      expect(app.massimo, pesoLibretto);
      await tocca(tester, find.text('Etichetta'));
      expect(app.massimo, pesoMassimo);
      await scriviIn(tester, 'Modello', 'LV-600');
      await tocca(tester, pulsante('Salva'));
      expect(
        [for (final f in s.file.values) (f['genere'], f['nome'])],
        [('libretto', 'libretto.pdf'), ('etichetta', 'etichetta.jpg')],
      );
      expect(s.ultima!['modello'], 'LV-600');
      final scritture = [
        for (final r in s.server.richieste)
          if (r.startsWith('PUT')) r.split('/')[1],
      ];
      expect(scritture, ['garanzie', 'file', 'file']);
      expect(find.byType(GaranziaPage), findsOneWidget);
    });

    testWidgets('l\'indirizzo del libretto parte con la garanzia, e ci si può ripensare', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino();
      await AppVera(s.server).apri(tester, dalloScontrino);
      Future<void> indirizzo(String testo) async {
        await tocca(tester, find.text('Libretto'));
        await tocca(tester, find.text("L'indirizzo di una pagina"));
        await tester.enterText(find.byType(TextField).last, testo);
        await tocca(tester, find.text('Fatto'));
      }

      await indirizzo('www.esempio.it/lv600');
      expect(find.text('www.esempio.it/lv600'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Togli: Libretto'));
      expect(find.text("Un PDF, una foto o l'indirizzo di una pagina"), findsOneWidget);
      await indirizzo('https://www.esempio.it/lv600');
      await tocca(tester, pulsante('Salva'));
      expect(s.ultima!['libretto'], 'https://www.esempio.it/lv600');
    });

    testWidgets('se un documento non parte la garanzia è salva, e si riprova solo lui', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino()..rotti.add('libretto');
      await AppVera(s.server, scelta: () async => unFile('libretto.pdf')).apri(tester, dalloScontrino);
      await tocca(tester, find.text('Libretto'));
      await tocca(tester, find.text('Un PDF o una foto'));
      await tocca(tester, pulsante('Salva'));
      expect(s.garanzie, hasLength(1));
      expect(
        find.text('La garanzia è salvata, ma il libretto no. Il Raspberry ha un problema. Riprova tra poco.'),
        findsOneWidget,
      );
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.text('La garanzia è salvata, ma un documento non è partito.'), findsOneWidget);
      await foto(tester, 'garanzie/27 un documento non parte');
      await tocca(tester, find.text('Continua a scrivere'));
      s.rotti.clear();
      s.server.richieste.clear();
      await tocca(tester, pulsante('Riprova'));
      expect(s.server.richieste.where((r) => r.startsWith('PUT')), hasLength(1), reason: 'la garanzia non si rimanda');
      expect(s.file, hasLength(1));
      expect(find.byType(GaranziaPage), findsOneWidget);
    });

    testWidgets('uno rifiutato non si rimanda: si va avanti senza', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino()..rifiuta['etichetta'] = 'Questa foto è rovinata o incompleta';
      await AppVera(s.server, scelta: () async => unFile('x.jpg')).apri(tester, dalloScontrino);
      await tocca(tester, find.text('Etichetta'));
      await tocca(tester, pulsante('Salva'));
      expect(
        find.text("La garanzia è salvata, ma l'etichetta no. Questa foto è rovinata o incompleta"),
        findsOneWidget,
      );
      await tocca(tester, pulsante('Vai alla garanzia'));
      expect(find.byType(GaranziaPage), findsOneWidget);
    });

    testWidgets('un file che non va lo si dice subito', (tester) async {
      schermo(tester, telefono);
      const troppo = ErroreFile('Questo PDF pesa 31 MB, e se ne possono mandare al massimo 25.');
      await AppVera(conScontrino().server, scelta: () async => throw troppo).apri(tester, dalloScontrino);
      await tocca(tester, find.text('Libretto'));
      await tocca(tester, find.text('Un PDF o una foto'));
      expect(find.text(troppo.messaggio), findsOneWidget);
    });
  });

  group('correggerla', () {
    testWidgets('si salvano le modifiche, e si torna alla sua pagina', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/televisore');
      await tocca(tester, find.bySemanticsLabel('Modifica'));
      await scriviIn(tester, 'Assistenza', '02 1234567');
      await scriviIn(tester, 'Nota', 'Nel salotto');
      await tocca(tester, find.text('5 anni'));
      await tocca(tester, pulsante('Salva le modifiche'));
      expect(indirizzoDi(tester), '/garanzie/televisore');
      final g = s.garanzie['televisore']!;
      expect((g['assistenza'], g['nota'], g['mesi'], g['nome']), ('02 1234567', 'Nel salotto', 60, 'Televisore'));
      expect(find.text('Cambiata: Televisore, fino al 28 novembre 2030'), findsOneWidget);
      expect(find.text('02 1234567'), findsOneWidget);
    });

    testWidgets('date che non tornano: lo si dice, e non si salva', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      s.garanzie['lavastoviglie']!.addAll({'mesi': null, 'fine': '2027-01-10', 'riparata': '2027-01-05'});
      await AppVera(s.server).apri(tester, '/garanzie/lavastoviglie/modifica');
      Future<void> consegna(String da, String giorno) async {
        await tocca(tester, find.text(da));
        await tocca(tester, find.text(giorno).last);
        await tocca(tester, find.text('Fatto'));
      }

      await consegna('4 dicembre 2026', '20');
      expect(find.text('La garanzia finisce prima della consegna'), findsNothing);
      await tocca(tester, find.text('20 dicembre 2026'));
      await tocca(tester, find.byIcon(Icons.chevron_right));
      await tocca(tester, find.text('8').last);
      await tocca(tester, find.text('Fatto'));
      expect(find.text('La riparazione è prima della consegna'), findsOneWidget);
      expect(acceso(tester, 'Salva le modifiche'), isFalse);
      await consegna('8 gennaio 2027', '15');
      expect(find.text('La garanzia finisce prima della consegna'), findsOneWidget);
      expect(acceso(tester, 'Salva le modifiche'), isFalse);
    });

    testWidgets('di una riparata si contano anche i 12 mesi in più', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      s.garanzie['lavastoviglie']!['riparata'] = '2027-01-10';
      await AppVera(s.server).apri(tester, '/garanzie/lavastoviglie/modifica');
      expect(
        find.text('Fino al 4 dicembre 2029. Ci sono anche i 12 mesi della riparazione.', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('uscire', () {
    testWidgets('senza aver scritto niente si esce e basta; se no si chiede', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/televisore');
      await tocca(tester, find.bySemanticsLabel('Modifica'));
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(indirizzoDi(tester), '/garanzie/televisore');
      await tocca(tester, find.bySemanticsLabel('Modifica'));
      await scriviIn(tester, "Che cos'è", 'TV');
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.text('Lasci perdere le modifiche?'), findsOneWidget);
      expect(find.text("La garanzia resta com'era."), findsOneWidget);
      await tocca(tester, find.text('Lascia perdere'));
      expect(indirizzoDi(tester), '/garanzie/televisore');
      expect(s.garanzie['televisore']!['nome'], 'Televisore');
      await tocca(tester, find.bySemanticsLabel('Modifica'));
      expect(scritto(tester, "Che cos'è"), 'Televisore', reason: 'quello buttato via non torna');
    });

    testWidgets('se scade l\'accesso, dopo essere rientrati si ritrova quello che era scritto', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino();
      await AppVera(s.server).apri(tester, dalloScontrino);
      await scriviIn(tester, "Che cos'è", 'Lavastoviglie');
      s.server.token.clear();
      await tocca(tester, pulsante('Salva'));
      expect(find.byType(AccessoPage), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, email);
      await tester.enterText(find.byType(TextField).last, 'giusta');
      await tocca(tester, find.text('Entra'));
      expect(scritto(tester, "Che cos'è"), 'Lavastoviglie');
      await tocca(tester, pulsante('Salva'));
      expect(s.garanzie, hasLength(1));
    });

    testWidgets('se il server non risponde resta tutto scritto', (tester) async {
      schermo(tester, telefono);
      final s = conScontrino();
      await AppVera(s.server).apri(tester, dalloScontrino);
      s.server.guastoScritture = Guasto.risposta;
      await tocca(tester, pulsante('Salva'));
      expect(find.text('Il Raspberry non risponde: manca la rete, oppure è fermo.'), findsOneWidget);
      s.server.guastoScritture = null;
      await tocca(tester, pulsante('Salva'));
      expect(s.garanzie, hasLength(1), reason: 'era arrivata: riprovando è sempre lei');
    });
  });
}
