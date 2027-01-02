// Lo scontrino che il negozio dà quando si rende qualcosa, fotografato: si trova quello d'acquisto, si segnano gli articoli resi, e
// per il resto quello vale ancora.
import 'package:carta/comune/parti.dart';
import 'package:carta/mese/attesa.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/scontrini/controlla_page.dart';
import 'package:carta/scontrini/parti_scontrino.dart';
import 'package:carta/scontrini/reso_page.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

const telefono = Size(390, 844), foglio = '/scontrino/foglio';

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);
bool scelto(WidgetTester tester, String articolo) => tester
    .widget<Casella>(
      find.descendant(
        of: find.ancestor(of: find.text(articolo), matching: find.byType(Row)).first,
        matching: find.byType(Casella),
      ),
    )
    .piena;

/// Un articolo dell'originale che è scritto sul reso.
Json resa(int riga, String descrizione, int importo, {int quantita = 1000, int di = 1000}) => {
  'riga': riga,
  'descrizione': descrizione,
  'quantita': quantita,
  'di': di,
  'importo': importo,
};

/// Uno degli scontrini da cui può venire: di suo «tecnomat», sicuro, con il profilo reso.
Json acquisto([Json campi = const {}]) => {
  'id': 'tecnomat',
  'stato': 'confermato',
  'nome': 'Tecnomat',
  'data': '2027-01-10',
  'ora': '11:42',
  'numero': '0412-0087',
  'totale': 8430,
  'sicuro': true,
  'perche': 'numero',
  'progetto': 'bagno',
  'righe': [resa(2, 'Profilo acciaio 2,7 m', 2200)],
  'mancano': <Json>[],
  ...campi,
};

/// Uno che può essere, ma non si sa.
Json forse([Json campi = const {}]) => acquisto({'sicuro': false, 'perche': null, ...campi});

/// Quello d'acquisto, di qualche giorno prima del reso.
Json comprato([Json campi = const {}]) =>
    confermato('tecnomat', {'data': '2027-01-10', 'reso_entro': '2027-02-09', ...campi});

/// Lo scontrino del reso: il profilo, € 22,00.
Json reso(
  List<Json> acquisti, [
  Json campi = const {},
  List<Json> spese = const [],
  Json? stampato = const {'data': '2027-01-10', 'cassa': '5', 'numero': '412345'},
]) => tecnomat('foglio', {
  'stato': 'illeggibile',
  'genere': 'reso',
  'errore': 'È lo scontrino di un reso, non di un acquisto: il rimborso si segna dalla spesa',
  'numero': '0415-0012',
  'data': '2027-01-15',
  'ora': '10:05',
  'totale': 2200,
  'progetto': null,
  'articoli': [articolo(1, 'Profilo acciaio 2,7m', 2200)],
  'controlli': [
    {'chiave': 'doppione', 'esito': 'bene', 'frase': 'Mai segnato prima', 'altro': null},
  ],
  'reso': {'segnato': null, 'acquisti': acquisti, 'spese': spese, 'stampato': stampato},
  ...campi,
});

Future<Fuori> apre(WidgetTester tester, Json s, {Json? acquistato}) async {
  schermo(tester, telefono);
  final f = Fuori()
    ..metti(acquistato ?? comprato())
    ..metti(s);
  await f.apre(tester, foglio);
  await assesta(tester);
  return f;
}

void main() {
  setUpAll(preparaFoto);

  group('ci sta tutto:', () {
    inOgniMisura('E12 e E13: l\'originale, gli articoli e un tasto', (tester, misura) async {
      final f = Fuori()
        ..metti(comprato())
        ..metti(
          reso(
            [
              acquisto({
                'righe': [
                  resa(1, 'Colla piastrelle C2, 25 kg', 1490, di: 2000),
                  resa(2, 'Profilo acciaio 2,7 m', 2200),
                  resa(6, 'Crocette 2 mm', 320),
                ],
              }),
              forse({'id': 'altro'}),
            ],
            {'totale': 4010},
          ),
        );
      await f.apre(tester, foglio);
      await conLeFoto(tester);
      expect(find.text('Reso a Tecnomat'), findsOneWidget);
      expect(find.text('10 gennaio, €\u00A084,30'), findsOneWidget);
      expect(find.text('È lui: il suo numero è stampato sul reso'), findsOneWidget);
      expect(find.text('Hai reso 3 articoli'), findsOneWidget);
      expect(find.text('1 di 2'), findsOneWidget);
      expect(pulsante('Conferma il reso'), findsOneWidget);
      await foto(tester, 'reso/01 da confermare $misura');
    });

    inOgniMisura('E14: possono essere due, o non c\'è', (tester, misura) async {
      final f = Fuori()
        ..metti(
          reso([
            forse(),
            forse({
              'id': 'altro',
              'nome': 'Bricoman',
              'data': '2027-01-03',
              'ora': null,
              'totale': 129990,
              'mancano': [
                {'descrizione': 'Lampadario', 'gia_reso': false},
              ],
            }),
          ]),
        )
        ..metti(
          reso(
            const [],
            {'id': 'nessuno'},
            [
              {
                'id': 'mano',
                'data': '2027-01-09',
                'descrizione': 'Tecnomat',
                'importo': 9000,
                'progetto': 'bagno',
                'scontrino': null,
              },
            ],
          ),
        );
      await f.apre(tester, foglio);
      await conLeFoto(tester);
      expect(find.text('Di quale scontrino è?'), findsOneWidget);
      expect(find.text('Bricoman, 3 gennaio, €\u00A01.299,90'), findsOneWidget);
      expect(find.text("C'è 1 articolo su 2"), findsOneWidget);
      expect(tester.widget<Pulsante>(pulsante('Scegli lo scontrino originale')).onTap, isNull);
      await foto(tester, 'reso/02 quale $misura');
      await tester.pumpWidget(const SizedBox());
      await f.apre(tester, '/scontrino/nessuno');
      await conLeFoto(tester);
      expect(find.text("Lo scontrino originale non c'è"), findsOneWidget);
      expect(find.textContaining("Sul reso c'è scritto che è del 10 gennaio, cassa 5."), findsOneWidget);
      await foto(tester, 'reso/03 manca $misura');
    });
  });

  testWidgets('E12: aspetta nel Mese con il suo acquisto, e si conferma in un tocco', (tester) async {
    schermo(tester, telefono);
    final attesa = Attesa.daJson({
      'tipo': 'scontrino',
      'id': 'foglio',
      'titolo': 'Reso a Tecnomat',
      'importo': 2200,
      'data': '2027-01-15',
      'stato': 'illeggibile',
      'genere': 'reso',
      'articoli': 1,
      'comprati': '2027-01-10',
    })!;
    final ricordata = Attesa.daJson(attesa.toJson())!;
    expect((ricordata.diUnReso, ricordata.articoli, ricordata.comprati), (true, 1, DateTime(2027, 1, 10)));
    final f = Fuori()
      ..metti(comprato())
      ..metti(reso([acquisto()]));
    await f.apre(
      tester,
      '/',
      mese: AsyncData(VistaMese(mese: gennaio, attese: [attesa], aggiornata: oggi)),
    );
    expect(find.text('Un articolo comprato il 10 gennaio'), findsOneWidget);
    expect(find.text('−22,00'), findsOneWidget);
    await tocca(tester, find.text('Reso a Tecnomat'));
    expect(find.byType(ResoPage), findsOneWidget);
    expect(find.text('Bagno scende da €\u00A01.392,60 a €\u00A01.370,60'), findsOneWidget);
    await tocca(tester, pulsante('Conferma il reso'));

    final corpo = f.server.corpi.last;
    expect(corpo['righe'], [
      {'riga': 2, 'quantita': 1000},
    ]);
    expect(
      (corpo['importo'], corpo['data'], corpo['da']),
      (2200, '2027-01-15', 'foglio'),
      reason: 'il giorno del reso',
    );
    // Si va sullo scontrino originale, e da lì in poi c'è solo lui
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    expect(find.text('Segnato il reso di €\u00A022,00'), findsOneWidget);
    expect(find.text('Comprato il 10 gennaio'), findsOneWidget);
    expect(find.text('1 articolo, con la foto'), findsOneWidget);
    expect(find.text('Puoi rendere il resto fino al'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Profilo acciaio 2,7 m')).style!.decoration, TextDecoration.lineThrough);
    expect(tester.widget<Text>(find.text('Secchio 12 l')).style!.decoration, isNull);
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    expect(find.byType(MesePage), findsOneWidget, reason: 'il foglio è a posto, e non si ripassa di lì');
  });

  test('E12: che cosa si legge in «Ti aspettano»', () {
    Attesa di(int? articoli, [String? comprati]) => Attesa.daJson({
      'tipo': 'scontrino',
      'id': 'x',
      'titolo': 'Reso a Tecnomat',
      'importo': 4010,
      'genere': 'reso',
      'articoli': articoli,
      'comprati': comprati,
    })!;
    expect(fraseAttesa(di(4, '2026-12-20'), oggi), '4 articoli comprati il 20 dicembre');
    expect(fraseAttesa(di(1, '2027-01-08'), oggi), "Un articolo comprato l'8 gennaio");
    expect(fraseAttesa(di(4), oggi), '4 articoli, da collegare al suo scontrino');
    expect(fraseAttesa(di(1), oggi), 'Un articolo, da collegare al suo scontrino');
    expect(fraseAttesa(di(0), oggi), 'Da collegare al suo scontrino');
    expect(fraseAttesa(di(0, '2026-12-20'), oggi), 'Scegli che cosa hai reso', reason: 'il foglio non si legge');
    expect(mancano(di(4), oggi), '−40,10');
  });

  testWidgets('E12: perché è lui', (tester) async {
    for (final (campi, stampato, frase) in const [
      ({'perche': 'articoli'}, {'data': '2027-01-10'}, 'È lui: il giorno e gli articoli sono quelli'),
      ({'perche': 'articoli'}, {'data': null}, 'È lui: è il solo con questi articoli'),
      ({'perche': 'scelto'}, null, 'È quello da cui sei partito'),
      ({'stato': 'letto'}, null, 'Aspetta ancora di essere confermato'),
    ]) {
      await apre(tester, reso([acquisto(campi)], const {}, const [], stampato));
      expect(find.text(frase), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('E13: quello che si è letto si corregge sullo scontrino; il rimborso resta quello stampato', (
    tester,
  ) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, find.text('Correggi'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa?reso=foglio');
    expect(scelto(tester, 'Profilo acciaio 2,7 m'), isTrue);
    expect(find.textContaining('Per gli altri questo vale ancora'), findsOneWidget);
    await tocca(tester, find.text('Profilo acciaio 2,7 m'));
    expect(pulsante('Scegli gli articoli'), findsOneWidget);
    await tocca(tester, find.text('Secchio 12 l'));
    expect(find.text('Dai prezzi sarebbero €\u00A04,90. Correggi'), findsOneWidget);
    await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
    expect(f.server.corpi.last['righe'], [
      {'riga': 5, 'quantita': 1000},
    ]);
    expect(f.server.corpi.last['importo'], 2200);
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa', reason: 'al foglio non si torna più');
  });

  testWidgets('E13: il giorno del reso letto male non ferma niente: vale oggi', (tester) async {
    for (final sbagliato in const ['2027-01-02', '2072-01-15', null]) {
      final f = await apre(tester, reso([acquisto()], {'data': sbagliato}));
      await tocca(tester, pulsante('Conferma il reso'));
      expect(f.server.corpi.last['data'], '2027-01-16', reason: '$sbagliato');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('E13: «Annulla» torna al foglio, e non segna niente', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, find.text('Correggi'));
    await tocca(tester, pulsante('Annulla'));
    expect(find.byType(ResoPage), findsOneWidget);
    expect(f.server.corpi, isEmpty);
    expect(f.server.scontrini['foglio']!['stato'], 'illeggibile');
  });

  testWidgets('E13: se qualcosa non torna non si conferma al buio: si guardano gli articoli', (tester) async {
    final acquistato = comprato();
    (acquistato['articoli'] as List<dynamic>).cast<Json>().first['resi'] =
        1000; // dei due sacchi di colla uno è già reso
    await apre(
      tester,
      reso([
        acquisto({
          'righe': [resa(1, 'Colla piastrelle C2, 25 kg', 2980, quantita: 2000, di: 2000)],
          'mancano': [
            {'descrizione': 'Lampadario', 'gia_reso': false},
            {'descrizione': 'Fugante', 'gia_reso': true},
          ],
        }),
      ]),
      acquistato: acquistato,
    );
    expect(find.text('Hai reso 3 articoli'), findsOneWidget);
    expect(find.text('Nello scontrino originale non lo trovo'), findsOneWidget);
    expect(find.text('Risulta già reso'), findsOneWidget);
    expect(pulsante('Conferma il reso'), findsNothing);
    await tocca(tester, pulsante('Controlla gli articoli'));
    expect(find.textContaining('«Fugante»: è già segnato. «Lampadario»: qui non c\'è.'), findsOneWidget);
    expect(scelto(tester, 'Colla piastrelle C2, 25 kg (2)'), isTrue);
    expect(find.text('Dai prezzi sarebbero €\u00A014,90. Correggi'), findsOneWidget);
  });

  testWidgets('E13: di uno scontrino senza articoli si conferma solo quanto', (tester) async {
    final f = await apre(
      tester,
      reso([
        acquisto({'righe': <Json>[]}),
      ]),
      acquistato: comprato({'articoli': <Json>[]}),
    );
    await tocca(tester, pulsante('Scegli gli articoli'));
    expect(find.text('22,00'), findsOneWidget, reason: 'quello stampato è già scritto');
    await tocca(tester, find.text('Fatto'));
    expect((f.server.corpi.last['importo'], f.server.corpi.last['da']), (2200, 'foglio'));
  });

  testWidgets("E16: il foglio non si legge, ma l'originale si sa: restano da scegliere gli articoli", (tester) async {
    final f = await apre(
      tester,
      reso(
        [
          acquisto({'perche': 'scelto', 'righe': <Json>[]}),
        ],
        {'nome': null, 'data': null, 'ora': null, 'numero': null, 'totale': null, 'articoli': <Json>[]},
        const [],
        const {'data': null, 'cassa': null, 'numero': null},
      ),
    );
    expect(find.text('Reso'), findsOneWidget);
    expect(find.text('È quello da cui sei partito'), findsOneWidget);
    expect(find.textContaining('Hai reso'), findsNothing);
    await tocca(tester, pulsante('Scegli gli articoli'));
    await tocca(tester, find.text('Secchio 12 l'));
    await tocca(tester, pulsante('Segna il rimborso di €\u00A04,90'));
    final corpo = f.server.corpi.last;
    expect(
      (corpo['importo'], corpo['data'], corpo['da']),
      (490, '2027-01-16', 'foglio'),
      reason: "l'importo dai prezzi",
    );
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
  });

  testWidgets('E14: se non è quello proposto si sceglie tra gli altri, qui', (tester) async {
    final f = await apre(
      tester,
      reso([
        acquisto({'id': 'sbagliato', 'data': '2027-01-12'}),
        forse(),
      ]),
    );
    f.metti(confermato('sbagliato'));
    await tocca(tester, find.text('È di un altro scontrino'));
    expect(find.text('Di quale scontrino è?'), findsOneWidget);
    await tocca(tester, find.text('10 gennaio, €\u00A084,30'));
    expect(find.text("L'hai scelto tu"), findsOneWidget);
    await tocca(tester, pulsante('Conferma il reso'));
    expect(f.server.richieste.lastWhere((r) => r.startsWith('PUT')), startsWith('PUT /scontrini/tecnomat/rimborsi/'));
  });

  testWidgets('E14: «Nessuno di questi» è come se non ci fosse, e ci si può ripensare', (tester) async {
    await apre(tester, reso([forse()]));
    await tocca(tester, find.text('Nessuno di questi'));
    expect(find.text("Lo scontrino originale non c'è"), findsOneWidget);
    expect(find.text('Il reso aspetta qui, non si perde'), findsOneWidget);
    await tocca(tester, find.text('Torna alla scelta'));
    expect(find.text('Di quale scontrino è?'), findsOneWidget);
  });

  testWidgets("E14: l'originale che manca si fotografa da qui", (tester) async {
    final f = await apre(tester, reso(const []));
    f.scelte.add(fotoScelta());
    await tocca(tester, pulsante("Fotografa l'originale"));
    expect(f.aperte, ['fotocamera']);
    expect(indirizzoDi(tester), '/scatta');
    await tocca(tester, pulsante('Va bene'));
    expect(f.server.corpi.first, isNot(contains('originale')), reason: 'è un acquisto, e non un reso');
  });

  testWidgets('E14: se era una spesa scritta a mano il rimborso va lì', (tester) async {
    Json spesa(String id, String data, {String? scontrino}) => {
      'id': id,
      'data': data,
      'descrizione': 'Tecnomat',
      'importo': 9000,
      'progetto': 'bagno',
      'scontrino': scontrino,
    };
    final f = await apre(
      tester,
      reso(const [], const {}, [spesa('mano', '2027-01-09'), spesa('altra', '2027-01-04', scontrino: 'tecnomat')]),
    );
    f.server.spese['mano'] = spesaDi('x', id: 'mano', importo: 9000);
    await tocca(tester, find.text("L'avevo scritto a mano: scelgo la spesa"));
    expect(find.text('9 gennaio · Bagno'), findsOneWidget);
    // Una che ha il suo scontrino si segna da lì, scegliendo gli articoli
    await tocca(tester, find.text('4 gennaio · Bagno'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa?reso=foglio');
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    await tocca(tester, find.text("L'avevo scritto a mano: scelgo la spesa"));
    await tocca(tester, find.text('9 gennaio · Bagno'));
    expect(find.text('€\u00A022,00 in meno su Tecnomat, il 9 gennaio.'), findsOneWidget);
    await tocca(tester, pulsante('Segnalo'));
    expect(f.server.richieste.where((r) => r.startsWith('PUT')).last, startsWith('PUT /scontrini/foglio/reso/'));
    final corpo = f.server.corpi.last;
    expect((corpo['spesa'], corpo['importo'], corpo['data']), ('mano', 2200, '2027-01-15'));
    expect(find.byType(MesePage), findsOneWidget);
    expect(find.text('Segnato il reso di €\u00A022,00'), findsOneWidget);
  });

  testWidgets("E14: se l'acquisto aspetta ancora prima si conferma quello, e poi si torna qui", (tester) async {
    final f = await apre(
      tester,
      reso([
        acquisto({'stato': 'letto'}),
      ]),
      acquistato: tecnomat('tecnomat', {
        'articoli': [articolo(1, 'Colla', 6230), articolo(2, 'Profilo acciaio 2,7 m', 2200)],
      }),
    );
    expect(find.text('Correggi'), findsNothing);
    await tocca(tester, pulsante('Prima conferma quello'));
    await tocca(tester, pulsante('Conferma €\u00A084,30'));
    expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');
    // Si torna da soli al foglio, che adesso sa che si può andare avanti; e niente copre il suo pulsante
    expect(indirizzoDi(tester), foglio);
    expect(find.byType(SnackBar), findsNothing);
    await tocca(tester, pulsante('Conferma il reso'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    expect(f.server.scontrini['foglio']!['stato'], 'scartato');
  });

  testWidgets('E15: lo stesso foglio due volte: si apre quello, o si scarta questo', (tester) async {
    final f = await apre(
      tester,
      reso(
        [acquisto()],
        {
          'controlli': [
            {
              'chiave': 'doppione',
              'esito': 'male',
              'frase': 'Questo reso è già segnato, il 20 gennaio',
              'altro': 'tecnomat',
            },
          ],
        },
      ),
    );
    expect(find.text('Questo reso è già segnato, il 20 gennaio'), findsOneWidget);
    expect(pulsante('Conferma il reso'), findsNothing);
    await tocca(tester, pulsante('Apri quello'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    await tocca(tester, pulsante('Scarta questo'));
    await tocca(tester, pulsante('Scarta'));
    expect(f.server.scontrini['foglio']!['stato'], 'scartato');
  });

  testWidgets('E15: se può essere uno già segnato lo si dice, e si può guardare', (tester) async {
    const frase = 'Può essere un reso già segnato, il 20 gennaio';
    await apre(
      tester,
      reso(
        [acquisto()],
        {
          'controlli': [
            {'chiave': 'doppione', 'esito': 'manca', 'frase': frase, 'altro': 'tecnomat'},
          ],
        },
      ),
    );
    expect(find.text('$frase: guardalo, prima di confermare.'), findsOneWidget);
    expect(pulsante('Conferma il reso'), findsOneWidget, reason: 'lo sa solo chi ha il foglio in mano');
    await tocca(tester, find.text('Apri quello'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
  });

  testWidgets('E15: due foto dello stesso foglio, tutte e due da segnare: si apre l\'altra', (tester) async {
    final f = Fuori()
      ..metti(comprato())
      ..metti(reso([acquisto()]))
      ..metti(
        reso(
          [acquisto()],
          {
            'id': 'seconda',
            'controlli': [
              {
                'chiave': 'doppione',
                'esito': 'male',
                'frase': 'Questo reso è già tra quelli da segnare, il 20 gennaio',
                'altro': 'foglio',
              },
            ],
          },
        ),
      );
    schermo(tester, telefono);
    await f.apre(tester, '/scontrino/seconda');
    await tocca(tester, pulsante('Apri quello'));
    expect(indirizzoDi(tester), foglio);
    expect(pulsante('Conferma il reso'), findsOneWidget);
  });

  testWidgets('E15: aprendone uno già segnato, per esempio da un avviso, si va a quello che si era comprato', (
    tester,
  ) async {
    final f = await apre(
      tester,
      reso(const [], {
        'stato': 'scartato',
        'reso': {'segnato': 'tecnomat', 'acquisti': <Json>[]},
      }),
    );
    expect(find.text('Questo reso è già segnato'), findsOneWidget);
    await tocca(tester, pulsante('Apri lo scontrino'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    // E un indirizzo rimasto da prima non propone di segnarlo di nuovo
    await tester.pumpWidget(const SizedBox());
    await f.apre(tester, '/scontrino/tecnomat/spesa?reso=foglio');
    expect(find.text('Sei articoli'), findsOneWidget);
  });

  testWidgets('E17: dallo scontrino originale si rivede la foto del reso, e togliendolo il foglio torna ad aspettare', (
    tester,
  ) async {
    final f = await apre(tester, reso([acquisto()]));
    f.server.scontrini['tecnomat']!['documenti'] = [
      {'id': 'foglio-1', 'genere': 'altro', 'nome': 'scontrino del reso.jpg', 'tipo': 'image/jpeg', 'byte': 9},
    ];
    await tocca(tester, pulsante('Conferma il reso'));
    expect(find.text('scontrino del reso.jpg', skipOffstage: false), findsNothing, reason: 'sta con il suo reso');
    await tocca(tester, find.widgetWithText(RigaIcona, 'Reso il 15 gennaio'));
    await tocca(tester, pulsante('Vedi lo scontrino del reso'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/file/foglio-1');
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    await tocca(tester, find.widgetWithText(RigaIcona, 'Reso il 15 gennaio'));
    await tocca(tester, pulsante('Togli il reso'));
    expect(find.textContaining('Il suo scontrino torna in «Ti aspettano».'), findsOneWidget);
    await tocca(tester, pulsante('Toglilo'));
    expect(f.server.scontrini['foglio']!['stato'], 'illeggibile');
    expect(find.text('€\u00A084,30'), findsOneWidget);
  });

  testWidgets('se non era un reso si controlla come un acquisto', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, find.text('Non è un reso'));
    expect(find.text('Compila a mano'), findsOneWidget);
    expect(find.byType(ControllaPage), findsOneWidget);
    await tocca(tester, pulsante('Conferma €\u00A022,00'));
    expect(f.server.scontrini['foglio']!['stato'], 'confermato');
  });

  testWidgets('se non si riesce a scartarlo si legge perché', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    f.server.guasto = (500, 'Il Raspberry ha un problema. Riprova tra poco.');
    await tocca(tester, find.bySemanticsLabel('Scarta lo scontrino'));
    await tocca(tester, pulsante('Scarta'));
    expect(find.text('Il Raspberry ha un problema. Riprova tra poco.'), findsOneWidget);
    expect(f.server.scontrini['foglio']!['stato'], 'illeggibile');
  });

  testWidgets('se il server non risponde si resta qui, e riprovando il rimborso è lo stesso', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    f.server.guasto = (500, 'Il Raspberry ha un problema. Riprova tra poco.');
    await tocca(tester, pulsante('Conferma il reso'));
    expect(find.text('Il Raspberry ha un problema. Riprova tra poco.'), findsOneWidget);
    f.server.guasto = null;
    await tocca(tester, pulsante('Conferma il reso'));
    expect(f.server.scontrini['foglio']!['stato'], 'scartato');
    expect(f.server.spese.values.where((s) => s['rimborso_di'] != null), hasLength(1));
    expect(find.byType(SpesaPage), findsOneWidget);
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    for (final acquisti in [
      [
        acquisto(),
        forse({'id': 'altro'}),
      ],
      [
        forse(),
        forse({'id': 'altro'}),
      ],
      <Json>[],
    ]) {
      await apre(tester, reso(acquisti));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.pumpWidget(const SizedBox());
    }
    semantica.dispose();
  });
}
