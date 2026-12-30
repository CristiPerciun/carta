// E8 ed E9: le due scadenze di quello che si è comprato. Prima il reso, se ci si ripensa; poi la garanzia, se ha un difetto.
import 'package:carta/comune/parti.dart';
import 'package:carta/garanzie/garanzia_page.dart';
import 'package:carta/garanzie/scrivi_page.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scontrini/server_scontrini.dart' show Json;
import 'server_garanzie.dart';

const telefono = Size(390, 844);

/// Quello che Tecnomat dichiara sul reso.
const tecnomat = {
  'negozio': 'Tecnomat',
  'giorni': 30,
  'frase': 'Tecnomat dà 30 giorni, con lo scontrino, il codice di transazione della carta e la confezione completa.',
  'fonte': 'https://www.esempio.it',
  'letto': '2026-12-28',
};

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);

/// Il trapano dei disegni, comprato da Tecnomat il 9 gennaio.
ServerGaranzie colTrapano({
  String data = '2027-01-09',
  int? giorni = 30,
  String negozio = 'Tecnomat',
  Json? termine = tecnomat,
  String categoria = 'casa',
}) => senzaGaranzie()
  ..compra(
    'trapano',
    negozio,
    data,
    [('Trapano avvitatore 18 V', 12900), ('Punte per legno, 8 pezzi', 1490)],
    giorniReso: giorni,
    categoria: categoria,
    altro: {'termine': termine},
  );

Future<AppVera> apre(WidgetTester tester, ServerGaranzie s) async {
  final app = AppVera(s.server);
  await app.apri(tester, '/scontrino/trapano/spesa');
  return app;
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('E9: nei giorni del reso', (tester, misura) async {
      await apre(tester, colTrapano());
      expect(find.text("Puoi rendere fino all'"), findsOneWidget);
      expect(find.text('8 febbraio'), findsOneWidget);
      expect(find.text('23 giorni', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'Se ci hai ripensato: Tecnomat dà 30 giorni, con lo scontrino, il codice di transazione della carta e la '
          'confezione completa.',
        ),
        findsOneWidget,
      );
      expect(find.text("Poi c'è la garanzia"), findsOneWidget);
      expect(find.text('Solo se ha un difetto, fino al 9 gennaio 2029'), findsOneWidget);
      await foto(tester, 'scadenze/01 reso $misura');
    });

    inOgniMisura('E9: finito il reso', (tester, misura) async {
      await apre(tester, colTrapano(data: '2026-12-09'));
      expect(find.text('In garanzia fino al'), findsOneWidget);
      expect(find.text('9 dicembre 2028'), findsOneWidget);
      expect(find.text('22 mesi', findRichText: true), findsOneWidget);
      expect(
        find.text('Solo se ha un difetto: sono i due anni di legge, e risponde Tecnomat, non la marca.'),
        findsOneWidget,
      );
      expect(find.text("Il reso è finito l'8 gennaio"), findsOneWidget);
      expect(find.text('Se funziona, non si può più ridare indietro.'), findsOneWidget);
      expect(find.textContaining('Puoi rendere'), findsNothing);
      await foto(tester, 'scadenze/02 garanzia $misura');
    });

    inOgniMisura('E9: con una garanzia già tenuta', (tester, misura) async {
      final s = colTrapano(data: '2026-12-09')
        ..metti('g', 'Trapano avvitatore 18 V', '2026-12-12', negozio: 'Tecnomat', altro: {'spesa': 'spesa-trapano'});
      await apre(tester, s);
      expect(find.text('12 dicembre 2028'), findsOneWidget, reason: 'conta la consegna');
      expect(
        find.text('Trapano avvitatore 18 V. Solo se ha un difetto: risponde Tecnomat, non la marca.'),
        findsOneWidget,
        reason: 'le punte non le ha tenute nessuno',
      );
      expect(pulsante('Apri la garanzia'), findsOneWidget);
      await foto(tester, 'scadenze/03 tenuta $misura');
      await tester.drag(find.byType(SpesaPage), const Offset(0, -4000));
      await assesta(tester);
      expect(find.text('Fino al 12 dicembre 2028'), findsOneWidget);
      await foto(tester, 'scadenze/04 tenuta in fondo $misura');
    });

    inOgniMisura('senza un limite per il reso, da un negozio che non ne dà', (tester, misura) async {
      await apre(
        tester,
        colTrapano(
          giorni: null,
          negozio: 'Mondo Convenienza',
          termine: {
            ...tecnomat,
            'negozio': 'Mondo Convenienza',
            'giorni': null,
            'frase': 'Mondo Convenienza non riprende quello che si compra in negozio, se non ha difetti.',
          },
        ),
      );
      expect(find.text('9 gennaio 2029'), findsOneWidget);
      expect(find.text('Nessun limite segnato per il reso'), findsOneWidget);
      expect(
        find.text('Mondo Convenienza non riprende quello che si compra in negozio, se non ha difetti.'),
        findsOneWidget,
      );
      await foto(tester, 'scadenze/05 senza reso $misura');
    });
  });

  testWidgets('E9: finito l\'ultimo giorno del reso si passa da soli alla garanzia', (tester) async {
    schermo(tester, telefono);
    final s = colTrapano(data: '2026-12-17');
    await apre(tester, s);
    expect(find.text('Puoi rendere fino a'), findsOneWidget);
    expect(find.text('oggi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.server.async.elapse(const Duration(days: 1));
    await apre(tester, s);
    expect(find.text('In garanzia fino al'), findsOneWidget);
    expect(find.text('Il reso è finito il 16 gennaio'), findsOneWidget);
  });

  testWidgets('E9: nei giorni del reso, se una garanzia è già tenuta si dice di che cosa', (tester) async {
    schermo(tester, telefono);
    final s = colTrapano()
      ..metti('g', 'Trapano', '2027-01-09', negozio: 'Tecnomat', mesi: 60, altro: {'spesa': 'spesa-trapano'});
    await apre(tester, s);
    expect(find.text('Trapano. Solo se ha un difetto, fino al 9 gennaio 2032'), findsOneWidget);
    await tocca(tester, find.text("Poi c'è la garanzia"));
    expect(indirizzoDi(tester), '/garanzie/g');
  });

  testWidgets('E8: se i giorni li ha cambiati chi l\'ha controllato, non si dicono le regole del negozio', (
    tester,
  ) async {
    schermo(tester, telefono);
    await apre(tester, colTrapano(giorni: 60));
    expect(find.text('Se ci hai ripensato, e funziona. Porta lo scontrino.'), findsOneWidget);
    expect(find.textContaining('Tecnomat dà 30 giorni'), findsNothing);
  });

  testWidgets('di un negozio che non si conosce si dice di chiedere', (tester) async {
    schermo(tester, telefono);
    await apre(tester, colTrapano(giorni: null, negozio: 'Bottega di Mario', termine: null));
    expect(find.text('Se ci hai ripensato, chiedi al negozio.'), findsOneWidget);
  });

  testWidgets('E11: di quello che si consuma, e di quello che ha più di due anni, resta solo il reso', (tester) async {
    schermo(tester, telefono);
    await apre(tester, colTrapano(categoria: 'fuori'));
    expect(find.text("Puoi rendere fino all'"), findsOneWidget);
    expect(find.textContaining('garanzia'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await apre(tester, colTrapano(data: '2025-01-15'));
    expect(find.text('Il reso era possibile fino al 14 febbraio 2025'), findsOneWidget);
    expect(find.textContaining('garanzia'), findsNothing);
    expect(pulsante('Ho reso qualcosa'), findsOneWidget);
  });

  testWidgets('E10: dalla garanzia si segna lo stesso un reso, e dopo averne reso tutto di garanzia non si parla', (
    tester,
  ) async {
    schermo(tester, telefono);
    final s = colTrapano(data: '2026-12-09');
    await apre(tester, s);
    await tocca(tester, find.text('Ho reso qualcosa lo stesso'));
    expect(find.text('Che cosa hai reso?'), findsOneWidget);
    expect(pulsante('Annulla'), findsOneWidget);
    await tocca(tester, find.text('Trapano avvitatore 18 V'));
    await tocca(tester, pulsante('Segna il rimborso di €\u00A0129,00'));
    expect(find.text('In garanzia fino al'), findsOneWidget, reason: 'le punte ci sono ancora');
    await tocca(tester, find.text('Ho reso qualcosa lo stesso'));
    await tocca(tester, find.text('Punte per legno, 8 pezzi'));
    await tocca(tester, pulsante('Segna il rimborso di €\u00A014,90'));
    expect(find.text('Hai reso tutto'), findsOneWidget);
    expect(find.textContaining('garanzia'), findsNothing);
  });

  group('G16: rendendo una cosa in garanzia si chiede se togliere anche quella', () {
    ServerGaranzie conDue() => colTrapano()
      ..metti('t', 'Trapano', '2027-01-09', negozio: 'Tecnomat', altro: {'spesa': 'spesa-trapano'})
      ..metti('p', 'Punte per legno, 8 pezzi', '2027-01-09', negozio: 'Tecnomat', altro: {'spesa': 'spesa-trapano'})
      ..metti('altra', 'Trapano', '2026-01-09');

    testWidgets('solo quella della cosa resa, anche se il nome è più corto', (tester) async {
      schermo(tester, telefono);
      final s = conDue();
      await apre(tester, s);
      await tocca(tester, pulsante('Ho reso qualcosa'));
      await tocca(tester, find.text('Trapano avvitatore 18 V'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A0129,00'));
      expect(find.text('Hai reso «Trapano»: la sua garanzia non serve più.'), findsOneWidget);
      await foto(tester, 'scadenze/06 resa');
      await tocca(tester, find.text('Toglila'));
      expect(s.garanzie.keys, ['p', 'altra']);
      expect(find.text('Tolta la garanzia: Trapano'), findsOneWidget);
    });

    testWidgets('rese tutte, si chiede una volta sola; e si possono lasciare', (tester) async {
      schermo(tester, telefono);
      final s = conDue();
      await apre(tester, s);
      await tocca(tester, pulsante('Ho reso qualcosa'));
      await tocca(tester, find.text('Trapano avvitatore 18 V'));
      await tocca(tester, find.text('Punte per legno, 8 pezzi').first);
      await tocca(tester, pulsante('Segna il rimborso di €\u00A0143,90'));
      expect(find.text('Togli anche le garanzie?'), findsOneWidget);
      await tocca(tester, find.text('Lasciale'));
      expect(s.garanzie, hasLength(3));
      expect(find.text('Hai reso tutto'), findsOneWidget);
      expect(find.text('Garanzie'), findsOneWidget, reason: 'si vedono ancora, e si possono aprire');
    });

    testWidgets('un articolo senza garanzia, o reso solo in parte, non chiede niente', (tester) async {
      schermo(tester, telefono);
      final s = conDue()..garanzie.remove('t');
      await apre(tester, s);
      await tocca(tester, pulsante('Ho reso qualcosa'));
      await tocca(tester, find.text('Trapano avvitatore 18 V'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A0129,00'));
      expect(find.textContaining('Togli anche'), findsNothing);
    });

    testWidgets('se non va, resta e lo si dice', (tester) async {
      schermo(tester, telefono);
      final s = conDue();
      await apre(tester, s);
      await tocca(tester, pulsante('Ho reso qualcosa'));
      await tocca(tester, find.text('Trapano avvitatore 18 V'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A0129,00'));
      s.server.guastoScritture = Guasto.spento;
      await tocca(tester, find.text('Toglila'));
      expect(find.textContaining('La garanzia è rimasta.'), findsOneWidget);
      expect(s.garanzie, contains('t'));
    });

    testWidgets('di una spesa scritta a mano, quando torna indietro tutto', (tester) async {
      schermo(tester, telefono);
      final s = senzaGaranzie()
        ..server.mettiSpesa(
          spesa('tv', 39900, data: DateTime(2027, 1, 9), descrizione: 'MediaWorld', categoria: 'altro'),
        )
        ..metti('g', 'Televisore', '2027-01-09', altro: {'spesa': 'tv'});
      await AppVera(s.server).apri(tester, '/spesa/2027-01/tv');
      for (final (importo, chiede) in const [('100', false), ('299', true)]) {
        await tocca(tester, find.textContaining(RegExp('Segna un (altro )?rimborso')));
        await tester.enterText(find.byType(TextField).last, importo);
        await assesta(tester);
        await tocca(tester, find.textContaining('Segna il rimborso di'));
        expect(find.text('Togli anche la garanzia?'), chiede ? findsOneWidget : findsNothing, reason: importo);
      }
      await tocca(tester, find.text('Toglila'));
      expect(s.garanzie, isEmpty);
    });
  });

  testWidgets('G12: uno scontrino in garanzia aperto a casa si mostra anche dove il telefono non prende', (
    tester,
  ) async {
    schermo(tester, telefono);
    final s = colTrapano(data: '2026-01-09'), app = AppVera(s.server);
    await app.apri(tester, '/scontrino/trapano/spesa');
    await tester.pumpWidget(const SizedBox());
    s.server.guasto = Guasto.spento;
    await AppVera(s.server, deposito: app.telefono.deposito).apri(tester, '/scontrino/trapano/cassa');
    expect(find.text('non letto'), findsWidgets, reason: 'la scheda si apre lo stesso, con i dati che ha');
    expect(find.text('Lo scontrino non arriva'), findsNothing);
  });

  group('G2: «Tieni la garanzia»', () {
    testWidgets('dalla riga sotto il reso, o dal pulsante quando il reso è finito', (tester) async {
      schermo(tester, telefono);
      await apre(tester, colTrapano());
      await tocca(tester, find.text("Poi c'è la garanzia"));
      expect(find.byType(ScriviGaranziaPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      final s = colTrapano(data: '2026-12-09');
      await apre(tester, s);
      await tocca(tester, pulsante('Tieni la garanzia'));
      await tocca(tester, pulsante('Salva'));
      expect((s.ultima!['nome'], s.ultima!['spesa']), ('Trapano avvitatore 18 V', 'spesa-trapano'));
      expect(find.byType(GaranziaPage), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(indirizzoDi(tester), '/scontrino/trapano/spesa');
      expect(pulsante('Apri la garanzia'), findsOneWidget);
      await tocca(tester, pulsante('Apri la garanzia'));
      expect(find.byType(GaranziaPage), findsOneWidget);
    });

    testWidgets('con più garanzie conta la prima che finisce, e si vedono tutte', (tester) async {
      schermo(tester, telefono);
      final s = colTrapano(data: '2026-12-09');
      for (final (id, nome, mesi) in const [('a', 'Trapano avvitatore 18 V', 60), ('b', 'Punte per legno', 24)]) {
        s.metti(id, nome, '2026-12-09', negozio: 'Tecnomat', mesi: mesi, altro: {'spesa': 'spesa-trapano'});
      }
      await apre(tester, s);
      expect(find.text('9 dicembre 2028'), findsOneWidget);
      expect(
        find.text('Punte per legno, la prima che finisce. Solo se ha un difetto: risponde Tecnomat, non la marca.'),
        findsOneWidget,
      );
      await tocca(tester, pulsante('Apri la garanzia'));
      expect(indirizzoDi(tester), '/garanzie/b');
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      await tocca(tester, find.text('Fino al 9 dicembre 2031'));
      expect(indirizzoDi(tester), '/garanzie/a');
    });

    testWidgets('finiti i due anni, se la marca ne dà di più si dice che risponde lei', (tester) async {
      schermo(tester, telefono);
      final s = colTrapano(data: '2024-12-09')
        ..metti('g', 'Trapano', '2024-12-09', negozio: 'Tecnomat', mesi: 36, altro: {'spesa': 'spesa-trapano'});
      await apre(tester, s);
      expect(find.text('Trapano. Solo se ha un difetto: adesso risponde la marca.'), findsOneWidget);
    });
  });
}
