// Con un prodotto in mano: si fotografa il suo codice a barre, e si arriva al suo scontrino.
import 'package:carta/comune/file.dart';
import 'package:carta/comune/parti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scontrini/attrezzi_scontrini.dart';

const telefono = Size(390, 844), laser = '8020000000116';

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);
final barre = find.bySemanticsLabel('Fotografa un codice a barre');

/// Un articolo che ha quel codice, come lo dà il server: di suo il profilo di «tecnomat».
Json trovato([Json campi = const {}]) => {
  'tipo': 'articolo',
  'titolo': 'Profilo acciaio 2,7 m',
  'quantita': 1000,
  'negozio': 'Tecnomat',
  'data': '2027-01-16',
  'progetto': 'Bagno',
  'importo': 2200,
  'reso_entro': '2027-02-15',
  'spesa': 'spesa-tecnomat',
  'scontrino': 'tecnomat',
  'righe': [2],
  'perche': 'Codice $laser',
  ...campi,
};

/// Su «Cerca», con la fotocamera che dà una foto e il server che ci legge [codice].
Future<Fuori> apre(WidgetTester tester, List<Json> risultati, {String? codice = laser, Json? scontrino}) async {
  final f = Fuori()
    ..metti(scontrino ?? confermato('tecnomat', {'legge': '2029-01-16'}))
    ..scelte.add(fotoScelta());
  f.server
    ..codice = codice
    ..cerca = (q) => {if (q.isNotEmpty) 'risultati': risultati};
  await f.apre(tester, '/cerca');
  return f;
}

void main() {
  setUpAll(preparaFoto);

  inOgniMisura('K14 e K15: dal codice al suo scontrino', (tester, misura) async {
    final f = await apre(tester, [trovato()]);
    expect(find.textContaining('fotografa il suo codice a barre'), findsOneWidget);
    await foto(tester, 'cerca/10 il tasto $misura');
    await tocca(tester, barre);
    expect(f.aperte, ['fotocamera']);
    expect(f.server.richieste, containsAllInOrder(['POST /cerca/codice', 'GET /cerca?q=$laser']));
    expect(find.widgetWithText(TextField, laser), findsOneWidget, reason: 'si vede che cosa si è letto');
    expect(find.text('1 articolo'), findsOneWidget);
    expect(find.text('Profilo acciaio 2,7 m'), findsOneWidget);
    expect(find.text('Tecnomat, 16 gennaio · Bagno'), findsOneWidget, reason: 'del codice non serve dire altro');
    expect(find.text('Puoi renderlo fino al'), findsOneWidget);
    expect(find.text('15 febbraio'), findsOneWidget);
    expect(find.text('30 giorni', findRichText: true), findsOneWidget);
    expect(find.text('Solo se ha un difetto, fino al 16 gennaio 2029'), findsOneWidget);
    await foto(tester, 'cerca/11 il prodotto $misura');
  });

  testWidgets('K15: da lì si mostra alla cassa, o si apre lo scontrino sul suo articolo', (tester) async {
    schermo(tester, telefono);
    await apre(tester, [trovato()]);
    await tocca(tester, barre);
    await tocca(tester, pulsante('Mostra alla cassa'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/cassa');
    await tocca(tester, find.text('Fatto'));
    await tocca(tester, pulsante('Apri lo scontrino'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa?righe=2&cercavi=$laser');
  });

  testWidgets('K15: in più scontrini è un elenco, e dice se il codice era letto un po\' diverso', (tester) async {
    schermo(tester, telefono);
    await apre(tester, [
      trovato(),
      trovato({'data': '2026-12-20', 'reso_entro': null, 'perche': 'Codice ${laser.substring(1)}'}),
    ]);
    await tocca(tester, barre);
    expect(find.text('2 articoli'), findsOneWidget);
    expect(find.text('Tecnomat, 16 gennaio · Bagno'), findsOneWidget);
    expect(find.text('Tecnomat, 20 dicembre · Bagno · Codice ${laser.substring(1)}'), findsOneWidget);
    expect(pulsante('Mostra alla cassa'), findsNothing);
  });

  testWidgets('K15: se l\'hai già reso lo dice, e se ne resta qualcuno dice quanti', (tester) async {
    schermo(tester, telefono);
    Json con(int quantita, int resi) {
      final s = confermato('tecnomat', {'legge': '2029-01-16'});
      (s['articoli'] as List<dynamic>).cast<Json>()[1].addAll({'quantita': quantita, 'resi': resi});
      return s
        ..['resi'] = [
          {
            'data': '2027-01-14',
            'importo': 2200,
            'spese': ['r1'],
            'righe': [
              {'riga': 2, 'quantita': resi},
            ],
            'foto': <String>[],
          },
        ];
    }

    await apre(tester, [
      trovato({'reso_entro': null}),
    ], scontrino: con(1000, 1000));
    await tocca(tester, barre);
    expect(find.text("L'hai già reso il 14 gennaio"), findsOneWidget);
    expect(pulsante('Mostra alla cassa'), findsNothing);
    expect(pulsante('Apri lo scontrino'), findsOneWidget);
    expect(find.textContaining('garanzia'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await apre(tester, [
      trovato({'quantita': 3000}),
    ], scontrino: con(3000, 2000));
    await tocca(tester, barre);
    expect(find.text('Profilo acciaio 2,7 m (3)'), findsOneWidget);
    expect(find.text('Ne hai già resi 2 di 3'), findsOneWidget);
    expect(find.text('Puoi renderlo fino al'), findsOneWidget);
  });

  testWidgets('K15: finito il reso c\'è la garanzia, e poi più niente: con le stesse parole dello scontrino', (
    tester,
  ) async {
    schermo(tester, telefono);
    for (final (entro, legge, frase) in const [
      ('2027-01-15', '2029-01-16', 'In garanzia fino al'),
      ('2027-01-15', '2026-12-31', 'Il reso era possibile fino al 15 gennaio'),
      (null, null, 'Nessun limite segnato per il reso'),
      // «Lascia stare»: la ricerca non lo dice più, ma si può ancora
      ('2027-02-15', null, 'Puoi renderlo fino al'),
    ]) {
      await apre(tester, [
        trovato({'reso_entro': null}),
      ], scontrino: confermato('tecnomat', {'reso_entro': entro, 'legge': legge}));
      await tocca(tester, barre);
      expect(find.text(frase), findsOneWidget);
      expect(pulsante('Mostra alla cassa'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('K15: la garanzia che si è tenuta vale più dei due anni di legge, ma solo la sua', (tester) async {
    schermo(tester, telefono);
    for (final (nome, fino) in const [('Profilo acciaio', '9 gennaio 2032'), ('Lampada', '16 gennaio 2029')]) {
      final f = await apre(tester, [trovato()]);
      f.server.garanzie = [
        {
          'id': 'g',
          'nome': nome,
          'consegnata': '2027-01-09',
          'mesi': 60,
          'legge': '2029-01-09',
          'fino_al': '2032-01-09',
          'scontrino': 'tecnomat',
        },
      ];
      await tocca(tester, barre);
      expect(find.text('Solo se ha un difetto, fino al $fino'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('K15: se lo scontrino non arriva non si dice quello che non si sa', (tester) async {
    schermo(tester, telefono);
    await apre(tester, [
      trovato({'reso_entro': null, 'scontrino': 'non-risponde'}),
    ]);
    await tocca(tester, barre);
    expect(find.text('Fino a quando vale è scritto nello scontrino'), findsOneWidget);
    expect(pulsante('Apri lo scontrino'), findsOneWidget);
  });

  testWidgets('K16: nessuno scontrino ce l\'ha', (tester) async {
    schermo(tester, telefono);
    await apre(tester, const []);
    await tocca(tester, barre);
    expect(
      find.text('Nessuno scontrino ha questo codice. Molti negozi non lo stampano: prova con il nome del prodotto.'),
      findsOneWidget,
    );
  });

  testWidgets('K17: se non si legge lo dice, e si rifà la foto da lì', (tester) async {
    schermo(tester, telefono);
    final f = await apre(tester, [trovato()], codice: null);
    await tocca(tester, barre);
    expect(find.text('Non ho letto il codice'), findsOneWidget);
    expect(find.textContaining('fotografalo da vicino e a fuoco, o scrivi i numeri'), findsOneWidget);
    f.server.codice = laser;
    f.scelte.add(fotoScelta());
    await tocca(tester, pulsante('Rifai la foto'));
    expect(f.aperte, ['fotocamera', 'fotocamera']);
    expect(find.text('1 articolo'), findsOneWidget);
    // Svuotando si ricomincia, e di quello di prima non resta niente
    await tocca(tester, find.bySemanticsLabel('Svuota'));
    expect(find.text('Non ho letto il codice'), findsNothing);
    expect(barre, findsOneWidget);
  });

  testWidgets('annullando la fotocamera non cambia niente; una foto che non va lo dice', (tester) async {
    schermo(tester, telefono);
    final f = await apre(tester, [trovato()]);
    f.scelte
      ..clear()
      ..addAll([null, const ErroreFile('Questa foto non si apre: forse il file è rovinato.')]);
    await tocca(tester, barre);
    expect(f.server.richieste.where((r) => r.startsWith('POST')), isEmpty);
    expect(find.textContaining('fotografa il suo codice a barre'), findsOneWidget);
    await tocca(tester, barre);
    expect(find.text('Questa foto non si apre: forse il file è rovinato.'), findsOneWidget);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    schermo(tester, telefono);
    await apre(tester, [trovato()]);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await tocca(tester, barre);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
