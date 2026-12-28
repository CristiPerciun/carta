import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/mese/riquadri.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/spesa.dart';

import 'attrezzi.dart';

const indirizzo = '/spese/2027-01';
const assente = ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');

final tanteDiDicembre = VistaMese(
  mese: dicembre,
  spese: [for (var g = 31; g > 0; g--) spesa('d$g', 'Spesa del $g', 1000 + g, data: DateTime(2026, 12, g))],
);

/// Scorre finché si vede la prima di [cosa]: sotto le categorie, su uno schermo piccolo, le spese cominciano più in basso.
Future<void> _finoA(WidgetTester tester, Finder cosa) async {
  for (var i = 0; i < 20 && cosa.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
    await assesta(tester);
  }
}

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('il mese dei disegni', (tester, misura) async {
      await apri(tester, indirizzo: indirizzo);
      expect(find.text('Gennaio'), findsOneWidget);
      expect(find.text('€\u00A0922,85'), findsOneWidget);
      expect(find.text('Speso finora'), findsOneWidget);
      expect(find.text('311,45 in più di dicembre, allo stesso giorno'), findsOneWidget);
      await foto(tester, 'elenco/01 tutte $misura');
      await _finoA(tester, find.text('ven 15'));
      expect(find.text('9 spese al 16', skipOffstage: false), findsOneWidget);
      expect(find.text('Alimentari · di casa'), findsWidgets);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await assesta(tester);
      await _finoA(tester, find.text('Personali'));
      await tocca(tester, find.text('Personali'));
      expect(find.text('€\u00A0121,60'), findsOneWidget);
      expect(find.text('4 spese al 16'), findsOneWidget);
      expect(find.text('Conad'), findsNothing);
      await foto(tester, 'elenco/02 personali $misura');
    });

    inOgniMisura('T7: una categoria sola, toccandola', (tester, misura) async {
      await apri(tester, indirizzo: indirizzo);
      await tocca(tester, find.text('Alimentari'));
      await foto(tester, 'elenco/10 una categoria $misura');
      expect(find.text('2 spese al 16', skipOffstage: false), findsOneWidget);
      await _finoA(tester, find.text('lun 11'));
      expect(find.text('ven 15'), findsOneWidget);
      expect(find.text('gio 14'), findsNothing);
    });

    inOgniMisura('un mese intero di un altro anno', (tester, misura) async {
      await apri(tester, indirizzo: '/spese/2026-12', altri: {dicembre: AsyncData(tanteDiDicembre)});
      expect(find.text('Dicembre'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('Speso a dicembre'), findsOneWidget);
      expect(find.text('31 spese', skipOffstage: false), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
      await assesta(tester);
      expect(find.text('Spesa del 1'), findsOneWidget);
      await foto(tester, 'elenco/03 dicembre in fondo $misura');
    });

    inOgniMisura('niente, in attesa, guasto', (tester, misura) async {
      await apri(
        tester,
        indirizzo: '/spese/2026-12',
        altri: {
          const AnnoMese(2026, 11): const AsyncLoading(),
          const AnnoMese(2026, 10): const AsyncError(assente, StackTrace.empty),
        },
      );
      expect(find.text('Nessuna spesa a dicembre.'), findsOneWidget);
      expect(find.text('0 spese'), findsNothing);
      await foto(tester, 'elenco/04 vuoto $misura');
      await tocca(tester, find.bySemanticsLabel('Mese prima'));
      expect(find.text('Leggo il mese…'), findsOneWidget);
      await foto(tester, 'elenco/05 in arrivo $misura');
      await tocca(tester, find.bySemanticsLabel('Mese prima'));
      expect(find.text(assente.messaggio), findsOneWidget);
      await foto(tester, 'elenco/06 guasto $misura');
    });

    inOgniMisura('quelle da inviare e quelle rifiutate si riconoscono', (tester, misura) async {
      await apri(
        tester,
        indirizzo: indirizzo,
        coda: FintaCoda([Operazione(n: 1, dopo: conad), Operazione(n: 2, dopo: bar, errore: 'No.')]),
      );
      await _finoA(tester, find.bySemanticsLabel(RegExp('Da sistemare')));
      expect(find.bySemanticsLabel(RegExp('Ancora da inviare')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Da sistemare')), findsOneWidget);
      await foto(tester, 'elenco/07 da inviare $misura');
    });
  });

  testWidgets('le frecce cambiano mese, tengono il filtro e non vanno oltre oggi', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: indirizzo, altri: {dicembre: AsyncData(tanteDiDicembre)});
    PulsanteIcona freccia(String nome) =>
        tester.widget(find.byWidgetPredicate((w) => w is PulsanteIcona && w.etichetta == nome));

    expect(freccia('Mese dopo').onTap, isNull);
    await tocca(tester, find.text('Personali'));
    await tocca(tester, find.bySemanticsLabel('Mese prima'));
    expect(indirizzoDi(tester), '/spese/2026-12');
    expect(find.text('Nessuna spesa personale a dicembre.'), findsOneWidget);
    await tocca(tester, find.text('Di casa'));
    expect(find.text('31 spese'), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Mese dopo'));
    expect(indirizzoDi(tester), indirizzo);
    expect(find.text('5 spese al 16'), findsOneWidget);
    expect(freccia('Mese dopo').onTap, isNull);
  });

  testWidgets('T7: la categoria scelta resta da un mese all\'altro, e si lascia in due modi', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: indirizzo, altri: {dicembre: AsyncData(tanteDiDicembre)});
    // prima quelle a colori, poi le altre; «Altro» in fondo
    expect(
      tester
          .widgetList<Text>(find.descendant(of: find.byType(RiquadroCategorie), matching: find.byType(Text)))
          .map((t) => t.data),
      containsAllInOrder([
        'Casa e lavori',
        '669',
        'Alimentari',
        '104',
        'Abbonamenti',
        '73',
        'Trasporti',
        '55',
        'Salute',
        'Fuori casa',
      ]),
    );
    await tocca(tester, find.text('Trasporti'));
    expect(find.text('1 spesa al 16'), findsOneWidget);
    expect(find.text('Benzina'), findsOneWidget);
    // a dicembre non ce n'è: lo dice, e si può tornare a tutte
    await tocca(tester, find.bySemanticsLabel('Mese prima'));
    expect(find.text('Nessuna spesa in «Trasporti» a dicembre.'), findsOneWidget);
    await tocca(tester, find.text('Tutte').last);
    expect(find.text('31 spese'), findsOneWidget);
    // ritoccandola si lascia
    await tocca(tester, find.text('Alimentari'));
    expect(find.text('Alimentari'), findsNWidgets(2));
    await tocca(tester, find.text('Alimentari').first);
    expect(find.text('Tutte le spese'), findsOneWidget);
  });

  testWidgets('T7: di casa e personali hanno il loro totale e le loro categorie', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: indirizzo);
    await tocca(tester, find.text('Personali'));
    expect(find.text('€\u00A0121,60'), findsOneWidget);
    expect(find.text('Casa e lavori'), findsNothing);
    expect(find.text('Trasporti'), findsOneWidget);
    await tocca(tester, find.text('Salute'));
    expect(find.text('1 spesa al 16'), findsOneWidget);
    expect(find.text('Farmacia'), findsOneWidget);
  });

  testWidgets('ad aprile e ad agosto', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: '/spese/2026-04');
    expect(find.text('Speso ad aprile'), findsOneWidget);
    expect(find.text('Nessuna spesa ad aprile.'), findsOneWidget);
  });

  testWidgets('dopo il mese in corso si va solo se c\'è qualcosa', (tester) async {
    schermo(tester, const Size(390, 844));
    const febbraio = AnnoMese(2027, 2);
    await apri(
      tester,
      indirizzo: indirizzo,
      altri: {
        febbraio: AsyncData(
          VistaMese(
            mese: febbraio,
            spese: [spesa('f', 'Rata', 100, data: DateTime(2027, 2, 1))],
          ),
        ),
      },
    );
    await tocca(tester, find.bySemanticsLabel('Mese dopo'));
    expect(find.text('Rata'), findsOneWidget);
    expect(find.text('1 spesa'), findsOneWidget);
  });

  testWidgets('se il server non risponde si dice di quando sono i dati', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(
      tester,
      indirizzo: '/spese/2026-12',
      altri: {
        dicembre: AsyncData(
          VistaMese(
            mese: dicembre,
            spese: [conad.con(data: DateTime(2026, 12, 3))],
            aggiornata: DateTime(2027, 1, 15, 21, 40),
            vecchia: true,
          ),
        ),
      },
    );
    expect(find.text('Il Raspberry non risponde: dati di ieri alle 21:40'), findsOneWidget);
    await foto(tester, 'elenco/08 dati vecchi 390x844');
  });

  testWidgets('sul computer la rotella funziona anche fuori dalla colonna', (tester) async {
    schermo(tester, const Size(1280, 800));
    await apri(tester, indirizzo: '/spese/2026-12', altri: {dicembre: AsyncData(tanteDiDicembre)});
    expect(tester.getSize(find.byType(CustomScrollView)).width, 1280);
    final titolo = tester.getRect(find.text('Dicembre'));
    expect(titolo.left, 400 + 20);
  });

  testWidgets('una spesa si apre, e si torna qui', (tester) async {
    schermo(tester, const Size(390, 844));
    await apri(tester, indirizzo: indirizzo);
    await _finoA(tester, find.text('Farmacia'));
    await tocca(tester, find.text('Farmacia'));
    expect(find.byType(CorreggiPage), findsOneWidget);
    expect(indirizzoDi(tester), '/spesa/2027-01/farmacia');
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    expect(indirizzoDi(tester), indirizzo);
  });

  testWidgets('se è nata da uno scontrino si apre lo scontrino, e un rimborso si riconosce', (tester) async {
    schermo(tester, const Size(390, 844));
    final nata = Spesa.daJson({...spesa('n', 'Tecnomat', 8430).toJson(), 'scontrino': 's'});
    final resa = Spesa.daJson({...spesa('r', 'Reso Tecnomat', -2200, rimborsoDi: 'n').toJson(), 'scontrino': 's'});
    await apri(
      tester,
      indirizzo: indirizzo,
      mese: AsyncData(VistaMese(mese: gennaio, spese: [resa, nata], totale: 6230)),
    );
    expect(find.text('Alimentari · rimborso'), findsOneWidget);
    expect(find.text('−22,00'), findsOneWidget);
    await foto(tester, 'elenco/09 un rimborso 390x844');
    await tocca(tester, find.text('Reso Tecnomat'));
    expect(indirizzoDi(tester), '/scontrino/s/spesa');
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    await tocca(tester, find.text('Tecnomat'));
    expect(indirizzoDi(tester), '/scontrino/s/spesa');
  });

  testWidgets('tirando giù si rilegge questo mese', (tester) async {
    schermo(tester, const Size(390, 844));
    final letti = <AnnoMese>[];
    await apri(tester, indirizzo: '/spese/2026-12', aggiorna: (m) async => letti.add(m));
    await tester.fling(find.text('Dicembre'), const Offset(0, 400), 1000);
    await assesta(tester);
    expect(letti, [dicembre]);
  });
}
