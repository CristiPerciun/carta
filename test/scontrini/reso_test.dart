import 'package:carta/comune/parti.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/scontrini/controlla_page.dart';
import 'package:carta/scontrini/foto_page.dart';
import 'package:carta/scontrini/parti_scontrino.dart';
import 'package:carta/scontrini/scheda_page.dart';
import 'package:carta/scontrini/scontrino.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

const qui = '/scontrino/tecnomat', telefono = Size(390, 844);

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);

Future<Fuori> apre(WidgetTester tester, Json s, {Size grandezza = telefono, String indirizzo = '$qui/spesa'}) async {
  schermo(tester, grandezza);
  final f = Fuori()..metti(s);
  await f.apre(tester, indirizzo);
  return f;
}

/// La riga di un reso, nella storia dello scontrino: toccandola lo si vede da vicino.
final ilReso = find.widgetWithText(RigaIcona, 'Reso il 16 gennaio');

/// Diviso: il profilo e il secchio nel Garage, il resto nel Bagno.
Json diviso() {
  final s = confermato();
  final (bagno, garage) = (
    spesaDi('tecnomat', importo: 5740),
    spesaDi('tecnomat', id: 'nel-garage', importo: 2690, progetto: 'garage'),
  );
  for (final a in (s['articoli'] as List<dynamic>).cast<Json>()) {
    if (const {2, 5}.contains(a['riga'])) a['spesa'] = 'nel-garage';
  }
  return s..['spese'] = [bagno, garage];
}

void main() {
  setUpAll(preparaFoto);

  group('ci sta tutto:', () {
    inOgniMisura('E1 e E3: la spesa, che cosa si rende, e dopo', (tester, misura) async {
      final f = Fuori()..metti(confermato());
      await f.apre(tester, '$qui/spesa');
      expect(find.text('Puoi rendere fino al'), findsOneWidget);
      expect(find.text('15 febbraio'), findsOneWidget);
      expect(find.text('Colla piastrelle C2, 25 kg (2)'), findsOneWidget);
      await foto(tester, 'spesa/01 da rendere $misura');
      await tester.drag(find.byType(SpesaPage), const Offset(0, -3000));
      await assesta(tester);
      await foto(tester, 'spesa/02 in fondo $misura');
      await rendeAMano(tester);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      await tocca(tester, find.text('Silicone sanitario (2)'));
      expect(find.text('Quanti, di 2'), findsOneWidget);
      await foto(tester, 'spesa/03 scegliendo $misura');
      await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in meno')));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A028,45'));
      expect(find.text('€\u00A055,85'), findsOneWidget);
      await tester.drag(find.byType(SpesaPage), const Offset(0, 3000));
      await assesta(tester);
      await foto(tester, 'spesa/04 reso $misura');
      expect(find.text('Comprato il 16 gennaio'), findsOneWidget);
      expect(find.text('2 articoli'), findsOneWidget);
      await tester.drag(find.byType(SpesaPage), const Offset(0, -3000));
      await assesta(tester);
      expect(find.text('Silicone sanitario'), findsNWidgets(2), reason: 'uno resta, e uno è tornato indietro');
      await foto(tester, 'spesa/05 reso in fondo $misura');
      await tocca(tester, ilReso);
      await foto(tester, 'spesa/15 il reso da vicino $misura');
    });

    inOgniMisura('divisa, in detrazione, senza un limite', (tester, misura) async {
      final f = Fuori()
        ..metti(
          diviso()..addAll({'reso_entro': null, 'giorni_reso': null, 'detrazione': true, 'nota': 'Per il lavandino'}),
        );
      await f.apre(tester, '$qui/spesa');
      expect(find.text('Nessun limite segnato per il reso'), findsOneWidget);
      expect(find.text('Garage 26,90'), findsOneWidget);
      await foto(tester, 'spesa/06 divisa $misura');
      await tester.drag(find.byType(SpesaPage), const Offset(0, -3000));
      await assesta(tester);
      expect(find.text('Tieni la carta fino al 31 dicembre 2042'), findsOneWidget);
      await foto(tester, 'spesa/07 divisa in fondo $misura');
    });

    inOgniMisura('E2: la scheda per il negozio', (tester, misura) async {
      final f = Fuori()..metti(confermato());
      await f.apre(tester, '$qui/cassa');
      expect(find.text('0412-0087'), findsOneWidget);
      expect(find.text('chiusura 412, scontrino 87'), findsOneWidget);
      expect(find.text('16-01-2027 11:42'), findsOneWidget);
      await foto(tester, 'spesa/08 scheda $misura');
    });

    inOgniMisura('E2: i codici della ricevuta della carta, ognuno intero e che si legge', (tester, misura) async {
      const codici = ['AUT 123456', 'STAN 000123', 'OPER 000045'];
      final f = Fuori()..metti(confermato('tecnomat', {'transazione': codici.join(', ')}));
      await f.apre(tester, '$qui/cassa');
      expect(find.text('Codice di transazione'), findsOneWidget);
      for (final c in codici) {
        await tester.ensureVisible(find.text(c));
        final vista = tester.getRect(find.text(c));
        expect(vista.height, greaterThan(26), reason: 'da un braccio di distanza servono almeno una ventina di pixel');
        expect(vista.right, lessThanOrEqualTo(tester.view.physicalSize.width / tester.view.devicePixelRatio - 24));
      }
      await foto(tester, 'spesa/14 codici della carta $misura');
    });

    inOgniMisura('E2: la matricola con il punto cassa sta su una riga, e si legge ancora', (tester, misura) async {
      const lunga = '25SAT123456 A1B20001';
      final f = Fuori()..metti(confermato('tecnomat', {'matricola': lunga}));
      await f.apre(tester, '$qui/cassa');
      final riga = tester.getSize(find.text(lunga)), vista = tester.getRect(find.text(lunga));
      expect(riga.height, lessThan(90), reason: 'una riga sola');
      // Rimpicciolita quanto basta: da un braccio di distanza servono almeno una ventina di pixel
      expect(vista.height, greaterThan(26));
      await foto(tester, 'spesa/13 matricola lunga $misura');
    });

    inOgniMisura('E2: la scheda dice che cosa manca', (tester, misura) async {
      final f = Fuori()
        ..metti(
          confermato('tecnomat', {
            for (final k in const ['matricola', 'numero', 'ora', 'partita_iva']) k: null,
            'iva': <Json>[],
            'foto': <Json>[],
          }),
        );
      await f.apre(tester, '$qui/cassa');
      expect(find.text('non letto'), findsOneWidget);
      expect(find.text('non segnato'), findsOneWidget, reason: 'il codice di transazione');
      expect(find.text('non lette'), findsOneWidget);
      expect(find.text('non letta'), findsNWidgets(2));
      expect(find.text('non dato'), findsOneWidget);
      expect(find.text('Mostra la foto'), findsNothing);
      await foto(tester, 'spesa/09 scheda con poco $misura');
    });

    inOgniMisura('la foto a tutto schermo, a pezzi e in PDF', (tester, misura) async {
      final f = Fuori()
        ..metti(
          confermato('tecnomat', {
            'foto': [
              {'id': 'uno', 'tipo': 'image/jpeg'},
              {'id': 'due', 'tipo': 'application/pdf'},
            ],
          }),
        );
      await f.apre(tester, '$qui/foto');
      await conLeFoto(tester);
      expect(find.text('1 di 2'), findsOneWidget);
      final crocetta = tester.getRect(find.bySemanticsLabel('Chiudi'));
      expect(tester.getRect(find.byType(Image)).overlaps(crocetta), isFalse, reason: 'dello scontrino si vede tutto');
      await foto(tester, 'spesa/10 foto $misura');
      await tocca(tester, find.bySemanticsLabel('Pezzo dopo'));
      await conLeFoto(tester);
      expect(find.text('2 di 2'), findsOneWidget);
      expect(pulsante('Apri il PDF'), findsOneWidget);
      await foto(tester, 'spesa/11 pdf $misura');
      await tocca(tester, pulsante('Apri il PDF'));
      expect(f.condivisi.single, startsWith('scontrino.pdf application/pdf'));
    });

    inOgniMisura('non arriva, o non è ancora confermato', (tester, misura) async {
      final f = Fuori()..server.guasto = (0, '');
      await f.apre(tester, '$qui/spesa');
      expect(find.text('Lo scontrino non arriva'), findsOneWidget);
      f
        ..server.guasto = null
        ..metti(tecnomat());
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Non è ancora confermato'), findsOneWidget);
      await foto(tester, 'spesa/12 non confermato $misura');
      await tocca(tester, pulsante('Controlla'));
      expect(find.byType(ControllaPage), findsOneWidget);
    });
  });

  group('E1: fino a quando', () {
    for (final (entro, frase, giorni) in const [
      ('2027-02-15', 'Puoi rendere fino al|15 febbraio', '30 giorni'),
      ('2027-02-08', "Puoi rendere fino all'|8 febbraio", '23 giorni'),
      ('2027-01-17', 'Puoi rendere fino a|domani', '1 giorno'),
      ('2027-01-16', 'Puoi rendere fino a|oggi', null),
      ('2027-01-10', 'Il reso era possibile fino al 10 gennaio', null),
      (null, 'Nessun limite segnato per il reso', null),
    ]) {
      testWidgets('$entro', (tester) async {
        await apre(tester, confermato('tecnomat', {'reso_entro': entro}));
        for (final f in frase.split('|')) {
          expect(find.text(f), findsOneWidget);
        }
        expect(
          find.textContaining(RegExp(r'^\d+ giorn[oi]$'), findRichText: true),
          giorni == null ? findsNothing : findsOneWidget,
        );
        if (giorni != null) expect(find.text(giorni, findRichText: true), findsOneWidget);
        // rendere e mostrare alla cassa si può sempre: qualche negozio accetta anche dopo
        expect(pulsante('Mostra alla cassa'), findsOneWidget);
        expect(pulsante('Ho reso qualcosa'), findsOneWidget);
        expect(
          find.textContaining('Lascia stare', findRichText: true),
          entro != null && entro.compareTo('2027-01-16') >= 0 ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('dice a che punto è il progetto', (tester) async {
      await apre(tester, confermato());
      expect(find.text('Bagno è a €\u00A01.392,60 di 4.500,00'), findsOneWidget);
    });
  });

  group('E2: il codice a barre in fondo allo scontrino', () {
    // Com'è davvero: comincia e finisce con una riga nera, e le sue righe sono larghe da una a quattro
    final moduli =
        '1010111101${List.generate(18, (i) => const ['100101000', '110100010', '101011000'][i % 3]).join()}1010111101';
    final barre = {'moduli': moduli, 'testo': '0999 · cassa 5 · n. 412345'};

    inOgniMisura('sta in cima alla scheda, grande', (tester, misura) async {
      final f = Fuori()..metti(confermato('tecnomat', {'barre': barre}));
      await f.apre(tester, '$qui/cassa');
      expect(find.text('Fai leggere questo codice, o detta i numeri.'), findsOneWidget);
      expect(find.text('0999 · cassa 5 · n. 412345'), findsOneWidget);
      expect(find.text('0412-0087'), findsOneWidget, reason: 'i numeri restano');
      await foto(tester, 'spesa/16 codice a barre $misura');
    });

    testWidgets('ogni riga è larga un numero intero di punti dello schermo: sfumata non si leggerebbe', (tester) async {
      for (final punti in const [1.0, 2.0, 2.625, 3.0]) {
        tester.view
          ..devicePixelRatio = punti
          ..physicalSize = const Size(390, 844) * punti;
        addTearDown(tester.view.reset);
        final chiave = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: chiave,
              child: ColoredBox(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Align(alignment: Alignment.topCenter, child: CodiceABarre(InFondo.daJson(barre))),
                ),
              ),
            ),
          ),
        );
        final neri = await tester.runAsync(() async {
          final foto = await (chiave.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(
            pixelRatio: punti,
          );
          final byte = (await foto.toByteData())!, riga = (50 * punti).round() * foto.width * 4;
          // L'ultima colonna può essere a metà, se lo schermo non è largo un numero intero di punti
          return [for (var x = 0; x < foto.width - 1; x++) byte.getUint8(riga + x * 4)];
        });
        // Solo nero e bianco, e le misure sono quelle delle righe per un numero intero
        expect(neri!.toSet(), {0, 255}, reason: '$punti');
        List<int> tratti(Iterable<bool> nero) {
          final lunghi = <int>[];
          bool? prima;
          for (final n in nero) {
            n == prima ? lunghi.last++ : lunghi.add(1);
            prima = n;
          }
          return lunghi;
        }

        final schermo = tratti(neri.map((v) => v == 0)), carta = tratti(moduli.split('').map((m) => m == '1'));
        final larga = schermo[1] ~/ carta.first;
        expect(larga, greaterThanOrEqualTo(1));
        expect(schermo.sublist(1, schermo.length - 1), [for (final n in carta) n * larga], reason: '$punti');
        // Intorno resta il bianco che serve a chi legge: almeno dieci righe
        expect(schermo.first, greaterThanOrEqualTo(10 * larga), reason: '$punti');
      }
    });
  });

  testWidgets('E2: pagato in contanti, di un codice di transazione non si parla', (tester) async {
    final s = confermato('tecnomat', {'pagamento': 'contanti'});
    ((s['spese'] as List<dynamic>).single as Json)['pagamento'] = 'contanti';
    await apre(tester, s, indirizzo: '$qui/cassa');
    expect(find.text('0412-0087'), findsOneWidget);
    expect(find.text('Codice di transazione'), findsNothing);
  });

  testWidgets('E2: un codice scritto a mano, senza sigla o lungo, sta sulla sua riga', (tester) async {
    const lungo = '7f3c9a21-55d0-4b1e-9c77-0a1b2c3d4e5f';
    for (final codice in const ['654321', lungo]) {
      await tester.pumpWidget(const SizedBox());
      await apre(tester, confermato('tecnomat', {'transazione': codice}), indirizzo: '$qui/cassa');
      final vista = tester.getRect(find.text(codice));
      expect((vista.left, vista.right <= telefono.width - 24), (24, true), reason: codice);
    }
  });

  testWidgets('E2: «Mostra alla cassa» apre la scheda, con lo schermo che non si spegne finché è aperta', (
    tester,
  ) async {
    final f = await apre(tester, confermato());
    await tocca(tester, pulsante('Mostra alla cassa'));
    expect(indirizzoDi(tester), '$qui/cassa');
    expect(f.schermo, [true]);
    await tocca(tester, find.text('Mostra la foto'));
    expect(find.byType(FotoPage), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, find.text('Fatto'));
    expect(f.schermo, [true, false]);
    expect(indirizzoDi(tester), '$qui/spesa');
  });

  group('senza rete, come capita in negozio:', () {
    Future<void> riapre(WidgetTester tester, Fuori f, String dove, {DateTime? il}) async {
      await tester.pumpWidget(const SizedBox());
      await f.apre(tester, dove, giornoDiOggi: il);
    }

    Iterable<String> ricordati(Fuori f) => [
      for (final chiave in f.deposito.voci.keys)
        if (chiave.contains('/scontrino/')) chiave.split('/').last,
    ];

    testWidgets('E2: la scheda di uno scontrino già visto si apre lo stesso', (tester) async {
      final f = await apre(tester, confermato('tecnomat', {'transazione': 'AUT 123456'}));
      f.server.guasto = (0, '');
      await riapre(tester, f, '$qui/cassa');
      expect(find.text('0412-0087'), findsOneWidget);
      expect(find.text('AUT 123456'), findsOneWidget);
      expect(find.text('99ABC012345'), findsOneWidget);
      await riapre(tester, f, '$qui/spesa');
      expect(find.text('Il Raspberry non risponde: questi sono gli ultimi dati visti'), findsOneWidget);
      expect(pulsante('Mostra alla cassa'), findsOneWidget);
    });

    testWidgets('si tengono solo quelli che possono servire: confermati, e finché si possono rendere', (tester) async {
      final f = Fuori()..metti(confermato());
      f.metti(tecnomat('da-confermare'));
      f.metti(confermato('senza-limite', {'giorni_reso': null, 'reso_entro': null}));
      for (final id in ['tecnomat', 'da-confermare', 'senza-limite']) {
        await riapre(tester, f, '/scontrino/$id');
      }
      expect(ricordati(f), unorderedEquals(['tecnomat', 'senza-limite']));
      // un mese dopo, aprendone un altro, quello che non si può più rendere se ne va
      f.metti(confermato('nuovo', {'reso_entro': '2027-03-18'}));
      await riapre(tester, f, '/scontrino/nuovo/spesa', il: DateTime(2027, 2, 16));
      expect(ricordati(f), unorderedEquals(['senza-limite', 'nuovo']));
    });

    testWidgets('uno che il server non ha più non si mostra, e non torna', (tester) async {
      final f = await apre(tester, confermato());
      f.server.scontrini.clear();
      await riapre(tester, f, '$qui/spesa');
      expect(find.text('Lo scontrino non arriva'), findsOneWidget);
      expect(ricordati(f), isEmpty);
    });
  });

  group('E3 e E4: «Ho reso qualcosa»', () {
    testWidgets('si scelgono gli articoli e quanti pezzi, e nasce una spesa negativa', (tester) async {
      final f = await apre(tester, confermato());
      await rendeAMano(tester);
      expect(find.text('Che cosa hai reso?'), findsOneWidget);
      expect(tester.widget<Pulsante>(pulsante('Scegli gli articoli')).onTap, isNull);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
      final corpo = f.server.corpi.last;
      expect(corpo['righe'], [
        {'riga': 2, 'quantita': 1000},
      ]);
      expect((corpo['importo'], corpo['data']), (2200, '2027-01-16'));
      final rimborso = f.server.spese.values.last;
      expect((rimborso['importo'], rimborso['rimborso_di'], rimborso['progetto']), (-2200, 'spesa-tecnomat', 'bagno'));

      expect(find.text('€\u00A062,30'), findsOneWidget);
      // La storia: comprato e reso, e insieme fanno quello che è costato
      expect(find.text('84,30'), findsOneWidget);
      expect(find.text('−22,00'), findsOneWidget);
      expect(find.text('Ti restano 5 articoli'), findsOneWidget);
      expect(find.text('Reso il 16 gennaio'), findsNWidgets(2), reason: 'nella storia, e sopra il suo articolo');
      expect(find.text('Resi €\u00A022,00. Bagno scende a €\u00A01.392,60'), findsOneWidget);
      final riga = tester.widget<Text>(find.text('Profilo acciaio 2,7 m'));
      expect(riga.style!.decoration, TextDecoration.lineThrough);
    });

    testWidgets("l'importo proposto si può correggere, e cambiando gli articoli torna quello dei prezzi", (
      tester,
    ) async {
      final f = await apre(tester, confermato());
      await rendeAMano(tester);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      await tocca(tester, find.text('Ti hanno reso un altro importo?'));
      await tester.enterText(find.byType(TextField), '20');
      await tocca(tester, find.text('Fatto'));
      expect(pulsante('Segna il rimborso di €\u00A020,00'), findsOneWidget);
      expect(find.text('Dai prezzi sarebbero €\u00A022,00. Correggi'), findsOneWidget);
      await tocca(tester, find.text('Secchio 12 l'));
      expect(pulsante('Segna il rimborso di €\u00A026,90'), findsOneWidget);
      await tocca(tester, find.text('Secchio 12 l'));
      await tocca(tester, find.text('Ti hanno reso un altro importo?'));
      await tester.enterText(find.byType(TextField), '20');
      await tocca(tester, find.text('Fatto'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A020,00'));
      expect(f.server.spese.values.last['importo'], -2000);
    });

    testWidgets('più di quello che è costata no', (tester) async {
      final f = await apre(tester, confermato());
      await rendeAMano(tester);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      await tocca(tester, find.text('Ti hanno reso un altro importo?'));
      await tester.enterText(find.byType(TextField), '100');
      await tocca(tester, find.text('Fatto'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A0100,00'));
      expect(find.textContaining('Al massimo €\u00A084,30'), findsOneWidget);
      expect(f.server.corpi, isEmpty);
    });

    testWidgets('di un articolo diviso tra due progetti nasce un rimborso per spesa', (tester) async {
      final f = await apre(tester, diviso());
      expect(find.text('Garage'), findsNWidgets(2), reason: 'ogni articolo dice dov\'è');
      await rendeAMano(tester);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      await tocca(tester, find.text('Crocette 2 mm'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A025,20'));
      final rimborsi = {
        for (final s in f.server.spese.values)
          if (s['rimborso_di'] != null) s['progetto']: s['importo'],
      };
      expect(rimborsi, {'bagno': -320, 'garage': -2200});
      expect(find.text('−25,20'), findsOneWidget, reason: 'i rimborsi sono due, ma il reso è uno');
      await tocca(tester, ilReso);
      await tocca(tester, pulsante('Togli il reso'));
      await tocca(tester, pulsante('Toglilo'));
      expect(f.server.spese.values.where((s) => s['rimborso_di'] != null), isEmpty);
    });

    testWidgets('se il server non risponde la scelta resta, e riprovando il rimborso è sempre lo stesso', (
      tester,
    ) async {
      final f = await apre(tester, confermato());
      await rendeAMano(tester);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      f.server.guasto = (500, 'Il Raspberry ha un problema. Riprova tra poco.');
      await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
      expect(find.text('Il Raspberry ha un problema. Riprova tra poco.'), findsOneWidget);
      f.server.guasto = null;
      await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
      final prima = f.server.richieste.last;
      expect(prima, startsWith('PUT /scontrini/tecnomat/rimborsi/'));
      expect(f.server.spese.values.where((s) => s['rimborso_di'] != null), hasLength(1));
    });

    testWidgets('ci si può ripensare: «Annulla» torna com\'era', (tester) async {
      final f = await apre(tester, confermato());
      await rendeAMano(tester);
      await tocca(tester, find.text('Profilo acciaio 2,7 m'));
      await tocca(tester, pulsante('Annulla'));
      expect(find.text('Sei articoli'), findsOneWidget);
      expect(f.server.corpi, isEmpty);
    });

    testWidgets('senza articoli si dice solo quanto è tornato indietro', (tester) async {
      final f = await apre(tester, confermato('tecnomat', {'articoli': <Json>[]}));
      await tocca(tester, pulsante('Ho reso qualcosa'));
      await tocca(tester, pulsante("Non ce l'ho, scrivo l'importo"));
      await tester.enterText(find.byType(TextField), '12,50');
      await tocca(tester, find.text('Fatto'));
      expect(f.server.corpi.last['righe'], isEmpty);
      expect(f.server.corpi.last['importo'], 1250);
      expect(find.text('€\u00A071,80'), findsOneWidget);
    });
  });

  testWidgets('E5: rendendo di nuovo si scelgono solo i pezzi non ancora resi', (tester) async {
    final f = await apre(tester, confermato());
    await rendeAMano(tester);
    await tocca(tester, find.text('Silicone sanitario (2)'));
    await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in meno')));
    await tocca(tester, find.text('Profilo acciaio 2,7 m'));
    await tocca(tester, pulsante('Segna il rimborso di €\u00A028,45'));

    await rendeAMano(tester);
    await tocca(tester, find.text('Profilo acciaio 2,7 m'));
    expect(pulsante('Scegli gli articoli'), findsOneWidget, reason: 'è già tornato');
    await tocca(tester, find.text('Silicone sanitario (2)'));
    expect(find.text('Quanti, di 1'), findsNothing, reason: 'ne resta uno solo');
    await tocca(tester, pulsante('Segna il rimborso di €\u00A06,45'));
    expect(f.server.corpi.last['righe'], [
      {'riga': 3, 'quantita': 1000},
    ]);
    expect(find.text('€\u00A049,40'), findsOneWidget);
  });

  testWidgets('la riga di uno sconto non si rende', (tester) async {
    final f = confermato();
    (f['articoli'] as List<dynamic>).add({...articolo(7, 'Buono sconto', -500), 'spesa': 'spesa-tecnomat'});
    await apre(tester, f);
    await rendeAMano(tester);
    await tocca(tester, find.text('Buono sconto'));
    expect(pulsante('Scegli gli articoli'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Buono sconto')).style!.decoration, isNull, reason: 'non è nemmeno già resa');
  });

  testWidgets('reso tutto, resta solo la scheda per la cassa', (tester) async {
    await apre(tester, confermato());
    await rendeAMano(tester);
    for (final a in [
      'Colla piastrelle C2, 25 kg (2)',
      'Profilo acciaio 2,7 m',
      'Silicone sanitario (2)',
      'Fugante grigio, 5 kg',
      'Secchio 12 l',
      'Crocette 2 mm',
    ]) {
      await tocca(tester, find.text(a));
    }
    await tocca(tester, pulsante('Segna il rimborso di €\u00A084,30'));
    expect(find.text('Hai reso tutto'), findsOneWidget);
    expect(pulsante('Ho reso qualcosa'), findsNothing);
    expect(pulsante('Mostra alla cassa'), findsOneWidget);
  });

  testWidgets('E6: «Lascia stare» non lo ricorda più, gli articoli restano, e ci si può ripensare', (tester) async {
    final f = await apre(tester, confermato());
    await tocca(tester, find.textContaining('Lascia stare', findRichText: true));
    expect(f.server.scontrini['tecnomat']!['reso_chiuso'], isTrue);
    expect(find.textContaining('Non te lo ricordo più', findRichText: true), findsOneWidget);
    expect(find.text('Sei articoli'), findsOneWidget);
    expect(pulsante('Ho reso qualcosa'), findsOneWidget);
    await tocca(tester, find.textContaining('Ricordamelo', findRichText: true));
    expect(f.server.scontrini['tecnomat']!['reso_chiuso'], isFalse);
  });

  testWidgets('E7: togliendo un reso gli articoli tornano tra quelli che restano', (tester) async {
    final f = await apre(tester, confermato());
    await rendeAMano(tester);
    await tocca(tester, find.text('Profilo acciaio 2,7 m'));
    await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
    await tocca(tester, ilReso);
    expect(pulsante('Vedi lo scontrino del reso'), findsNothing, reason: 'segnato a mano, non c\'è');
    await tocca(tester, pulsante('Togli il reso'));
    expect(find.text('Togli questo reso?'), findsOneWidget);
    await tocca(tester, pulsante('Lascialo'));
    expect(f.server.spese, hasLength(2));
    await tocca(tester, ilReso);
    await tocca(tester, pulsante('Togli il reso'));
    await tocca(tester, pulsante('Toglilo'));
    expect(f.server.spese.keys, ['spesa-tecnomat']);
    expect(find.text('€\u00A084,30'), findsOneWidget);
    expect(find.text('Comprato il 16 gennaio'), findsNothing, reason: 'senza resi non c\'è niente da raccontare');
    expect(find.text('Sei articoli'), findsOneWidget);
    await rendeAMano(tester);
    await tocca(tester, find.text('Profilo acciaio 2,7 m'));
    expect(pulsante('Segna il rimborso di €\u00A022,00'), findsOneWidget);
  });

  testWidgets('E17: ogni reso ha i suoi articoli, e di uno reso a metà si vede quanto resta', (tester) async {
    await apre(tester, confermato());
    for (final (articolo, rimborso) in const [('Profilo acciaio 2,7 m', '22,00'), ('Silicone sanitario (2)', '6,45')]) {
      await rendeAMano(tester);
      await tocca(tester, find.text(articolo));
      if (articolo.startsWith('Silicone')) await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in meno')));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A0$rimborso'));
    }
    expect(find.text('€\u00A055,85'), findsOneWidget);
    expect(ilReso, findsNWidgets(2));
    expect(find.text('Ti restano 5 articoli'), findsOneWidget, reason: 'anche l\'altro silicone');
    expect(find.text('Puoi rendere il resto fino al'), findsOneWidget);
    final stili = [for (final t in tester.widgetList<Text>(find.text('Silicone sanitario'))) t.style!.decoration];
    expect(stili, [null, TextDecoration.lineThrough]);
    expect(find.text('6,45'), findsNWidgets(2), reason: 'dei 12,90 metà resta e metà è tornata');
  });

  testWidgets('E16: fotografando il reso da qui, lo scontrino originale si sa già', (tester) async {
    final f = await apre(tester, confermato());
    f.scelte.add(fotoScelta());
    await tocca(tester, pulsante('Ho reso qualcosa'));
    await tocca(tester, pulsante('Fotografa lo scontrino del reso'));
    expect(f.aperte, ['fotocamera'], reason: 'nello stesso tocco, se no iPhone non la apre');
    expect(indirizzoDi(tester), '/scatta');
    expect(find.text('Scontrino del reso'), findsOneWidget);
    expect(find.text('Progetto'), findsNothing, reason: 'è quello dello scontrino originale');
    await tocca(tester, pulsante('Va bene'));
    expect(f.server.corpi.first, containsPair('originale', 'tecnomat'));
  });

  testWidgets('dalla Spesa si va alla foto, al progetto e a correggere', (tester) async {
    await apre(tester, confermato());
    await tocca(tester, find.text('Foto dello scontrino'));
    expect(indirizzoDi(tester), '$qui/foto');
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, find.bySemanticsLabel('Correggi'));
    expect(indirizzoDi(tester), qui);
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    await tocca(tester, find.text('Bagno'));
    expect(indirizzoDi(tester), '/progetti/bagno');
  });

  testWidgets('la foto si ingrandisce con due tocchi, e altri due la rimettono a posto', (tester) async {
    await apre(tester, confermato(), indirizzo: '$qui/foto');
    await conLeFoto(tester);
    double scala() => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value
        .getMaxScaleOnAxis();
    Future<void> dueTocchi() async {
      await tester.tapAt(const Offset(200, 300));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(const Offset(200, 300));
      await assesta(tester);
    }

    expect(scala(), 1);
    await dueTocchi();
    expect(scala(), 2.5);
    await dueTocchi();
    expect(scala(), 1);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    for (final indirizzo in ['$qui/spesa', '$qui/cassa', '$qui/foto']) {
      await apre(tester, diviso(), indirizzo: indirizzo);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline), reason: indirizzo);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: indirizzo);
      await tester.pumpWidget(const SizedBox());
    }
    await apre(tester, confermato());
    await rendeAMano(tester);
    await tocca(tester, find.text('Silicone sanitario (2)'));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });

  testWidgets('aperta da sola, «indietro» porta al mese', (tester) async {
    await apre(tester, confermato());
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    expect(find.byType(MesePage), findsOneWidget);
  });
}
