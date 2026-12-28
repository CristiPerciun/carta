// «Garanzie»: l'elenco, dalla prima che finisce, e la pagina di una.
import 'package:carta/comune/parti.dart';
import 'package:carta/garanzie/garanzia_page.dart';
import 'package:carta/garanzie/garanzie_page.dart';
import 'package:carta/garanzie/scrivi_page.dart';
import 'package:carta/progetti/progetti_page.dart';
import 'package:carta/scontrini/scheda_page.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_garanzie.dart';

const telefono = Size(390, 844);

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);

/// In fondo alla pagina che si vede.
Future<void> inFondo(WidgetTester tester, Type pagina) async {
  await tester.drag(find.byType(pagina), const Offset(0, -4000));
  await assesta(tester);
}

/// Tocca un giorno del calendario che si vede, e conferma.
Future<void> giorno(WidgetTester tester, String numero) async {
  await tocca(tester, find.text(numero).last);
  await tocca(tester, find.text('Fatto'));
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('G1 e G9: l\'elenco dei disegni', (tester, misura) async {
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie');
      expect(find.text('La prima che finisce'), findsOneWidget);
      expect(find.text('Trapano avvitatore'), findsOneWidget, reason: 'la prima sta in alto, e non anche tra le altre');
      expect(find.text('25 giorni', findRichText: true), findsOneWidget);
      expect(find.text('Fino al 10 febbraio. Se ha qualcosa che non va, torna adesso da Tecnomat.'), findsOneWidget);
      expect(find.text('La barretta è quello che resta'), findsOneWidget);
      expect(find.text('5 anni della marca, fino al 20 ottobre 2028'), findsOneWidget);
      expect([
        for (final m in ['7 mesi', '10 mesi', '21 mesi', '28 mesi']) find.text(m).evaluate().length,
      ], everyElement(1));
      expect(find.text('22 mesi'), findsNWidgets(2));
      await foto(tester, 'garanzie/01 elenco $misura');
      await inFondo(tester, GaranziePage);
      expect(find.text("Finita a settembre, il libretto c'è"), findsOneWidget);
      expect(find.text("Finita a marzo, il libretto c'è"), findsOneWidget);
      await foto(tester, 'garanzie/02 elenco in fondo $misura');
    });

    inOgniMisura('ancora nessuna', (tester, misura) async {
      await AppVera(senzaGaranzie().server).apri(tester, '/garanzie');
      expect(find.text('Ancora nessuna garanzia'), findsOneWidget);
      await foto(tester, 'garanzie/03 nessuna $misura');
      await tocca(tester, find.text('Aggiungi la prima'));
      expect(find.byType(ScriviGaranziaPage), findsOneWidget);
    });

    inOgniMisura('solo finite, con un nome lungo', (tester, misura) async {
      final s = senzaGaranzie()
        ..metti('a', 'Lavastoviglie da incasso a scomparsa totale, 14 coperti', '2023-01-16', negozio: 'Euronics');
      await AppVera(s.server).apri(tester, '/garanzie');
      expect(find.text('Adesso niente è in garanzia.'), findsOneWidget);
      expect(find.text('Finita a gennaio 2025'), findsOneWidget);
      await foto(tester, 'garanzie/04 solo finite $misura');
    });

    inOgniMisura('G12: mai arrivate, e il Raspberry non risponde', (tester, misura) async {
      final s = serverDelleGaranzie();
      s.server.guasto = Guasto.spento;
      await AppVera(s.server).apri(tester, '/garanzie');
      expect(find.text('Le garanzie non arrivano'), findsOneWidget);
      await foto(tester, 'garanzie/05 non arrivano $misura');
      s.server.guasto = null;
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Trapano avvitatore'), findsOneWidget);
    });

    inOgniMisura('G6: una garanzia, con tutto', (tester, misura) async {
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/lavastoviglie');
      expect(find.text('In garanzia fino al'), findsOneWidget);
      expect(find.text('4 dicembre 2028'), findsOneWidget);
      expect(find.text('22 mesi', findRichText: true), findsOneWidget);
      expect(find.text('Consegnata il 4 dicembre'), findsOneWidget);
      expect(find.text('2 anni'), findsOneWidget);
      expect(
        find.text('Vai da Euronics: per due anni risponde il negozio, non la marca.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('In garanzia la allunga di 12 mesi, una volta sola'), findsOneWidget);
      await foto(tester, 'garanzie/06 una $misura');
      await inFondo(tester, GaranziaPage);
      expect(find.text('Euronics, 28 novembre, €\u00A0549,00'), findsOneWidget);
      expect(find.text('PDF, 1,2 MB'), findsOneWidget);
      expect(find.text('Modello LV-600, matricola 0324 118 552'), findsOneWidget);
      await foto(tester, 'garanzie/07 una in fondo $misura');
    });

    inOgniMisura('G6: una senza niente, e una finita', (tester, misura) async {
      final s = serverDelleGaranzie()..metti('nuda', 'Frullatore', '2026-12-20');
      final app = AppVera(s.server);
      await app.apri(tester, '/garanzie/nuda');
      expect(pulsante('Aggiungi lo scontrino'), findsOneWidget);
      expect(pulsante('Aggiungi il libretto'), findsOneWidget);
      expect(find.text('Scrivi il numero: di solito è sul libretto'), findsOneWidget);
      await foto(tester, 'garanzie/08 senza niente $misura');
      await inFondo(tester, GaranziaPage);
      expect(find.text('Ancora niente'), findsOneWidget);
      await foto(tester, 'garanzie/09 senza niente in fondo $misura');
      await tester.pumpWidget(const SizedBox());
      await app.apri(tester, '/garanzie/stampante');
      expect(find.text('La garanzia è finita il'), findsOneWidget);
      expect(find.text('20 settembre 2026'), findsOneWidget);
      expect(
        find.text('La garanzia è finita: se si rompe, la riparazione si paga.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Segna una riparazione'), findsNothing);
      await foto(tester, 'garanzie/10 finita $misura');
    });

    inOgniMisura('G5: il foglio dei documenti', (tester, misura) async {
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/lavastoviglie');
      await tocca(tester, find.text('Aggiungi'));
      expect(find.text('libretto LV-600.pdf'), findsOneWidget);
      expect(find.text('Altro documento'), findsOneWidget);
      expect(find.text("Prova d'acquisto"), findsNothing, reason: "c'è già lo scontrino");
      await foto(tester, 'garanzie/11 documenti $misura');
    });

    inOgniMisura('G10: la domanda prima di toglierla', (tester, misura) async {
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/lavastoviglie');
      await tocca(tester, find.text("Non ce l'ho più"));
      expect(
        find.text(
          'Lavastoviglie esce dalle garanzie, e i suoi documenti si cancellano. La spesa resta, con il suo scontrino.',
        ),
        findsOneWidget,
      );
      await foto(tester, 'garanzie/12 togli $misura');
    });
  });

  group('G1: dall\'elenco', () {
    testWidgets('le linguette portano ai progetti e tornano', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDelleGaranzie().server).apri(tester, '/progetti');
      await tocca(tester, find.text('Garanzie'));
      expect(indirizzoDi(tester), '/garanzie');
      await tocca(tester, find.text('Progetti').first);
      expect(find.byType(ProgettiPage), findsOneWidget);
    });

    testWidgets('una riga apre la sua pagina, e «indietro» torna all\'elenco', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie');
      await tocca(tester, find.text('Televisore'));
      expect(indirizzoDi(tester), '/garanzie/televisore');
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(indirizzoDi(tester), '/garanzie');
    });

    testWidgets('la prima: il nome apre la sua pagina, il pulsante quello che si mostra al negozio', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      final app = AppVera(s.server);
      await app.apri(tester, '/garanzie');
      await tocca(tester, find.text('Trapano avvitatore'));
      expect(indirizzoDi(tester), '/garanzie/trapano');
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      await tocca(tester, pulsante("Mostra la prova d'acquisto"));
      expect(indirizzoDi(tester), '/garanzie/trapano/file/scontrino-trapano');
      await tocca(tester, pulsante('Apri il PDF'));
      expect(app.condivisi, [('scontrino Tecnomat.pdf', 'contenuto di scontrino-trapano')]);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(indirizzoDi(tester), '/garanzie');
    });

    testWidgets('se la prima ha il suo scontrino si apre la scheda per la cassa; senza niente, la sua pagina', (
      tester,
    ) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      for (final id in ['trapano', 'aspirapolvere', 'televisore', 'caldaia', 'frigorifero', 'forno']) {
        s.garanzie.remove(id);
      }
      final app = AppVera(s.server);
      await app.apri(tester, '/garanzie');
      expect(find.text('In garanzia'), findsNothing, reason: 'è la sola in corso');
      await tocca(tester, pulsante('Mostra lo scontrino'));
      expect(find.byType(SchedaPage), findsOneWidget);
      s.garanzie['lavastoviglie']!['spesa'] = null;
      await tester.pumpWidget(const SizedBox());
      await app.apri(tester, '/garanzie');
      await tocca(tester, pulsante('Vedi che cosa fare'));
      expect(indirizzoDi(tester), '/garanzie/lavastoviglie');
    });
  });

  group('G6: se si rompe', () {
    testWidgets('lo scontrino, il libretto, la spesa', (tester) async {
      schermo(tester, telefono);
      final app = AppVera(serverDelleGaranzie().server);
      await app.apri(tester, '/garanzie/lavastoviglie');
      await tocca(tester, pulsante('Mostra scontrino'));
      expect(indirizzoDi(tester), '/scontrino/lavastoviglie/cassa');
      await tocca(tester, find.text('Fatto'));
      await tocca(tester, pulsante('Apri il libretto'));
      expect(indirizzoDi(tester), '/garanzie/lavastoviglie/file/libretto-lv');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Scontrino'));
      expect(find.byType(SpesaPage), findsOneWidget);
    });

    testWidgets('l\'assistenza: si chiama, si scrive, o si apre il sito; un appunto non si tocca', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie(), app = AppVera(s.server);
      for (final (scritto, aperto) in const [
        ('800 123 456', 'tel:800123456'),
        ('assistenza@esempio.it', 'mailto:assistenza@esempio.it'),
        ('www.esempio.it/aiuto', 'https://www.esempio.it/aiuto'),
        ('Rossi, assistenza', null),
      ]) {
        s.garanzie['lavastoviglie']!['assistenza'] = scritto;
        app.fuori.clear();
        await tester.pumpWidget(const SizedBox());
        await app.apri(tester, '/garanzie/lavastoviglie');
        expect(find.text(scritto), findsOneWidget);
        await tocca(tester, find.text('Assistenza della marca'));
        expect(app.fuori, [?aperto], reason: scritto);
      }
    });

    testWidgets('senza un numero, si va a scriverlo', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/televisore');
      await tocca(tester, find.text('Assistenza della marca'));
      expect(indirizzoDi(tester), '/garanzie/televisore/modifica');
    });

    testWidgets('un libretto che è una pagina si apre fuori da qui', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie(), app = AppVera(s.server);
      s.garanzie['televisore']!['libretto'] = 'https://www.esempio.it/tv/libretto.html';
      await app.apri(tester, '/garanzie/televisore');
      expect(find.text('www.esempio.it'), findsOneWidget);
      await tocca(tester, pulsante('Apri il libretto'));
      expect(app.fuori, ['https://www.esempio.it/tv/libretto.html']);
    });
  });

  group('G7: una riparazione', () {
    testWidgets('fatta in garanzia la allunga di 12 mesi, e ci si può ripensare', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/lavastoviglie');
      await tocca(tester, find.text('Segna una riparazione'));
      expect(find.text('Non è stata riparata'), findsNothing, reason: 'non lo è ancora');
      await giorno(tester, '11');
      expect(s.ultima!['riparata'], '2027-01-11');
      expect(find.text('4 dicembre 2029'), findsOneWidget);
      expect(find.text('2 anni, più 1'), findsOneWidget);
      expect(find.text('Riparata in garanzia'), findsOneWidget);
      expect(find.text("L'11 gennaio: 12 mesi in più"), findsOneWidget);
      await foto(tester, 'garanzie/13 riparata');
      await tocca(tester, find.text('Riparata in garanzia'));
      await tocca(tester, find.text('Non è stata riparata'));
      expect(s.ultima!['riparata'], isNull);
      expect(find.text('4 dicembre 2028'), findsOneWidget);
    });

    testWidgets('di una comprata prima della regola la fine resta la stessa, e lo si dice', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/televisore');
      expect(find.text('Comprata prima del 31 luglio 2026: la fine resta la stessa'), findsOneWidget);
      await tocca(tester, find.text('Segna una riparazione'));
      await giorno(tester, '11');
      expect(find.text('28 novembre'), findsOneWidget);
      expect(find.text("L'11 gennaio: la fine resta la stessa"), findsOneWidget);
    });

    testWidgets('se il server non risponde lo si dice, e la fine non cambia', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/lavastoviglie');
      await tocca(tester, find.text('Segna una riparazione'));
      s.server.guastoScritture = Guasto.spento;
      await giorno(tester, '11');
      expect(find.text('Il Raspberry non risponde: manca la rete, oppure è fermo.'), findsOneWidget);
      expect(find.text('4 dicembre 2028'), findsOneWidget);
    });
  });

  group('G5: i documenti', () {
    testWidgets('se ne aggiunge uno, e poi si toglie', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie(), app = AppVera(s.server, scelta: () async => unFile('libretto tv.pdf'));
      await app.apri(tester, '/garanzie/televisore');
      await tocca(tester, pulsante('Aggiungi il libretto'));
      await tocca(tester, find.text('Libretto'));
      expect(app.massimo, 25 << 20, reason: 'un libretto può pesare di più');
      expect(s.file.values.last['garanzia'], 'televisore');
      expect(find.text('libretto tv.pdf'), findsOneWidget);
      expect(find.text('Indirizzo del libretto'), findsNothing, reason: "c'è già il file");
      await tocca(tester, find.bySemanticsLabel('Togli libretto tv.pdf'));
      await tocca(tester, find.text('Toglilo'));
      expect(s.file.values.where((f) => f['garanzia'] == 'televisore'), isEmpty);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(pulsante('Aggiungi il libretto'), findsOneWidget);
    });

    testWidgets('l\'indirizzo di una pagina: si scrive, si corregge, si toglie', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie(), app = AppVera(s.server);
      await app.apri(tester, '/garanzie/televisore');
      await tocca(tester, pulsante('Aggiungi il libretto'));
      await tocca(tester, find.text('Indirizzo del libretto'));
      await tester.enterText(find.byType(TextField), 'non è un indirizzo');
      await tocca(tester, find.text('Fatto'));
      expect(find.textContaining('Copialo dalla barra del browser'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'www.esempio.it/tv');
      await tocca(tester, find.text('Fatto'));
      expect(s.garanzie['televisore']!['libretto'], 'https://www.esempio.it/tv');
      expect(find.text('https://www.esempio.it/tv'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Togli il collegamento al libretto'));
      await tocca(tester, find.text('Toglilo'));
      expect(s.garanzie['televisore']!['libretto'], '');
    });

    testWidgets('uno che non parte resta lì, e riprovando non lo si sceglie di nuovo; uno rifiutato no', (
      tester,
    ) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie(), app = AppVera(s.server, scelta: () async => unFile('foto.jpg'));
      s.rotti.add('etichetta');
      await app.apri(tester, '/garanzie/televisore');
      await tocca(tester, find.text('Aggiungi').first);
      await tocca(tester, find.text('Etichetta'));
      expect(find.text('Non ancora mandato: foto.jpg'), findsOneWidget);
      expect(find.text('Il Raspberry ha un problema. Riprova tra poco.'), findsOneWidget);
      s.rotti.clear();
      await tocca(tester, find.text('Etichetta'));
      expect((app.scelte.length, s.file.values.last['genere']), (1, 'etichetta'));
      s.rifiuta['altro'] = 'Questo file non è una foto né un PDF';
      await tocca(tester, find.text('Altro documento'));
      expect(find.text('Questo file non è una foto né un PDF'), findsOneWidget);
      expect(find.textContaining('Non ancora mandato'), findsNothing);
    });

    testWidgets('un documento che non c\'è più lo si dice', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/televisore/file/mai-visto');
      expect(find.text("Questo documento non c'è più"), findsOneWidget);
      await tocca(tester, find.text('Torna alla garanzia'));
      expect(indirizzoDi(tester), '/garanzie/televisore');
    });
  });

  group('G10: «Non ce l\'ho più»', () {
    testWidgets('esce dall\'elenco con i suoi documenti, la spesa resta', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie');
      await tocca(tester, find.text('Lavastoviglie'));
      await tocca(tester, find.text("Non ce l'ho più"));
      await tocca(tester, find.text('Toglila'));
      expect(indirizzoDi(tester), '/garanzie');
      expect(find.text('Tolta: Lavastoviglie'), findsOneWidget);
      expect(find.text('Lavastoviglie'), findsNothing);
      expect(s.file.values.any((f) => f['garanzia'] == 'lavastoviglie'), isFalse);
      expect(s.server.spese, contains('spesa-lavastoviglie'));
    });

    testWidgets('se non va, o se ci si ripensa, resta', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie();
      await AppVera(s.server).apri(tester, '/garanzie/lavastoviglie');
      await tocca(tester, find.text("Non ce l'ho più"));
      await tocca(tester, find.text('Lasciala'));
      s.server.guastoScritture = Guasto.spento;
      await tocca(tester, find.text("Non ce l'ho più"));
      await tocca(tester, find.text('Toglila'));
      expect(find.text('Il Raspberry non risponde: manca la rete, oppure è fermo.'), findsOneWidget);
      expect(s.garanzie, contains('lavastoviglie'));
      expect(find.text('Se si rompe'), findsOneWidget);
    });
  });

  group('G8 e G12: da un avviso, e senza rete', () {
    testWidgets('un avviso apre la garanzia, e «indietro» porta all\'elenco', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/trapano');
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(indirizzoDi(tester), '/garanzie');
    });

    testWidgets('elenco, date e numeri si vedono com\'erano l\'ultima volta', (tester) async {
      schermo(tester, telefono);
      final s = serverDelleGaranzie(), prima = AppVera(s.server);
      await prima.apri(tester, '/garanzie');
      await tester.pumpWidget(const SizedBox());
      s.server.guasto = Guasto.spento;
      final app = AppVera(s.server, deposito: prima.telefono.deposito);
      await app.apri(tester, '/garanzie');
      expect(find.text('Il Raspberry non risponde: dati di oggi alle 10:00'), findsOneWidget);
      expect(find.text('Trapano avvitatore'), findsOneWidget);
      await foto(tester, 'garanzie/14 ultimi visti');
      await tocca(tester, find.text('Lavastoviglie'));
      expect(find.text('800 123 456'), findsOneWidget);
      expect(find.text('Modello LV-600, matricola 0324 118 552'), findsOneWidget);
    });

    testWidgets('una che non c\'è più lo dice', (tester) async {
      schermo(tester, telefono);
      await AppVera(serverDelleGaranzie().server).apri(tester, '/garanzie/mai-vista');
      expect(find.text("Questa garanzia non c'è più"), findsOneWidget);
      await tocca(tester, find.text('Vai alle garanzie'));
      expect(indirizzoDi(tester), '/garanzie');
    });
  });
}
