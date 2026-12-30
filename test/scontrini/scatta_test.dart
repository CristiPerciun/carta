import 'dart:async';

import 'package:carta/comune/file.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/ritaglio.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/mese/riquadri.dart';
import 'package:carta/scontrini/coda_foto.dart';
import 'package:carta/scontrini/scatta_page.dart';
import 'package:carta/scontrini/scatto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

const telefono = Size(390, 844);
const tuttoBene = 'Si legge tutto? Se è lungo, aggiungi un pezzo';

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);

/// Dal Mese, toccando «Scatta»: la fotocamera dà [foto].
Future<(Fuori, ProviderContainer)> scatta(WidgetTester tester, Object? foto, {Size grandezza = telefono}) async {
  schermo(tester, grandezza);
  final f = Fuori()..scelte.add(foto);
  final c = await f.apre(tester, '/');
  await tocca(tester, find.text('Scatta'));
  await conLeFoto(tester);
  return (f, c);
}

void main() {
  setUpAll(preparaFoto);

  group('ci sta tutto:', () {
    inOgniMisura('R1: niente foto, le due strade, e un errore', (tester, misura) async {
      final f = Fuori();
      await f.apre(tester, '/scatta');
      expect(find.text('Scegli un file'), findsOneWidget);
      expect(find.textContaining('la ricevuta della carta', findRichText: true), findsOneWidget);
      await foto(tester, 'scatta/01 senza foto $misura');
      f.scelte.add(const ErroreFile('Questo PDF pesa 14 MB, e se ne possono mandare al massimo 10.'));
      await tocca(tester, find.text('Scegli un file'));
      expect(find.textContaining('pesa 14 MB'), findsOneWidget);
      await foto(tester, 'scatta/02 non va $misura');
    });

    inOgniMisura('R2: una foto, e poi quattro pezzi', (tester, misura) async {
      final f = Fuori()..scelte.addAll([fotoScelta(), fotoScelta(), pdfScelto(), fotoScelta()]);
      await f.apre(tester, '/scatta');
      await tocca(tester, find.widgetWithText(Tessera, 'Scatta'));
      await conLeFoto(tester);
      expect(find.text(tuttoBene), findsOneWidget);
      await foto(tester, 'scatta/03 una foto $misura');
      for (var i = 0; i < 3; i++) {
        await tocca(tester, pulsante('Aggiungi un pezzo'));
      }
      await conLeFoto(tester);
      expect(find.text("4 pezzi, dall'alto in basso"), findsOneWidget);
      expect(pulsante('Aggiungi un pezzo'), findsNothing);
      await foto(tester, 'scatta/04 quattro pezzi $misura');
      final terzo = find.bySemanticsLabel('Pezzo 3');
      await tester.ensureVisible(terzo);
      await tester.pumpAndSettle();
      final dovera = tester.getRect(terzo);
      await tocca(tester, terzo);
      expect(find.text('fattura 12.pdf'), findsOneWidget);
      expect(tester.getRect(terzo), dovera, reason: 'la fila non scappa da sotto il dito');
      await foto(tester, 'scatta/05 un pdf $misura');
    });

    inOgniMisura('R20: un taglio da guardare, e poi quello di uno tra tanti', (tester, misura) async {
      final f = Fuori()
        ..scelte.addAll([
          for (final e in const [EsitoTaglio.forse, EsitoTaglio.alBordo, EsitoTaglio.intera]) fotoTagliata(e),
        ]);
      await f.apre(tester, '/scatta');
      await tocca(tester, find.widgetWithText(Tessera, 'Scatta'));
      await conLeFoto(tester);
      expect(find.text('Sistema il taglio').hitTestable(), findsOneWidget, reason: 'si vede senza scorrere');
      await foto(tester, 'scatta/08 da guardare $misura');
      await tocca(tester, pulsante('Aggiungi un pezzo'));
      await tocca(tester, pulsante('Aggiungi un pezzo'));
      await conLeFoto(tester);
      await foto(tester, 'scatta/09 tra tanti $misura');
    });
  });

  group('R20: sotto la foto si legge com\'è andata a tagliarla:', () {
    for (final (esito, frase) in const [
      (EsitoTaglio.bene, tuttoBene),
      (EsitoTaglio.aMano, tuttoBene),
      (EsitoTaglio.forse, 'Il taglio può essere sbagliato: controlla che ci sia tutto'),
      (EsitoTaglio.alBordo, 'Lo scontrino arriva al bordo della foto: può mancarne un pezzo'),
      (EsitoTaglio.intera, 'Non trovo i bordi dello scontrino: la foto resta intera'),
    ]) {
      testWidgets('${esito.name}, e si può salvare lo stesso', (tester) async {
        final (f, _) = await scatta(tester, fotoTagliata(esito));
        expect(find.text(frase), findsOneWidget);
        expect(find.text('Sistema il taglio'), findsOneWidget);
        await tocca(tester, pulsante('Va bene'));
        await assesta(tester);
        expect(find.byType(MesePage), findsOneWidget);
        expect(f.server.scontrini, hasLength(1));
      });
    }

    testWidgets('di tanti pezzi si dice quale; dove uno continua in un altro il bordo è normale', (tester) async {
      Angoli mossi(Map<int, Offset> quali) => quali.entries.fold(angoliVeri, (angoli, m) => angoli.con(m.key, m.value));
      FileScelto alBordo(Map<int, Offset> quali) => fotoTagliata(EsitoTaglio.alBordo, angoli: mossi(quali));
      const sopra = {0: Offset(.3, 0), 1: Offset(.8, -.03)}, sotto = {2: Offset(.7, 1), 3: Offset(.2, 1.04)};
      const aDestra = {1: Offset(1, .1), 2: Offset(1.02, .9)};

      final (f, _) = await scatta(tester, alBordo(sotto));
      expect(find.textContaining('può mancarne un pezzo'), findsOneWidget);
      Future<void> aggiungi(FileScelto foto) async {
        f.scelte.add(foto);
        await tocca(tester, pulsante('Aggiungi un pezzo'));
      }

      await aggiungi(alBordo({...sopra, ...sotto}));
      expect(find.text("2 pezzi, dall'alto in basso. Controlla il taglio del pezzo 2"), findsOneWidget);
      await aggiungi(alBordo(sopra));
      expect(find.text("3 pezzi, dall'alto in basso"), findsOneWidget, reason: 'il secondo continua nel terzo');
      await aggiungi(alBordo({...sopra, ...aDestra}));
      expect(find.text("4 pezzi, dall'alto in basso. Controlla il taglio del pezzo 4"), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Pezzo 1'));
      f.scelte.add(fotoTagliata(EsitoTaglio.intera));
      await tocca(tester, pulsante('Rifai'));
      expect(find.text("4 pezzi, dall'alto in basso. Controlla il taglio dei pezzi 1 e 4"), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Pezzo 2'));
      f.scelte.add(fotoTagliata(EsitoTaglio.forse));
      await tocca(tester, pulsante('Rifai'));
      expect(find.text("4 pezzi, dall'alto in basso. Controlla il taglio dei pezzi 1, 2 e 4"), findsOneWidget);
    });

    testWidgets('un PDF non si taglia', (tester) async {
      final (f, _) = await scatta(tester, pdfScelto());
      expect(find.text(tuttoBene), findsOneWidget);
      expect(find.text('Sistema il taglio'), findsNothing);
      f.scelte.add(fotoScelta());
      await tocca(tester, pulsante('Aggiungi un pezzo'));
      expect(find.text("2 pezzi, dall'alto in basso"), findsOneWidget);
      expect(find.text('Sistema il taglio'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Pezzo 1'));
      expect(find.text('Sistema il taglio'), findsNothing);
    });
  });

  testWidgets('R1: toccando «Scatta» la fotocamera si apre dentro il tocco, e sotto c\'è già la pagina', (
    tester,
  ) async {
    schermo(tester, telefono);
    final f = Fuori()..scelte.add(fotoScelta());
    await f.apre(tester, '/');
    await tester.tap(find.text('Scatta'));
    expect(f.aperte, ['fotocamera'], reason: 'prima di qualunque attesa: se no iPhone non la apre');
    await conLeFoto(tester);
    expect(indirizzoDi(tester), '/scatta');
    expect(find.bySemanticsLabel('La foto dello scontrino'), findsOneWidget);
  });

  testWidgets('R1: annullando la fotocamera restano le due strade, e da «Scegli un file» entra un PDF', (tester) async {
    final (f, _) = await scatta(tester, null);
    expect(find.textContaining('Inquadralo tutto'), findsOneWidget);
    expect(pulsante('Va bene'), findsNothing);
    f.scelte.add(pdfScelto());
    await tocca(tester, find.text('Scegli un file'));
    expect(f.aperte, ['fotocamera', 'file']);
    expect(find.text('fattura 12.pdf'), findsOneWidget);
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, pulsante('Butta via'));
    expect(find.byType(MesePage), findsOneWidget);
  });

  testWidgets('R2: «Rifai» prende il posto di quella che si guarda, e riapre la stessa cosa', (tester) async {
    final (f, c) = await scatta(tester, fotoScelta('uno'));
    List<String> nomi() => [for (final p in c.read(scattoProvider).pezzi) p.file.nome];
    f.scelte.add(fotoScelta('uno bis'));
    await tocca(tester, pulsante('Rifai'));
    expect(nomi(), ['uno bis']);
    f.scelte.addAll([fotoScelta('due'), fotoScelta('tre')]);
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    expect(nomi(), ['uno bis', 'due', 'tre']);
    await tocca(tester, find.bySemanticsLabel('Pezzo 2'));
    f.scelte.add(fotoScelta('due bis'));
    await tocca(tester, pulsante('Rifai'));
    expect(nomi(), ['uno bis', 'due bis', 'tre']);
    await tocca(tester, find.text('Togli il pezzo 2'));
    expect(nomi(), ['uno bis', 'tre']);
    expect(f.aperte.toSet(), {'fotocamera'});

    // annullando resta quella che c'era
    await tocca(tester, pulsante('Rifai'));
    expect(nomi(), ['uno bis', 'tre']);
  });

  testWidgets('R3: «Va bene» la mette al sicuro e in coda, con il progetto, e si torna al Mese', (tester) async {
    final (f, c) = await scatta(tester, fotoScelta());
    await tocca(tester, find.widgetWithText(Pillola, 'Bagno'));
    f.server.guasto = (0, '');
    await tocca(tester, pulsante('Va bene'));
    expect(find.byType(MesePage), findsOneWidget);
    expect(indirizzoDi(tester), '/');
    expect(find.text('Foto al sicuro. Tra poco la trovi in «Ti aspettano».'), findsOneWidget);
    final inCoda = c.read(codaFotoProvider).single;
    expect((inCoda.progetto, inCoda.pezzi, inCoda.errore), ('bagno', 1, null));
    expect(f.deposito.voci.keys.where((k) => k.contains('/pezzo/')), hasLength(1));
    expect(c.read(scattoProvider).pezzi, isEmpty, reason: 'la prossima è un\'altra');
  });

  testWidgets('R3: con la rete arriva subito, con tutti i pezzi', (tester) async {
    final (f, c) = await scatta(tester, fotoScelta());
    f.scelte.add(pdfScelto());
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    await tocca(tester, pulsante('Va bene'));
    await assesta(tester);
    final s = f.server.scontrini.values.single;
    expect((s['stato'], s['progetto'], (s['foto'] as List<dynamic>).length), ('da_leggere', null, 2));
    expect(c.read(codaFotoProvider), isEmpty);
  });

  testWidgets('R4: un file che non va lo dice subito, e le foto già fatte restano', (tester) async {
    final (f, c) = await scatta(tester, const ErroreFile('Questo file non è una foto né un PDF.'));
    expect(find.text('Questo file non è una foto né un PDF.'), findsOneWidget);
    f.scelte.addAll([fotoScelta(), const ErroreFile('Questa foto non si apre: forse il file è rovinato.')]);
    await tocca(tester, find.widgetWithText(Tessera, 'Scatta'));
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    expect(find.textContaining('forse il file è rovinato'), findsOneWidget);
    expect(c.read(scattoProvider).pezzi, hasLength(1));
    f.scelte.add(fotoScelta());
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    expect(find.textContaining('forse il file è rovinato'), findsNothing);
  });

  testWidgets('se il telefono non riesce a salvarla lo dice, e la foto resta sulla pagina', (tester) async {
    schermo(tester, telefono);
    final f = _Pieno()..scelte.add(fotoScelta());
    final c = await f.apre(tester, '/');
    await tocca(tester, find.text('Scatta'));
    final id = c.read(scattoProvider).id;
    await tocca(tester, pulsante('Va bene'));
    expect(find.textContaining('Non riesco a salvare su questo dispositivo'), findsOneWidget);
    expect(find.byType(ScattaPage), findsOneWidget);
    expect((c.read(scattoProvider).id, c.read(scattoProvider).pezzi.length), (id, 1));
    await foto(tester, 'scatta/06 telefono pieno 390x844');
    f.pieno.pieno = false;
    await tocca(tester, pulsante('Va bene'));
    await assesta(tester);
    expect(f.server.scontrini.keys, [id], reason: 'riprovando è sempre lo stesso');
  });

  testWidgets('uscire con una foto chiede; in evidenza c\'è tenerla', (tester) async {
    final (_, c) = await scatta(tester, fotoScelta());
    await indietroDelBrowser(tester, '/');
    expect(find.text('Butti via la foto?'), findsOneWidget);
    expect(tester.widget<Pulsante>(pulsante('Tienila')).primario, isTrue);
    await foto(tester, 'scatta/07 uscire 390x844');
    await tocca(tester, pulsante('Tienila'));
    expect(c.read(scattoProvider).pezzi, hasLength(1));
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, pulsante('Butta via'));
    expect(find.byType(MesePage), findsOneWidget);
    expect(c.read(scattoProvider).pezzi, isEmpty);
  });

  testWidgets('la foto di uno scatto già lasciato non compare in quello dopo', (tester) async {
    schermo(tester, telefono);
    final arriva = Completer<FileScelto?>(), f = Fuori();
    final c = await apri(
      tester,
      inoltre: [
        prendiFileProvider.overrideWithValue(
          ({bool fotocamera = false, int massimo = pesoMassimo, bool scontrino = false}) => arriva.future,
        ),
      ],
    );
    await tocca(tester, find.text('Scatta'));
    expect(find.text('Preparo la foto…'), findsWidgets);
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    arriva.complete(fotoScelta());
    await assesta(tester);
    expect(c.read(scattoProvider).pezzi, isEmpty);
    expect(f.aperte, isEmpty);
  });

  testWidgets('A5: se la sessione scade le foto si ritrovano dopo essere rientrati', (tester) async {
    schermo(tester, telefono);
    final f = Fuori()..scelte.add(fotoScelta()), sessione = FintaSessione(Future.value(io));
    await f.apre(tester, '/', sessione: sessione);
    await tocca(tester, find.text('Scatta'));
    sessione.scade();
    await assesta(tester);
    expect(find.byType(ScattaPage), findsNothing);
    expect(find.text('Butti via la foto?'), findsNothing);
    unawaited(sessione.entra('prova@casa.test', 'inventata'));
    await tester.pump(const Duration(milliseconds: 300));
    await assesta(tester);
    expect(find.byType(ScattaPage), findsOneWidget);
    expect(find.bySemanticsLabel('La foto dello scontrino'), findsOneWidget);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    final (f, _) = await scatta(tester, null);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    f.scelte.addAll([fotoScelta(), fotoScelta()]);
    await tocca(tester, find.widgetWithText(Tessera, 'Scatta'));
    await tocca(tester, pulsante('Aggiungi un pezzo'));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}

/// Un telefono senza più spazio.
class _Pieno extends Fuori {
  final pieno = DepositoPieno();

  @override
  DepositoPieno get deposito => pieno;
}
