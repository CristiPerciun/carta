// «Sistema il taglio»: i quattro angoli dello scontrino sulla foto intera, messi a mano.
import 'dart:async';
import 'dart:math';

import 'package:carta/comune/file.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/ritaglio.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/scontrini/scatta_page.dart';
import 'package:carta/scontrini/scatto.dart';
import 'package:carta/scontrini/taglio_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

const telefono = Size(390, 844);

const angoliDetti = [
  'Angolo in alto a sinistra',
  'Angolo in alto a destra',
  'Angolo in basso a destra',
  'Angolo in basso a sinistra',
];

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);
Finder angolo(int quale) => find.bySemanticsLabel(angoliDetti[quale]);

/// La lente ha dentro la stessa foto, più grande e senza nome.
final lente = find.byWidgetPredicate((w) => w is Image && w.semanticLabel == null && w.fit == BoxFit.fill);

/// Il primo pezzo com'è adesso.
FileScelto pezzo(ProviderContainer c, [int quale = 0]) => c.read(scattoProvider).pezzi[quale].file;

/// Dove si vedono gli angoli, in frazioni della foto.
List<Offset> dove(WidgetTester tester) {
  final foto = tester.getRect(find.bySemanticsLabel('La foto intera'));
  return [
    for (var i = 0; i < 4; i++) (tester.getCenter(angolo(i)) - foto.topLeft).scale(1 / foto.width, 1 / foto.height),
  ];
}

Matcher vicino(Offset dove) =>
    isA<Offset>().having((o) => o.dx, 'x', closeTo(dove.dx, .001)).having((o) => o.dy, 'y', closeTo(dove.dy, .001));

/// Dal Mese: si scatta [foto], e si va a sistemarne il taglio.
Future<(Fuori, ProviderContainer)> sistema(
  WidgetTester tester, {
  FileScelto? foto,
  Size? grandezza = telefono,
  FintaSessione? sessione,
}) async {
  if (grandezza != null) schermo(tester, grandezza);
  final f = Fuori()..scelte.add(foto ?? fotoScelta());
  final c = await f.apre(tester, '/', sessione: sessione);
  await tocca(tester, find.text('Scatta'));
  await tocca(tester, find.text('Sistema il taglio'));
  await conLeFoto(tester);
  expect(find.byType(TaglioPage), findsOneWidget);
  return (f, c);
}

void main() {
  setUpAll(preparaFoto);

  group('ci sta tutto:', () {
    Future<void> prova(WidgetTester tester, String misura) async {
      await sistema(tester, grandezza: null);
      expect(pulsante('Tutta la foto'), findsOneWidget);
      expect(pulsante('Fatto'), findsOneWidget);
      final schermo = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
      for (var i = 0; i < 4; i++) {
        final zona = tester.getRect(angolo(i));
        expect(zona.shortestSide, greaterThanOrEqualTo(44), reason: angoliDetti[i]);
        expect(schermo.expandToInclude(zona), schermo, reason: '${angoliDetti[i]} esce dallo schermo');
      }
      expect(tester.getSize(find.bySemanticsLabel('La foto intera')).longestSide, greaterThan(180));
      await foto(tester, 'taglio/01 aperta $misura');
      for (final (i, verso) in const [(0, Offset(-14, 20)), (2, Offset(12, 14))]) {
        final dito = await tester.startGesture(tester.getCenter(angolo(i)));
        await dito.moveBy(verso);
        await conLeFoto(tester);
        expect(lente, findsOneWidget);
        final dentro = tester.getRect(find.ancestor(of: lente, matching: find.byType(Container)).first);
        expect(schermo.expandToInclude(dentro), schermo, reason: 'la lente esce dallo schermo');
        expect((dentro.center - tester.getCenter(angolo(i))).distance, greaterThan(90), reason: 'la copre il dito');
        await foto(tester, 'taglio/0${i + 2} ${angoliDetti[i]} $misura');
        await dito.up();
        await assesta(tester);
        expect(lente, findsNothing);
      }
      await tocca(tester, pulsante('Tutta la foto'));
      await foto(tester, 'taglio/05 tutta la foto $misura');
    }

    inOgniMisura('R21: la foto intera, i quattro angoli e la lente', prova);

    // Il telefono di lato: la foto da una parte, il resto dall'altra
    for (final (misura, grandezza, scritte) in const [
      ('844x390', Size(844, 390), 1.0),
      ('667x375', Size(667, 375), 1.0),
      ('568x320', Size(568, 320), 1.0),
      ('844x390 grande', Size(844, 390), 1.5),
      ('568x320 grande', Size(568, 320), 1.5),
    ]) {
      testWidgets('R21: di lato, $misura', (tester) async {
        schermo(tester, grandezza, scritte: scritte);
        await prova(tester, misura);
      });
    }
  });

  group('R21: gli angoli', () {
    testWidgets('si trascinano, e «Fatto» taglia lì dove li si è messi', (tester) async {
      final (_, c) = await sistema(tester, foto: fotoTagliata(EsitoTaglio.forse));
      for (final (i, p) in angoliVeri.punti.indexed) {
        expect(dove(tester)[i], vicino(p), reason: angoliDetti[i]);
      }
      final foto = tester.getSize(find.bySemanticsLabel('La foto intera'));
      await tester.timedDrag(angolo(1), const Offset(30, -12), const Duration(milliseconds: 200));
      await assesta(tester);
      final atteso = angoliVeri.punti[1] + Offset(30 / foto.width, -12 / foto.height);
      expect(dove(tester)[1], vicino(atteso));
      await tocca(tester, pulsante('Fatto'));
      expect(find.byType(TaglioPage), findsNothing);
      expect(indirizzoDi(tester), '/scatta');
      final taglio = pezzo(c).taglio!;
      expect(taglio.esito, EsitoTaglio.aMano);
      expect(taglio.angoli.punti[1], vicino(atteso));
      expect(
        [
          for (final i in [0, 2, 3]) taglio.angoli.punti[i],
        ],
        [
          for (final i in [0, 2, 3]) angoliVeri.punti[i],
        ],
      );
      expect(find.text('Si legge tutto? Se è lungo, aggiungi un pezzo'), findsOneWidget, reason: 'ora è a posto');
    });

    testWidgets('si prendono anche da accanto, senza saltare sotto il dito', (tester) async {
      await sistema(tester);
      for (var i = 0; i < 4; i++) {
        for (final accanto in const [Offset(24, 0), Offset(-24, 0), Offset(0, 24), Offset(0, -24)]) {
          final prima = tester.getCenter(angolo(i));
          final dito = await tester.startGesture(prima + accanto);
          await tester.pump();
          expect(tester.getCenter(angolo(i)), prima);
          await dito.moveBy(const Offset(6, 5));
          await tester.pump();
          expect((tester.getCenter(angolo(i)) - prima - const Offset(6, 5)).distance, lessThan(.01));
          await dito.moveBy(const Offset(-6, -5));
          await dito.up();
          await assesta(tester);
        }
      }
      // In mezzo non c'è niente da prendere
      final prima = dove(tester);
      await tester.dragFrom(tester.getCenter(find.bySemanticsLabel('La foto intera')), const Offset(40, 40));
      await assesta(tester);
      expect(dove(tester), prima);
      expect(lente, findsNothing);
    });

    testWidgets('sul bordo della foto si prendono, e più in là non vanno', (tester) async {
      final (_, c) = await sistema(tester, foto: fotoTagliata(EsitoTaglio.intera));
      expect(dove(tester), [for (final p in Angoli.interi.punti) vicino(p)]);
      final foto = tester.getRect(find.bySemanticsLabel('La foto intera'));
      expect(foto.left, greaterThan(24), reason: 'al margine dello schermo iPhone torna indietro');
      for (final (i, fuori) in const [Offset(-15, -15), Offset(15, -15), Offset(15, 15), Offset(-15, 15)].indexed) {
        final dito = await tester.startGesture(tester.getCenter(angolo(i)) + fuori);
        await dito.moveBy(fuori * 4);
        await tester.pump();
        expect(dove(tester)[i], vicino(Angoli.interi.punti[i]), reason: '${angoliDetti[i]} è già in fondo');
        await dito.moveBy(fuori * -6);
        await dito.up();
        await assesta(tester);
      }
      final dentro = Offset(30 / foto.width, 30 / foto.height);
      await tocca(tester, pulsante('Fatto'));
      expect(pezzo(c).taglio!.angoli.punti, [
        vicino(dentro),
        vicino(Offset(1 - dentro.dx, dentro.dy)),
        vicino(Offset(1 - dentro.dx, 1 - dentro.dy)),
        vicino(Offset(dentro.dx, 1 - dentro.dy)),
      ]);
    });

    testWidgets('uno che è fuori dalla foto si prende sul bordo, e se non lo si tocca resta dov\'è', (tester) async {
      final fuori = angoliVeri.con(2, const Offset(.8, 1.06)).con(3, const Offset(-.04, 1.03));
      final (_, c) = await sistema(tester, foto: fotoTagliata(EsitoTaglio.alBordo, angoli: fuori));
      expect(dove(tester)[2], vicino(const Offset(.8, 1)));
      expect(dove(tester)[3], vicino(const Offset(0, 1)));
      await tester.timedDrag(angolo(2), const Offset(0, -20), const Duration(milliseconds: 100));
      await assesta(tester);
      expect(dove(tester)[2].dy, lessThan(.97));
      await tocca(tester, pulsante('Fatto'));
      final punti = pezzo(c).taglio!.angoli.punti;
      expect(punti[2].dy, lessThan(.97));
      expect(punti[3], const Offset(-.04, 1.03));
    });

    testWidgets('«Tutta la foto» li porta negli angoli della foto', (tester) async {
      final (_, c) = await sistema(tester);
      await tocca(tester, pulsante('Tutta la foto'));
      expect(dove(tester), [for (final p in Angoli.interi.punti) vicino(p)]);
      await tocca(tester, pulsante('Fatto'));
      expect((pezzo(c).taglio!.angoli, pezzo(c).taglio!.esito), (Angoli.interi, EsitoTaglio.aMano));
    });

    testWidgets('sul computer si spostano con le frecce, Invio finisce ed Esc lascia tutto com\'era', (tester) async {
      sulComputer();
      try {
        final (_, c) = await sistema(tester, grandezza: const Size(1280, 800));
        expect(find.textContaining('o spostali con le frecce'), findsOneWidget);
        // Si arriva a tutti e quattro senza il mouse
        final visti = <String>{};
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final nodo = FocusManager.instance.primaryFocus!.debugLabel;
          if (angoliDetti.any((a) => 'Angolo $nodo' == a)) visti.add('Angolo $nodo');
        }
        expect(visti, angoliDetti.toSet());

        while (FocusManager.instance.primaryFocus!.debugLabel != 'in basso a destra') {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        final prima = tester.getCenter(angolo(2));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        expect((tester.getCenter(angolo(2)) - prima - const Offset(2, -1)).distance, lessThan(.01));
        expect(lente, findsOneWidget, reason: 'si vede dove va');
        await conLeFoto(tester);
        await foto(tester, 'taglio/06 con le frecce 1280x800');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect((tester.getCenter(angolo(2)) - prima - const Offset(-8, -1)).distance, lessThan(.01));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(lente, findsNothing);

        final com = pezzo(c);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await assesta(tester);
        expect(indirizzoDi(tester), '/scatta');
        expect(pezzo(c), same(com));
        await tocca(tester, find.text('Sistema il taglio'));
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await assesta(tester);
        expect(indirizzoDi(tester), '/scatta');
        expect(pezzo(c).taglio!.esito, EsitoTaglio.aMano);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('dovunque li si porti restano nella foto, non si incrociano e non si stringono troppo', () {
      final caso = Random(21);
      for (var volta = 0; volta < 300; volta++) {
        final forma = .5 + caso.nextDouble() * 1.5;
        var angoli = volta.isEven ? Angoli.interi : angoliVeri;
        for (var passo = 0; passo < 40; passo++) {
          final quale = caso.nextInt(4), prima = angoli;
          final verso = Offset(caso.nextDouble() * 1.6 - .3, caso.nextDouble() * 1.6 - .3);
          angoli = spostaAngolo(angoli, quale, verso, forma);
          final perche = 'volta $volta, passo $passo: $prima';
          for (final (i, p) in angoli.punti.indexed) {
            if (i != quale) expect(p, prima.punti[i], reason: perche);
            expect(p.dx, inInclusiveRange(0, 1), reason: perche);
            expect(p.dy, inInclusiveRange(0, 1), reason: perche);
          }
          final punti = angoli.su(forma, 1);
          for (var i = 0; i < 4; i++) {
            final a = punti[i], b = punti[(i + 1) % 4], c = punti[(i + 2) % 4];
            final gira = (b - a).dx * (c - b).dy - (b - a).dy * (c - b).dx;
            expect(gira, greaterThan(0), reason: 'un incrocio, $perche');
            expect((b - a).distance, greaterThan(.0249), reason: 'un lato minuscolo, $perche');
          }
        }
      }
    });

    test('uno scontrino già stretto non salta quando lo si tocca, e si può solo allargare', () {
      const stretto = Angoli([Offset(.48, .1), Offset(.52, .1), Offset(.52, .9), Offset(.48, .9)]);
      expect(spostaAngolo(stretto, 1, const Offset(.52, .1), .75).punti[1], vicino(const Offset(.52, .1)));
      expect(spostaAngolo(stretto, 1, const Offset(.40, .1), .75).punti[1], vicino(const Offset(.52, .1)));
      for (final dove in const [Offset(.60, .1), Offset(.60, .02), Offset(1, 0)]) {
        expect(spostaAngolo(stretto, 1, dove, .75).punti[1], vicino(dove));
      }
    });
  });

  group('R21: si esce senza cambiare niente', () {
    testWidgets('con la crocetta, anche dopo aver spostato un angolo', (tester) async {
      final (_, c) = await sistema(tester);
      final prima = pezzo(c);
      await tester.timedDrag(angolo(0), const Offset(20, 30), const Duration(milliseconds: 100));
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(TaglioPage), findsNothing);
      expect(find.text('Butti via la foto?'), findsNothing);
      expect(pezzo(c), same(prima));
    });

    testWidgets('con «indietro» e «avanti» del browser non si chiede niente; uscendo da «Scatta» sì', (tester) async {
      final storia = Storia(tester);
      final (_, c) = await sistema(tester);
      final prima = pezzo(c);
      expect(storia.voci, ['/', '/scatta', '[/scatta/taglio]']);
      await storia.vai(-1);
      expect(storia.voci, ['/', '[/scatta]', '/scatta/taglio']);
      expect(find.byType(TaglioPage), findsNothing);
      expect(find.text('Butti via la foto?'), findsNothing);
      expect(find.bySemanticsLabel('La foto dello scontrino'), findsOneWidget);
      await storia.vai(1);
      expect(find.text('Butti via la foto?'), findsNothing);
      expect(find.byType(TaglioPage), findsOneWidget);
      await storia.vai(-1);
      expect(find.byType(TaglioPage), findsNothing);
      expect(pezzo(c), same(prima));

      await storia.vai(-1);
      expect(find.text('Butti via la foto?'), findsOneWidget);
      await tocca(tester, pulsante('Tienila'));
      expect(find.byType(ScattaPage), findsOneWidget);
      expect(pezzo(c), same(prima));
      await storia.vai(-1);
      await tocca(tester, pulsante('Butta via'));
      expect(find.byType(MesePage), findsOneWidget);
      expect(c.read(scattoProvider).pezzi, isEmpty);
    });

    testWidgets('anche se il browser dice solo l\'indirizzo', (tester) async {
      final (_, c) = await sistema(tester);
      await indietroDelBrowser(tester, '/scatta');
      expect(find.text('Butti via la foto?'), findsNothing);
      expect(indirizzoDi(tester), '/scatta');
      expect(c.read(scattoProvider).pezzi, hasLength(1));
    });

    testWidgets('due passi indietro lasciano anche «Scatta», e allora si chiede', (tester) async {
      final storia = Storia(tester);
      final (_, c) = await sistema(tester);
      await storia.vai(-2);
      expect(find.text('Butti via la foto?'), findsOneWidget);
      await tocca(tester, pulsante('Tienila'));
      expect(find.byType(TaglioPage), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(indirizzoDi(tester), '/scatta');
      expect(find.text('Butti via la foto?'), findsNothing);
      expect(c.read(scattoProvider).pezzi, hasLength(1));
    });

    testWidgets('chiusa da qui, con «indietro» non si riapre: si lascia «Scatta»', (tester) async {
      final storia = Storia(tester);
      final (_, c) = await sistema(tester);
      await tocca(tester, pulsante('Fatto'));
      expect(storia.voci, ['/', '/scatta', '[/scatta]']);
      await storia.vai(-1);
      expect(find.byType(TaglioPage), findsNothing);
      expect(find.text('Butti via la foto?'), findsOneWidget);
      await tocca(tester, pulsante('Butta via'));
      expect(c.read(scattoProvider).pezzi, isEmpty);
      expect(find.byType(MesePage), findsOneWidget, reason: 'non una «Scatta» vuota');
    });
  });

  testWidgets('R21: aperta senza una foto torna a «Scatta»', (tester) async {
    schermo(tester, telefono);
    final storia = Storia(tester);
    await Fuori().apre(tester, '/scatta/taglio');
    expect(find.byType(TaglioPage), findsNothing);
    expect(indirizzoDi(tester), '/scatta');
    expect(find.textContaining('Inquadralo tutto'), findsOneWidget);
    expect(storia.voci, ['[/scatta]']);
  });

  testWidgets('R21: anche con «avanti» del browser, se la foto si è buttata via', (tester) async {
    final storia = Storia(tester);
    await sistema(tester);
    await storia.vai(-1);
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, pulsante('Butta via'));
    expect(storia.voci, ['/', '[/]', '/scatta/taglio']);
    await storia.vai(1);
    expect(find.byType(TaglioPage), findsNothing);
    expect(storia.voci, ['/', '/', '[/scatta]']);
    expect(find.textContaining('Inquadralo tutto'), findsOneWidget);
  });

  testWidgets('A5: se la sessione scade si ritrova la foto da sistemare', (tester) async {
    final sessione = FintaSessione(Future.value(io));
    final (_, c) = await sistema(tester, sessione: sessione);
    sessione.scade();
    await assesta(tester);
    expect(find.text('Butti via la foto?'), findsNothing);
    unawaited(sessione.entra('prova@casa.test', 'inventata'));
    await tester.pump(const Duration(milliseconds: 300));
    await assesta(tester);
    expect(find.byType(TaglioPage), findsOneWidget);
    await tocca(tester, pulsante('Fatto'));
    expect(indirizzoDi(tester), '/scatta');
    expect(pezzo(c).taglio!.esito, EsitoTaglio.aMano);
  });

  group('R21: mentre si taglia', () {
    testWidgets('lo si dice, e «Va bene» aspetta', (tester) async {
      final arriva = Completer<FileScelto>();
      final (_, c) = await sistema(tester, foto: fotoTagliata(EsitoTaglio.forse, rifai: (_) => arriva.future));
      await tocca(tester, pulsante('Fatto'));
      expect(find.text('Preparo la foto…'), findsOneWidget);
      expect(tester.widget<Pulsante>(pulsante('Va bene')).onTap, isNull);
      await tocca(tester, find.text('Sistema il taglio'));
      expect(find.byType(TaglioPage), findsNothing, reason: 'una cosa alla volta');
      final nuova = fotoTagliata(EsitoTaglio.aMano);
      arriva.complete(nuova);
      await assesta(tester);
      expect(pezzo(c), same(nuova));
      expect(find.text('Preparo la foto…'), findsNothing);
      expect(tester.widget<Pulsante>(pulsante('Va bene')).onTap, isNotNull);
    });

    testWidgets('se non riesce si legge perché, e resta la foto di prima', (tester) async {
      for (final (errore, frase) in <(Object, String)>[
        (
          const ErroreFile('Non riesco più ad aprire questa foto: rifalla.'),
          'Non riesco più ad aprire questa foto: rifalla.',
        ),
        (StateError('boh'), 'Non riesco a tagliare la foto. Riprova.'),
      ]) {
        final (_, c) = await sistema(tester, foto: fotoTagliata(EsitoTaglio.bene, rifai: (_) async => throw errore));
        final prima = pezzo(c);
        await tocca(tester, pulsante('Fatto'));
        expect(find.text(frase), findsOneWidget);
        expect(pezzo(c), same(prima));
        expect(tester.widget<Pulsante>(pulsante('Va bene')).onTap, isNotNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('se intanto il pezzo si rifà o si toglie, quello che arriva si butta', (tester) async {
      final arrivi = <Completer<FileScelto>>[];
      Future<FileScelto> rifai(Angoli _) => (arrivi..add(Completer())).last.future;
      final (f, c) = await sistema(
        tester,
        foto: fotoTagliata(EsitoTaglio.bene, nome: 'uno', rifai: rifai),
      );
      List<String> nomi() => [for (final p in c.read(scattoProvider).pezzi) p.file.nome];
      await tocca(tester, pulsante('Fatto'));
      f.scelte.add(fotoTagliata(EsitoTaglio.bene, nome: 'uno bis', rifai: rifai));
      await tocca(tester, pulsante('Rifai'));
      expect(find.text('Preparo la foto…'), findsOneWidget, reason: 'il taglio di prima non è ancora finito');
      arrivi.last.complete(fotoTagliata(EsitoTaglio.aMano, nome: 'uno tagliato'));
      await assesta(tester);
      expect(nomi(), ['uno bis']);
      expect(find.text('Preparo la foto…'), findsNothing);

      f.scelte.add(fotoTagliata(EsitoTaglio.bene, nome: 'due', rifai: rifai));
      await tocca(tester, pulsante('Aggiungi un pezzo'));
      await tocca(tester, find.text('Sistema il taglio'));
      await tocca(tester, pulsante('Fatto'));
      await tocca(tester, find.text('Togli il pezzo 2'));
      arrivi.last.completeError(const ErroreFile('Non riesco più ad aprire questa foto: rifalla.'));
      await assesta(tester);
      expect(nomi(), ['uno bis']);
      expect(find.textContaining('Non riesco più'), findsNothing, reason: 'quella foto non c\'è più');
      expect(tester.widget<Pulsante>(pulsante('Va bene')).onTap, isNotNull);
    });
  });

  testWidgets('R21: di tanti pezzi si sistema quello che si guarda, e gli altri restano com\'erano', (tester) async {
    schermo(tester, telefono);
    final f = Fuori()..scelte.addAll([fotoScelta('uno'), fotoScelta('due'), fotoScelta('tre')]);
    final c = await f.apre(tester, '/');
    await tocca(tester, find.text('Scatta'));
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    await tocca(tester, find.bySemanticsLabel('Pezzo 2'));
    await tocca(tester, find.text('Sistema il taglio'));
    await tocca(tester, pulsante('Tutta la foto'));
    await tocca(tester, pulsante('Fatto'));
    expect(
      [for (var i = 0; i < 3; i++) pezzo(c, i).taglio!.esito],
      [EsitoTaglio.bene, EsitoTaglio.aMano, EsitoTaglio.bene],
    );
    expect([for (var i = 0; i < 3; i++) pezzo(c, i).nome], ['uno', 'due', 'tre']);
    expect(c.read(scattoProvider).scelto, 1);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    await sistema(tester);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    for (var i = 0; i < 4; i++) {
      expect(angolo(i), findsOneWidget);
    }
    semantica.dispose();
  });
}

/// La storia del browser: tiene quello che l'app ci scrive e, andando indietro o avanti, glielo ridà con il suo stato. È
/// quello che succede davvero con i tasti del browser e con il gesto di iPhone; [indietroDelBrowser] invece dice solo
/// l'indirizzo, come chi lo scrive a mano.
class Storia {
  Storia(this._tester) {
    final canale = _tester.binding.defaultBinaryMessenger;
    canale.setMockMethodCallHandler(SystemChannels.navigation, (chiamata) async {
      if (chiamata.method != 'routeInformationUpdated') return null;
      final dati = chiamata.arguments as Map<Object?, Object?>, voce = (dati['uri']! as String, dati['state']);
      if (dati['replace'] == true && _tutte.isNotEmpty) {
        _tutte[_qui] = voce;
      } else {
        _tutte
          ..length = min(_tutte.length, ++_qui)
          ..add(voce);
      }
      return null;
    });
    addTearDown(() => canale.setMockMethodCallHandler(SystemChannels.navigation, null));
  }

  final WidgetTester _tester;
  final _tutte = <(String, Object?)>[];
  int _qui = -1;

  /// Gli indirizzi, dal più vecchio; tra parentesi quello dove si è.
  List<String> get voci => [for (final (i, v) in _tutte.indexed) i == _qui ? '[${v.$1}]' : v.$1];

  Future<void> vai(int passi) async {
    _qui += passi;
    final (indirizzo, stato) = _tutte[_qui];
    await _tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': indirizzo, 'state': stato}),
      ),
      (_) {},
    );
    await assesta(_tester);
  }
}
